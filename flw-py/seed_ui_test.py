"""Conta e ficheiros de teste para os testes de ecrã (integration_test/). Só para a base local.

    DB_NAME=flw_manual_test DOWNLOAD_DIR=<pasta> python seed_ui_test.py

Para ver a administração local, arranca a API com ADMIN_PASSWORD=so-para-o-teste-local (só localhost).
"""
import os
import subprocess
import uuid

assert os.environ.get("DB_NAME", "").endswith("_test"), "usa uma base de teste"
os.environ["SMTP_URL"] = ""  # nunca envia emails a sério

import app as api  # noqa: E402

EMAIL, PASSWORD = "ui@exemplo.test", "teste-1234"  # conta só de testes

api._db_run("DELETE FROM users WHERE email IN (%s, %s)", (EMAIL, "novo@exemplo.test"))
res = api.app.test_client().post("/api/auth/register",
                                 json={"name": "Conta UI", "email": EMAIL, "password": PASSWORD})
uid = res.json["user"]["id"]
for title, name, args in (
        ("Video de teste", "video.mp4", ["-f", "lavfi", "-i", "testsrc=size=640x360:rate=25", "-f", "lavfi", "-i",
                                          "sine=frequency=440", "-t", "20", "-pix_fmt", "yuv420p", "-shortest"]),
        ("Musica de teste", "musica.mp3", ["-f", "lavfi", "-i", "sine=frequency=330", "-t", "20"])):
    job = uuid.uuid4().hex
    folder = api.DOWNLOAD_DIR / job
    folder.mkdir(parents=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args, str(folder / name)], check=True)
    api.save_job(job, initial={
        "id": job, "user_id": uid, "url": f"https://exemplo.test/{name}", "title": title,
        "format_id": "bestaudio/best" if name.endswith("mp3") else None, "status": "done", "percent": 100,
        "speed": "", "eta": "", "files": [name], "file_path": str(folder / name), "error": None,
        "created_at": "2026-12-28T10:00:00+00:00"})
# Exemplos para a app e a administração.
import scheduler  # noqa: E402
import store  # noqa: E402

store.ensure(api._db_run)
for table in ("ads", "notifications", "contact_messages", "payment_requests"):
    api._db_run(f"DELETE FROM {table}")
api._db_run("INSERT INTO ads (title, placement, link_url, created_at) VALUES "
            "('Anúncio de teste', 'home_banner', 'https://example.com', %s)", (store.now(),))
scheduler.notify(api._db_run, "Novidade", "Há planos novos para experimentares.", "all")
auth = {"Authorization": f"Bearer {res.json['access_token']}"}
client = api.app.test_client()
for kind, subject in (("report", "Vídeo impróprio"), ("complaint", "Download falhou"), ("contact", "Uma dúvida")):
    client.post("/api/contact", headers=auth, json={"kind": kind, "name": "Conta UI", "email": EMAIL,
                                                     "subject": subject, "message": "Mensagem de exemplo."})
# O pedido por aprovar é de outra conta, para a conta UI poder pedir um plano no teste.
api._db_run("DELETE FROM users WHERE email = %s", ("paga@exemplo.test",))
other = client.post("/api/auth/register", json={"name": "Cliente", "email": "paga@exemplo.test",
                                                  "password": PASSWORD})
client.post("/api/billing/payments", headers={"Authorization": f"Bearer {other.json['access_token']}"},
            json={"plan": "pro_plus"})
print("conta de teste pronta")
