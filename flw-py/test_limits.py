"""Testa os limites dos planos numa base MySQL própria, que é apagada no fim.

    python test_limits.py
"""
import os
import shutil
import tempfile
import unittest

# Antes de importar a app: base e pasta só para o teste, sem email.
TEST_DB = "flw_limits_test"
os.environ.update(DB_NAME=TEST_DB, SMTP_URL="", FLW_MULTIPROCESS="0",
                  DOWNLOAD_DIR=tempfile.mkdtemp(prefix="flw-test-"))

import app as api  # noqa: E402
import billing  # noqa: E402

api.start_job = lambda *args: None  # não descarrega nada
api.is_valid_http_url = lambda url: url.startswith("https://")


class Limits(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        assert api.DB_CONFIG["database"] == TEST_DB
        cls.client = api.app.test_client()

    @classmethod
    def tearDownClass(cls):
        api._db_run(f"DROP DATABASE `{TEST_DB}`")
        shutil.rmtree(api.DOWNLOAD_DIR, ignore_errors=True)

    def account(self, name):
        res = self.client.post("/api/auth/register", json={
            "name": name, "email": f"{name}@exemplo.test", "password": "teste-1234"})
        self.assertEqual(res.status_code, 201, res.json)
        return {"Authorization": f"Bearer {res.json['access_token']}"}, res.json["user"]["id"]

    def download(self, auth, **body):
        return self.client.post("/api/download", headers=auth,
                                json={"url": "https://exemplo.test/v", **body})

    def left(self, auth):
        return self.client.get("/api/billing", headers=auth).json["usage"]

    def test_plano_gratuito(self):
        auth, _ = self.account("gratis")
        first = self.download(auth)  # melhor qualidade: gasta o máximo do dia
        self.assertEqual(first.status_code, 200, first.json)
        self.assertEqual(self.download(auth, height=1080).json["code"], "daily_hq_used")
        for _ in range(3):
            self.assertEqual(self.download(auth, height=720).status_code, 200)
        self.assertEqual(self.download(auth, mode="audio").status_code, 200)
        self.assertEqual(self.download(auth, mode="audio").json["code"], "daily_downloads_exceeded")
        # cancelar um download devolve a vaga (e a de qualidade máxima), só uma vez
        job = first.json["job_id"]
        self.client.delete(f"/api/videos/{job}", headers=auth)
        api.refund_download(job)
        usage = self.left(auth)
        self.assertEqual((usage["downloads_left"], usage["hq_left"]), (1, 1))

    def test_playlist_e_qr(self):
        auth, _ = self.account("lista")
        self.assertEqual(self.download(auth, is_playlist=True).status_code, 403)
        codes = [self.client.get("/api/qrcode?url=a", headers=auth).status_code for _ in range(6)]
        self.assertEqual(codes, [200] * 5 + [429])

    def test_pro_sem_limite(self):
        auth, app_id = self.account("pro")
        api._db_run("INSERT INTO subscriptions (user_id, plan) SELECT id, 'pro_base' FROM users WHERE app_id = %s",
                    (app_id,))
        for _ in range(7):
            self.assertEqual(self.download(auth).status_code, 200)
        self.assertFalse(self.left(auth)["limited"])

    def test_tempo_de_guarda_por_plano(self):
        ids = {}
        for name, plan in (("guarda1", None), ("guarda2", "pro_base")):
            auth, app_id = self.account(name)
            if plan:
                api._db_run("INSERT INTO subscriptions (user_id, plan) SELECT id, %s FROM users "
                            "WHERE app_id = %s", (plan, app_id))
            job = self.download(auth, height=360).json["job_id"]
            api._db_run("UPDATE download_jobs SET status = 'done', updated_at = NOW() - INTERVAL 2 HOUR "
                        "WHERE id = %s", (job,))
            ids[name] = job
        api.cleanup_old_downloads()
        status = lambda j: api._db_run("SELECT status FROM download_jobs WHERE id = %s", (j,), "one")["status"]
        self.assertEqual(status(ids["guarda1"]), "expired")
        self.assertEqual(status(ids["guarda2"]), "done")

    def test_nome_alterado_e_ficheiro_em_falta(self):
        self.assertEqual(api.safe_stem("Constituição- Gilson Dvorak 🇧🇷🚩 - Eu？"), "Constituicao- Gilson Dvorak - Eu")
        auth, _ = self.account("ficheiro")
        job = self.download(auth, height=360).json["job_id"]
        folder = api.DOWNLOAD_DIR / job
        (folder / "video 🚩.mp4").write_bytes(b"abc")
        api._db_run("UPDATE download_jobs SET status = 'done', file_path = %s WHERE id = %s",
                    (str(folder / "video ?.mp4"), job))
        res = self.client.get(f"/api/file/{job}", headers=auth)
        self.assertEqual((res.status_code, res.data), (200, b"abc"))
        res.close()
        (folder / "video 🚩.mp4").unlink()
        self.assertEqual(self.client.get(f"/api/file/{job}", headers=auth).status_code, 404)
        self.assertEqual(self.left(auth)["downloads_left"], 5)

    def test_espaco_cheio(self):
        auth, _ = self.account("cheio")
        original = billing.RULES["free"]["storage_mb"]
        billing.RULES["free"]["storage_mb"] = 0
        try:
            self.assertEqual(self.download(auth).status_code, 413)
        finally:
            billing.RULES["free"]["storage_mb"] = original


if __name__ == "__main__":
    unittest.main()
