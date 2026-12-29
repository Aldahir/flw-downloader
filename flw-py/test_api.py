"""Percorre as rotas da API: casos normais, entradas erradas e acesso a dados de outra conta.

    python test_api.py

Usa uma base MySQL própria, apagada no fim. Não descarrega nada nem envia email.
"""
import io
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
import unittest
from unittest import mock
import uuid

TEST_DB = "flw_api_test"
os.environ.update(DB_NAME=TEST_DB, SMTP_URL="", FLW_MULTIPROCESS="0",
                  DOWNLOAD_DIR=tempfile.mkdtemp(prefix="flw-test-"))

import app as api  # noqa: E402
import billing  # noqa: E402

api.start_job = lambda *args: None
# Os comprovativos e fotos de teste não vão para a pasta real.
billing.PROOFS_DIR = api.DOWNLOAD_DIR / "proofs"
api.AVATARS_DIR = api.DOWNLOAD_DIR / "avatars"
# Os testes criam muitas contas do mesmo endereço.
api.REGISTER_MAX_PER_HOUR = 1000
api.MAX_BODY_BYTES = getattr(api, "MAX_BODY_BYTES", 8 * 1024 * 1024)
PNG = b"\x89PNG\r\n\x1a\n" + b"0" * 64


class Api(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        assert api.DB_CONFIG["database"] == TEST_DB
        cls.client = api.app.test_client()

    @classmethod
    def tearDownClass(cls):
        api._db_run(f"DROP DATABASE `{TEST_DB}`")
        shutil.rmtree(api.DOWNLOAD_DIR, ignore_errors=True)

    def account(self, password="teste-1234"):
        email = f"{uuid.uuid4().hex[:8]}@exemplo.test"
        res = self.client.post("/api/auth/register",
                               json={"name": "Teste", "email": email, "password": password})
        self.assertEqual(res.status_code, 201, res.json)
        return ({"Authorization": f"Bearer {res.json['access_token']}"}, res.json["user"]["id"], email)

    def done_job(self, user_id, name="video.mp4"):
        job_id = uuid.uuid4().hex
        folder = api.DOWNLOAD_DIR / job_id
        folder.mkdir(parents=True)
        (folder / name).write_bytes(b"conteudo")
        api.save_job(job_id, initial={
            "id": job_id, "user_id": user_id, "url": "https://exemplo.test/v", "title": "V",
            "format_id": None, "status": "done", "percent": 100, "speed": "", "eta": "",
            "files": [name], "file_path": str(folder / name), "error": None,
            "created_at": "2026-12-28T10:00:00+00:00"})
        return job_id

    # --- contas
    def test_register_rejects_bad_input(self):
        for body in ({}, {"name": "A", "email": "semarroba", "password": "teste-1234"},
                     {"name": "A", "email": "a@b.test", "password": "curta"}):
            self.assertEqual(self.client.post("/api/auth/register", json=body).status_code, 400, body)

    def test_register_login_logout(self):
        auth, _, email = self.account()
        self.assertEqual(self.client.post("/api/auth/register", json={
            "name": "X", "email": email.upper(), "password": "teste-1234"}).status_code, 409)
        self.assertEqual(self.client.post("/api/auth/login",
                                          json={"email": email, "password": "errada-000"}).status_code, 401)
        self.assertEqual(self.client.post("/api/auth/login",
                                          json={"email": email, "password": "teste-1234"}).status_code, 200)
        self.assertEqual(self.client.post("/api/auth/logout", headers=auth).status_code, 200)
        self.assertEqual(self.client.get("/api/auth/me", headers=auth).status_code, 401)

    def test_changing_email_needs_the_password(self):
        auth, _, email = self.account()
        res = self.client.put("/api/auth/me", headers=auth,
                              json={"name": "Teste", "email": f"outro-{email}"})
        self.assertEqual(res.status_code, 400, "o email mudou sem a palavra-passe")
        res = self.client.put("/api/auth/me", headers=auth, json={
            "name": "Teste", "email": f"outro-{email}", "password": "teste-1234"})
        self.assertEqual(res.status_code, 200, res.json)
        res = self.client.put("/api/auth/me", headers=auth,
                              json={"name": "Só o nome", "email": f"outro-{email}"})
        self.assertEqual(res.status_code, 200, res.json)

    def test_change_password(self):
        auth, _, email = self.account()
        self.assertEqual(self.client.post("/api/auth/password", headers=auth, json={
            "current_password": "errada-000", "new_password": "nova-12345"}).status_code, 400)
        self.assertEqual(self.client.post("/api/auth/password", headers=auth, json={
            "current_password": "teste-1234", "new_password": "nova-12345"}).status_code, 200)
        self.assertEqual(self.client.post("/api/auth/login",
                                          json={"email": email, "password": "nova-12345"}).status_code, 200)

    def test_recovery_does_not_reveal_accounts(self):
        _, _, email = self.account()
        a = self.client.post("/api/auth/forgot-password", json={"email": email})
        b = self.client.post("/api/auth/forgot-password", json={"email": "ninguem@exemplo.test"})
        self.assertEqual((a.status_code, a.json["message"]), (b.status_code, b.json["message"]))
        self.assertEqual(self.client.post("/api/auth/verify-reset-code",
                                          json={"email": email, "code": "000000x"}).status_code, 400)

    def test_avatar(self):
        auth, _, _ = self.account()
        self.assertEqual(self.client.get("/api/auth/me/avatar", headers=auth).status_code, 404)
        bad = self.client.post("/api/auth/me/avatar", headers=auth,
                               data={"file": (io.BytesIO(b"<svg>"), "a.png")})
        self.assertEqual(bad.status_code, 400)
        self.assertEqual(self.client.post("/api/auth/me/avatar", headers=auth,
                                          data={"file": (io.BytesIO(PNG), "a.png")}).status_code, 200)
        self.assertEqual(self.client.get("/api/auth/me/avatar", headers=auth).status_code, 200)
        self.assertEqual(self.client.delete("/api/auth/me/avatar", headers=auth).status_code, 200)
        self.assertEqual(self.client.get("/api/auth/me/avatar", headers=auth).status_code, 404)

    def test_delete_account_removes_payment_data(self):
        auth, app_id, _ = self.account()
        self.client.post("/api/billing/payments", headers=auth, json={"plan": "pro_base"})
        pid = self.client.get("/api/billing", headers=auth).json["requests"][0]["id"]
        self.assertEqual(self.client.post(f"/api/billing/payments/{pid}/proof", headers=auth,
                                          data={"file": (io.BytesIO(PNG), "p.png")}).status_code, 200)
        self.assertEqual(self.client.delete("/api/auth/me", headers=auth,
                                            json={"password": "teste-1234"}).status_code, 200)
        self.assertFalse((billing.PROOFS_DIR / f"{pid}.png").exists(), "o comprovativo ficou no servidor")
        self.assertIsNone(api._db_run("SELECT id FROM payment_requests WHERE id = %s", (pid,), "one"))

    # --- isolamento entre contas
    def test_another_account_sees_nothing(self):
        _, ana, _ = self.account()
        rui, _, _ = self.account()
        job = self.done_job(ana)
        self.assertEqual(self.client.get("/api/v1/videos", headers=rui).json["count"], 0)
        for method, path in (("get", f"/api/progress/{job}"), ("get", f"/api/file/{job}"),
                             ("delete", f"/api/videos/{job}"), ("post", f"/api/videos/{job}/release")):
            self.assertEqual(getattr(self.client, method)(path, headers=rui).status_code, 404, path)
        self.assertEqual(self.client.post("/api/convert/mp3", headers=rui,
                                          json={"job_id": job}).status_code, 404)

    def test_routes_need_a_session(self):
        for method, path in (("get", "/api/v1/videos"), ("post", "/api/download"), ("post", "/api/info"),
                             ("get", "/api/billing"), ("get", "/api/account/export"), ("post", "/api/contact")):
            self.assertEqual(getattr(self.client, method)(path).status_code, 401, path)

    # --- downloads
    def test_links_to_the_server_network_are_refused(self):
        auth, _, _ = self.account()
        for url in ("http://127.0.0.1/", "http://localhost:3306/", "http://192.168.1.1/",
                    "http://169.254.169.254/latest", "http://[::1]/", "file:///etc/passwd", "nada"):
            for path in ("/api/info", "/api/download"):
                res = self.client.post(path, headers=auth, json={"url": url})
                self.assertEqual(res.status_code, 400, f"{path} {url}")

    def test_file_release_and_delete(self):
        auth, app_id, _ = self.account()
        job = self.done_job(app_id, "musica.mp3")
        self.assertEqual(self.client.get(f"/api/file/{job}", headers=auth).data, b"conteudo")
        self.assertEqual(self.client.post(f"/api/videos/{job}/release", headers=auth).status_code, 200)
        self.assertEqual(self.client.get(f"/api/file/{job}", headers=auth).status_code, 404)
        self.assertEqual(self.client.delete(f"/api/videos/{job}", headers=auth).status_code, 200)
        self.assertEqual(self.client.delete(f"/api/videos/{job}", headers=auth).status_code, 404)

    def test_bad_values_do_not_crash(self):
        auth, _, _ = self.account()
        for path, body in (("/api/download", {"url": "https://exemplo.test/v", "height": "x"}),
                           ("/api/download", {"url": 5}), ("/api/info", {"url": ["a"]}),
                           ("/api/auth/login", {"email": 1, "password": 2}),
                           ("/api/contact", {"kind": 1})):
            res = self.client.post(path, headers=auth, json=body)
            self.assertLess(res.status_code, 500, f"{path} {body} -> {res.status_code}")
        res = self.client.post("/api/download", headers=auth, json=["lista"])
        self.assertLess(res.status_code, 500, "corpo que não é um objeto")

    def test_contact_export_qr(self):
        auth, _, _ = self.account()
        res = self.client.post("/api/contact", headers=auth, json={
            "kind": "complaint", "name": "A", "email": "a@b.test", "subject": "S", "message": "Mensagem"})
        self.assertEqual(res.status_code, 201)
        self.assertEqual(self.client.get("/api/account/export", headers=auth).status_code, 200)
        self.assertEqual(self.client.get("/api/qrcode?url=ola", headers=auth).status_code, 200)
        self.assertEqual(self.client.get("/api/qrcode?url=ola&format=gif", headers=auth).status_code, 400)

    # --- reforço
    def test_register_is_limited_per_address(self):
        api._db_run("DELETE FROM register_attempts")
        api.REGISTER_MAX_PER_HOUR = 3
        try:
            for _ in range(3):
                self.account()
            res = self.client.post("/api/auth/register", json={
                "name": "X", "email": "mais@exemplo.test", "password": "teste-1234"})
            self.assertEqual(res.status_code, 429, res.json)
            other = self.client.post("/api/auth/register", environ_base={"REMOTE_ADDR": "10.9.8.7"}, json={
                "name": "X", "email": "outro@exemplo.test", "password": "teste-1234"})
            self.assertEqual(other.status_code, 201, other.json)
        finally:
            api.REGISTER_MAX_PER_HOUR = 1000
            api._db_run("DELETE FROM register_attempts")

    def test_big_requests_are_refused(self):
        auth, _, _ = self.account()
        big = "a" * (api.MAX_BODY_BYTES + 1)
        for path in ("/api/auth/register", "/api/contact"):
            res = self.client.post(path, headers=auth, json={"message": big})
            self.assertEqual(res.status_code, 413, path)
            self.assertIn("error", res.json)
        # A conversão continua a aceitar ficheiros grandes.
        api_tool, api._tool = api._tool, lambda name: name
        try:
            res = self.client.post("/api/convert/mp3", headers=auth, content_type="multipart/form-data",
                                   data={"file": (io.BytesIO(big.encode()), "grande.mp4")})
        finally:
            api._tool = api_tool
        self.assertEqual(res.status_code, 200, res.json)

    def test_refuses_to_start_without_a_secret(self):
        for secret in ("", "dev-secret-change-in-production", "curto"):
            run = subprocess.run([sys.executable, "-c", "import app"], capture_output=True, text=True,
                                 cwd=os.path.dirname(os.path.abspath(__file__)),
                                 env={**os.environ, "JWT_SECRET_KEY": secret})
            self.assertNotEqual(run.returncode, 0, repr(secret))
            self.assertIn("JWT_SECRET_KEY", run.stderr)


class OwnFfmpeg(unittest.TestCase):
    """A pasta `bin` só conta se os dois programas arrancarem."""

    def program(self, folder, name, body):
        (folder / name).write_text(body)
        (folder / name).chmod(0o755)

    def test_only_working_programs_are_used(self):
        folder = Path(tempfile.mkdtemp(prefix="flw-bin-"))
        self.assertEqual(api.own_ffmpeg(folder), (None, "falta ffmpeg"))
        self.program(folder, "ffmpeg", "#!/bin/sh\nexit 0\n")
        self.assertEqual(api.own_ffmpeg(folder), (None, "falta ffprobe"))
        self.program(folder, "ffprobe", "isto nao e um programa")
        self.assertIsNone(api.own_ffmpeg(folder)[0])
        self.program(folder, "ffprobe", "#!/bin/sh\nexit 1\n")
        self.assertEqual(api.own_ffmpeg(folder), (None, "ffprobe: terminou com o código 1"))
        self.program(folder, "ffprobe", "#!/bin/sh\nexit 0\n")
        self.assertEqual(api.own_ffmpeg(folder), (str(folder), None))


class AudioFormat(unittest.TestCase):
    """O pedido de áudio tem de escolher um formato com som, mesmo sem faixa só de áudio."""

    def chosen(self, formats):
        info = {"id": "x", "title": "x", "extractor": "facebook", "extractor_key": "Facebook",
                "webpage_url": "https://exemplo.test/x",
                "formats": [{"url": f"https://exemplo.test/{f['format_id']}", **f} for f in formats]}
        with api.yt_dlp.YoutubeDL({"quiet": True, "format": api.build_format("audio", None, None, True),
                                   "simulate": True}) as ydl:
            return ydl.process_ie_result(info, download=False)["format_id"]

    video = {"format_id": "v", "ext": "mp4", "vcodec": "avc1", "acodec": "none", "height": 1920}

    def test_prefers_the_audio_track(self):
        audio = {"format_id": "a", "ext": "m4a", "vcodec": "none", "acodec": "mp4a.40.5"}
        self.assertEqual(self.chosen([self.video, {"format_id": "hd", "ext": "mp4"}, audio]), "a")

    def test_falls_back_to_the_muxed_file_not_the_silent_video(self):
        muxed = [{"format_id": "sd", "ext": "mp4"}, {"format_id": "hd", "ext": "mp4"}]
        self.assertEqual(self.chosen([*muxed, self.video]), "hd")


class SilentFacebook(unittest.TestCase):
    """Quando uma versão chega sem som, a app experimenta as outras."""

    def run_job(self, with_sound, mode="audio", url="https://www.facebook.com/share/r/x/"):
        job = uuid.uuid4().hex
        api.save_job(job, initial={"id": job, "user_id": None, "url": url, "format_id": None, "status": "queued",
                                   "percent": 0, "speed": "", "eta": "", "files": [], "error": None,
                                   "created_at": "2026-12-29T10:00:00+00:00"})
        tried = self.tried = []

        class Fake:
            def __init__(self, opts):
                self.format = opts["format"]

            def __enter__(self):
                return self

            def __exit__(self, *args):
                return False

            def extract_info(self, url, download):
                return {"title": "clip"}

            def process_ie_result(self, info, download):
                tried.append(self.format)
                sound = self.format in with_sound
                (api.DOWNLOAD_DIR / job / "clip.mp4").write_bytes(b"som" if sound else b"mudo")
                if mode == "audio" and not sound:
                    raise api.DownloadError("Postprocessing: unable to obtain file audio codec with ffprobe")

        with mock.patch.object(api.yt_dlp, "YoutubeDL", Fake), \
                mock.patch.object(api, "has_sound", lambda path: path.read_bytes() == b"som"):
            api.run_download(job, url, mode)
        result = api.load_job(job)
        api.delete_job(job)
        return result

    def test_audio_moves_to_the_next_version(self):
        result = self.run_job({"sd"})
        self.assertEqual((result["status"], len(self.tried), self.tried[-1]), ("done", 2, "sd"))

    def test_video_moves_to_the_next_version(self):
        result = self.run_job({"hd"}, mode="video")
        self.assertEqual((result["status"], self.tried[1:]), ("done", ["sd", "hd"]))

    def test_all_silent_gives_a_clear_message(self):
        result = self.run_job(set())
        self.assertEqual(result["status"], "error")
        self.assertIn("não tem som", result["error"])

    def test_other_sites_are_not_retried(self):
        result = self.run_job(set(), mode="video", url="https://exemplo.test/v")
        self.assertEqual((result["status"], len(self.tried)), ("done", 1))


if __name__ == "__main__":
    unittest.main()
