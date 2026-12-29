"""Testa a administração e as rotas ligadas a ela, numa base MySQL própria apagada no fim.

    python test_admin.py
"""
from unittest import mock
import mailer
import email_templates
import gzip
import hashlib
import io
import os
import re
import shutil
import tarfile
import tempfile
import unittest
import uuid
import zipfile
from datetime import timedelta
from pathlib import Path

TEST_DB = "flw_admin_test"
PASSWORD = "so-para-o-teste-1234"
TMP = Path(tempfile.mkdtemp(prefix="flw-test-"))
os.environ.update(DB_NAME=TEST_DB, SMTP_URL="", FLW_MULTIPROCESS="0", ADMIN_PASSWORD=PASSWORD,
                  DOWNLOAD_DIR=str(TMP / "downloads"), BACKUP_DIR=str(TMP / "backups"),
                  YTDLP_COOKIES=str(TMP / "cookies.txt"), COOKIES_UPLOAD_TOKEN="t" * 40)

import app as api  # noqa: E402
import appapi  # noqa: E402
import billing  # noqa: E402
import mailer  # noqa: E402
import scheduler  # noqa: E402
import store  # noqa: E402
from panel import releases, site  # noqa: E402

api.start_job = lambda *args: None
api._background_scheduler = lambda: None  # os testes chamam o agendador quando querem
api.REGISTER_MAX_PER_HOUR = 1000
store.CACHE_SECONDS = 0
mailer.OUTBOX = TMP / "emails.log"
billing.PROOFS_DIR = TMP / "uploads" / "proofs"
scheduler.UPLOADS_DIR = TMP / "uploads"
site.MEDIA_DIR = TMP / "uploads" / "site"
releases.RELEASES_DIR = TMP / "releases"
# Com cookies válidos já no sítio, a API usa este ficheiro e nunca o real.
(TMP / "cookies.txt").write_text("# Netscape HTTP Cookie File\n.youtube.com\tTRUE\t/\tTRUE\t0\ta\tb\n")

PAGES = ("/admin/", "/admin/payments", "/admin/plans", "/admin/ads", "/admin/users", "/admin/staff",
         "/admin/messages", "/admin/notifications", "/admin/emails", "/admin/blocking", "/admin/insights",
         "/admin/site", "/admin/releases", "/admin/security", "/admin/backups", "/admin/server", "/admin/audit")


class Base(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        assert api.DB_CONFIG["database"] == TEST_DB
        store.ensure(api._db_run)

    def setUp(self):
        self.db = api._db_run
        for table in ("admin_failures", "app_settings", "audit_log", "blocked_rules", "ads", "notifications",
                      "email_outbox", "register_attempts", "app_releases"):
            self.db(f"DELETE FROM {table}")
        store._cache.clear()
        api.login_failures.clear()
        billing.load(self.db)
        self.client = api.app.test_client()

    def account(self):
        email = f"{uuid.uuid4().hex[:8]}@exemplo.test"
        res = self.client.post("/api/auth/register",
                               json={"name": "Ana", "email": email, "password": "teste-1234"})
        self.assertEqual(res.status_code, 201, res.json)
        return {"Authorization": f"Bearer {res.json['access_token']}"}, res.json["user"]["id"], email

    def login(self, email="", password=PASSWORD, client=None):
        client = client or self.client
        res = client.post("/admin/login", data={"email": email, "password": password})
        self.assertEqual(res.status_code, 302, res.text[:300])
        csrf = re.search(r'data-csrf="(\w+)"', client.get("/admin/insights").text
                         if not email else client.get("/admin/messages").text)
        self.csrf = csrf.group(1)
        return self.csrf

    def post(self, path, client=None, **data):
        return (client or self.client).post(path, data={"csrf": self.csrf, **data})


class Access(Base):
    def test_locked_without_login(self):
        for path in PAGES:
            self.assertEqual(self.client.get(path).status_code, 401, path)
        self.assertEqual(self.client.get("/admin/live").status_code, 401)

    def test_disabled_without_password(self):
        os.environ["ADMIN_PASSWORD"] = "curta"
        try:
            self.assertEqual(self.client.get("/admin/").status_code, 404)
        finally:
            os.environ["ADMIN_PASSWORD"] = PASSWORD

    def test_every_page_opens_for_the_owner(self):
        self.account()
        self.login()
        for path in PAGES:
            res = self.client.get(path)
            self.assertEqual(res.status_code, 200, path)
            self.assertIn("Content-Security-Policy", res.headers)
        live = self.client.get("/admin/live").json
        self.assertTrue(live["cards"] and live["charts"])

    def test_post_without_csrf(self):
        self.login()
        self.assertEqual(self.client.post("/admin/blocking/save",
                                          data={"kind": "domain", "value": "mau.test"}).status_code, 400)

    def test_too_many_attempts(self):
        for _ in range(5):
            self.assertEqual(self.client.post("/admin/login", data={"password": "x"}).status_code, 401)
        self.assertEqual(self.client.post("/admin/login", data={"password": PASSWORD}).status_code, 429)

    def test_session_expires_and_polling_does_not_keep_it_alive(self):
        self.login()
        old = store.now() - timedelta(minutes=479)
        self.db("UPDATE admin_sessions SET last_seen = %s", (old,))
        self.assertEqual(self.client.get("/admin/live").status_code, 200)
        self.assertEqual(self.db("SELECT MAX(last_seen) AS m FROM admin_sessions", (), "one")["m"], old)
        self.db("UPDATE admin_sessions SET last_seen = %s", (store.now() - timedelta(minutes=481),))
        self.assertEqual(self.client.get("/admin/live").status_code, 401)
        self.assertEqual(self.client.get("/admin/users").status_code, 401)

    def test_logout_really_ends_the_session(self):
        self.login()
        token = self.client.get_cookie("flw_admin", path="/admin").value
        self.post("/admin/logout")
        self.client.set_cookie("flw_admin", token, path="/admin")
        self.assertEqual(self.client.get("/admin/users").status_code, 401)

    def test_staff_only_reaches_what_the_role_allows(self):
        self.db("DELETE FROM admin_users")
        self.login()
        self.post("/admin/staff/save", name="Rui", email="rui@flw.test", role="support",
                  password="palavra-longa-1")
        other = api.app.test_client()
        owner_csrf = self.csrf
        self.login("rui@flw.test", "palavra-longa-1", other)
        for path, expected in (("/admin/users", 200), ("/admin/messages", 200), ("/admin/payments", 403),
                               ("/admin/staff", 403), ("/admin/security", 403), ("/admin/backups", 403)):
            self.assertEqual(other.get(path).status_code, expected, path)
        self.assertEqual(self.post("/admin/plans/reward", other, amount_kz="9", goal="1").status_code, 403)
        member = self.db("SELECT id FROM admin_users", (), "one")["id"]
        self.csrf = owner_csrf
        self.post("/admin/staff/save", id=member, role="support", active="0")
        self.assertEqual(other.get("/admin/users").status_code, 401)

    def test_ip_allowlist_cannot_lock_the_owner_out(self):
        self.login()
        self.post("/admin/security/save", allowed_ips="10.1.1.1")
        self.assertEqual(self.client.get("/admin/security").status_code, 200)
        self.assertEqual(store.get(self.db, "security")["allowed_ips"], "")


class Money(Base):
    def test_payment_approval_and_custom_plan(self):
        auth, uid, _ = self.account()
        self.login()
        self.post("/admin/plans/save", id="estudante", label="Estudante", price="1500", days="60",
                  storage_mb="2048", ttl_minutes="600", daily="20", hq="5", qr="10", active="1",
                  benefits="20 por dia")
        self.assertIn("estudante", [p["id"] for p in self.client.get("/api/billing", headers=auth).json["plans"]])
        res = self.client.post("/api/billing/payments", headers=auth, json={"plan": "estudante"})
        self.assertEqual(res.status_code, 201, res.json)
        form = {"reference": res.json["reference"], "action": "approve"}
        self.post("/admin/review", **form)
        self.post("/admin/review", **form)
        self.assertEqual(billing.plan_of(self.db, uid), "estudante")
        rows = self.db("SELECT s.plan, DATEDIFF(s.renews_at, s.started_at) AS days FROM subscriptions s "
                       "JOIN users u ON u.id = s.user_id WHERE u.app_id = %s", (uid,), "all")
        self.assertEqual([(r["plan"], r["days"]) for r in rows], [("estudante", 60)])
        # Retirado de venda: quem já o tem mantém-no, ninguém o pode pedir.
        self.post("/admin/plans/save", id="estudante", label="Estudante", price="1500", days="60",
                  storage_mb="2048", ttl_minutes="600", daily="20", hq="5", qr="10")
        billing.load(self.db)
        self.assertEqual(billing.plan_of(self.db, uid), "estudante")
        other, _, _ = self.account()
        self.assertEqual(self.client.post("/api/billing/payments", headers=other,
                                          json={"plan": "estudante"}).status_code, 400)

    def test_reward_is_configurable(self):
        self.login()
        self.post("/admin/plans/reward", amount_kz="500", goal="3", enabled="1")
        self.assertEqual(self.client.get("/api/app/config").json["reward"],
                         {"enabled": True, "amount_kz": 500, "goal": 3})


class People(Base):
    ANSWERS = [{"question": 1, "answer": "Escola Nº 5"}, {"question": 2, "answer": "Lubango"},
               {"question": 3, "answer": "Bolinha"}]

    def test_sensitive_actions_need_the_three_answers(self):
        auth, uid, email = self.account()
        self.assertEqual(self.client.put("/api/account/questions", headers=auth,
                                         json={"password": "errada-00", "items": self.ANSWERS}).status_code, 400)
        self.assertEqual(self.client.put("/api/account/questions", headers=auth,
                                         json={"password": "teste-1234", "items": self.ANSWERS[:2]}).status_code, 400)
        self.assertEqual(self.client.put("/api/account/questions", headers=auth,
                                         json={"password": "teste-1234", "items": self.ANSWERS}).status_code, 200)
        self.db("DELETE FROM admin_users")
        self.login()
        self.post("/admin/staff/save", name="Rui", email="rui@flw.test", role="support",
                  password="palavra-longa-1")
        support = api.app.test_client()
        self.login("rui@flw.test", "palavra-longa-1", support)

        def change():
            self.post("/admin/users/action", support, uid=uid, action="email", email="novo-" + email,
                      reason="um motivo comprido")
            return self.db("SELECT email FROM users WHERE app_id = %s", (uid,), "one")["email"]

        self.assertEqual(change(), email)
        self.post(f"/admin/users/{uid}/verify", support, a1="escola no 5", a2="Huambo", a3="bolinha")
        self.assertEqual(change(), email)
        self.post(f"/admin/users/{uid}/verify", support, a1="  ESCOLA Nº 5 ", a2="lubango", a3="Bolinha")
        self.assertEqual(change(), "novo-" + email)

    def test_block_and_unblock(self):
        auth, uid, _ = self.account()
        self.login()
        self.post("/admin/users/action", uid=uid, action="block", reason="abuso")
        self.assertEqual(self.client.get("/api/auth/me", headers=auth).status_code, 401)
        self.post("/admin/users/action", uid=uid, action="unblock")
        self.assertEqual(self.client.get("/api/auth/me", headers=auth).status_code, 200)

    def test_names_are_escaped(self):
        self.client.post("/api/auth/register", json={"name": "<script>x</script>", "email": "x@exemplo.test",
                                                     "password": "teste-1234"})
        self.login()
        self.assertNotIn("<script>x</script>", self.client.get("/admin/users").text)


class Communication(Base):
    def test_messages_are_separated_and_answered(self):
        auth, _, _ = self.account()
        for kind, subject in (("report", "Vídeo abusivo"), ("complaint", "Cobrança errada"),
                              ("contact", "Uma dúvida"), ("contact", "Denúncia: antiga")):
            self.client.post("/api/contact", headers=auth, json={
                "kind": kind, "name": "Ana", "email": "ana@exemplo.test", "subject": subject, "message": "texto"})
        self.login()
        boxes = {b: self.client.get(f"/admin/messages?box={b}").text for b in ("report", "complaint", "contact")}
        self.assertIn("Vídeo abusivo", boxes["report"])
        self.assertIn("Denúncia: antiga", boxes["report"])
        self.assertNotIn("Cobrança errada", boxes["report"])
        self.assertIn("Cobrança errada", boxes["complaint"])
        self.assertIn("Uma dúvida", boxes["contact"])
        self.assertNotIn("Denúncia: antiga", boxes["contact"])
        row = self.db("SELECT id FROM contact_messages WHERE subject = 'Uma dúvida'", (), "one")
        self.post("/admin/messages/update", id=row["id"], status="done", reply="Aqui vai a resposta")
        done = self.db("SELECT status, reply FROM contact_messages WHERE id = %s", (row["id"],), "one")
        self.assertEqual((done["status"], done["reply"]), ("done", "Aqui vai a resposta"))

    def test_notifications_reach_the_right_people_at_the_right_time(self):
        auth, uid, email = self.account()
        other, _, _ = self.account()
        self.login()
        self.post("/admin/notifications/create", title="Para todos", body="b", audience="all", kind="info")
        self.post("/admin/notifications/create", title="Só tu", body="b", audience="user", email=email,
                  kind="warning")
        self.post("/admin/notifications/create", title="Pagos", body="b", audience="paid", kind="info")
        self.post("/admin/notifications/create", title="Mais tarde", body="b", audience="all", kind="info",
                  send_at="2099-01-01T10:00")

        def titles(headers):
            return {i["title"] for i in self.client.get("/api/notifications", headers=headers).json["items"]}

        self.assertEqual(titles(auth) - {"Bem-vindo ao FLW Downloader"}, {"Para todos", "Só tu"})
        self.assertEqual(titles(other) - {"Bem-vindo ao FLW Downloader"}, {"Para todos"})
        items = self.client.get("/api/notifications", headers=auth).json["items"]
        self.client.post("/api/notifications/read", headers=auth, json={"ids": [i["id"] for i in items]})
        self.assertEqual(self.client.get("/api/notifications", headers=auth).json["unread"], 0)

    def test_email_queue_and_scheduler(self):
        self.db("DELETE FROM users")
        for _ in range(7):
            self.account()
        self.login()
        self.post("/admin/emails/send", audience="all", subject="Novidades", body="Olá")
        waiting = "SELECT COUNT(*) AS n FROM email_outbox WHERE sent_at IS NULL"
        self.assertEqual(self.db(waiting, (), "one")["n"], 2)
        self.assertEqual(scheduler.run(self.db, api.get_db)["emails"], 2)
        self.assertEqual(self.db(waiting, (), "one")["n"], 0)


    def test_email_name_and_app_button(self):
        self.db("DELETE FROM users")
        self.account()
        user = self.db("SELECT name, email FROM users", (), "one")
        self.login()
        self.post("/admin/emails/send", audience="user", email=user["email"], subject="Olá {nome}",
                  body="Olá, {nome}!\n[botão]")
        row = self.db("SELECT subject, body FROM email_outbox ORDER BY id DESC LIMIT 1", (), "one")
        self.assertEqual(row["subject"], f"Olá {user['name']}")
        with mock.patch.dict(os.environ, {"PUBLIC_URL": "https://exemplo.test"}):
            _, text, page = email_templates.render("admin_message", row)
        self.assertEqual(text.count("Olá, "), 1)
        self.assertIn('href="https://exemplo.test/abrir"', page)
        self.assertNotIn("[botão]", page)
        self.assertEqual(self.client.get("/abrir").status_code, 200)


    def test_unsubscribe(self):
        self.db("DELETE FROM users")
        self.db("DELETE FROM email_outbox")
        self.account()
        email = self.db("SELECT email FROM users", (), "one")["email"]
        _, _, page = email_templates.render("admin_message", {"subject": "A", "body": "B", "unsubscribe_email": email})
        self.assertIn("newsletter.html?t=", page)
        token = email_templates.unsubscribe_token(email)
        self.assertEqual(self.client.post(f"/newsletter/cancelar/{token}x").status_code, 400)
        self.client.get(f"/newsletter/cancelar/{token}")
        self.assertIn(email, scheduler.audience_emails(self.db, "all"))
        self.assertEqual(self.client.post(f"/newsletter/cancelar/{token}").status_code, 200)
        self.assertNotIn(email, scheduler.audience_emails(self.db, "all"))


    def test_email_keeps_pasted_accents(self):
        self.login()
        self.post("/admin/emails/send", audience="user", email="a@exemplo.test",
                  subject="na\u0303o", body="Ola\u0301\n[bota\u0303o]")
        row = self.db("SELECT subject, body FROM email_outbox ORDER BY id DESC LIMIT 1", (), "one")
        self.assertEqual((row["subject"], row["body"].split()), ("n\u00e3o", ["Ol\u00e1", "[bot\u00e3o]"]))


class Content(Base):
    def test_ads(self):
        auth, _, _ = self.account()
        self.login()
        self.post("/admin/ads/save", title="Mau", placement="home_banner", link_url="javascript:alert(1)",
                  active="1")
        self.post("/admin/ads/save", title="Bom", placement="home_banner", link_url="https://exemplo.test",
                  active="1")
        self.post("/admin/ads/save", title="Do site", placement="web_header", active="1")
        ads = self.client.get("/api/app/ads", headers=auth).json["ads"]
        self.assertEqual({k: v["title"] for k, v in ads.items()}, {"home_banner": "Bom"})
        self.client.post(f"/api/ads/{ads['home_banner']['id']}/click")
        row = self.db("SELECT impressions, clicks FROM ads WHERE title = 'Bom'", (), "one")
        self.assertEqual((row["impressions"], row["clicks"]), (1, 1))
        home = self.client.get("/").text
        self.assertIn("Do site", home)
        self.assertIn("Bom", home)  # os anúncios da app também aparecem no site
        ad = self.db("SELECT id FROM ads WHERE title = 'Bom'", (), "one")["id"]
        page = self.client.get(f"/admin/ads?id={ad}").text
        self.assertIn('class="panel card-edit"', page)
        self.assertNotIn('class="panel card-edit"', self.client.get("/admin/ads").text)

    def test_google_ads(self):
        auth, _, _ = self.account()
        self.assertEqual(self.client.get("/ads.txt").status_code, 404)
        self.login()
        self.post("/admin/ads/google", enabled="1", adsense_client="errado")
        self.assertEqual(store.get(self.db, "google_ads")["adsense_client"], "")
        unit = "ca-app-pub-3940256099942544/6300978111"
        self.post("/admin/ads/google", enabled="1", adsense_client="ca-pub-1234567890123456",
                  slot_top="1234567890", admob_banner=unit)
        home = self.client.get("/").text
        self.assertIn('data-google="1234567890"', home)
        self.assertIn('data-accept="accept_ads"', home)
        self.assertEqual(self.client.get("/ads.txt").text,
                         "google.com, pub-1234567890123456, DIRECT, f08c47fec0942fa0\n")
        self.assertEqual(self.client.get("/api/app/ads", headers=auth).json["google"], {"banner": unit})
        self.post("/admin/ads/google", adsense_client="ca-pub-1234567890123456", admob_banner=unit)
        self.assertNotIn("data-google=", self.client.get("/").text)
        self.assertEqual(self.client.get("/api/app/ads", headers=auth).json["google"], {"banner": ""})

    def test_ad_format(self):
        self.login()
        self.post("/admin/ads/save", title="Caixa", placement="app_all", format="medium", active="1")
        self.assertIn('data-format="medium"', self.client.get("/").text)

    def test_site_visits_need_consent(self):
        total = lambda: int(self.db("SELECT COALESCE(SUM(total), 0) AS n FROM usage_events "
                                    "WHERE event = 'screen' AND platform = 'web'", (), "one")["n"])
        before = total()
        self.client.post("/api/site/visit", json={"screen": "home"})
        self.assertEqual(total(), before)
        self.client.set_cookie("flw_consent", "accept")
        self.assertEqual(self.client.post("/api/site/visit", json={"screen": "home"}).status_code, 200)
        self.assertEqual(self.client.post("/api/site/visit", json={"screen": "outro"}).status_code, 400)
        self.assertEqual(total(), before + 1)

    def test_blocked_content(self):
        auth, _, _ = self.account()
        self.login()
        self.post("/admin/blocking/save", kind="domain", value="https://www.example.com/x", reason="Proibido")
        for path in ("/api/info", "/api/download"):
            res = self.client.post(path, headers=auth, json={"url": "https://www.example.com/video"})
            self.assertEqual((res.status_code, res.json.get("code")), (403, "blocked"), path)
        self.assertIsNone(appapi.blocked_reason(self.db, "https://notexample.com/video"))

    def test_usage_is_aggregated(self):
        auth, _, _ = self.account()
        headers = {**auth, "X-FLW-Platform": "android"}
        self.db("DELETE FROM usage_events")
        self.db("DELETE FROM usage_days")
        self.client.post("/api/app/events", headers=headers, json={"events": [
            {"event": "screen", "value": "downloads"}, {"event": "screen", "value": "downloads"},
            {"event": "screen", "value": "https://segredo"}, {"event": "outro", "value": "x"}]})
        data = appapi.usage_summary(self.db)
        self.assertEqual(data["groups"], {"screen": [("downloads", 2)]})
        self.assertEqual(data["platforms"], [("android", 1)])

    def test_site_pages_menu_and_images(self):
        self.login()
        self.post("/admin/site/texts", brand="Marca Nova", title="T", heading="H", footer="F",
                  announcement="Manutenção sábado")
        self.post("/admin/site/page", slug="ajuda", title="Ajuda", published="1",
                  body="## Olá\n<script>x</script>\n[mau](javascript:alert(1)) [bom](https://exemplo.test)")
        self.post("/admin/site/menu", location="footer", label="Ajuda rápida", url="/p/ajuda")
        self.post("/admin/site/menu", location="footer", label="Perigo", url="javascript:alert(1)")
        home = self.client.get("/").text
        for text in ("Marca Nova", "Manutenção sábado", "Ajuda rápida"):
            self.assertIn(text, home)
        self.assertNotIn("Perigo", home)
        self.assertNotIn("demo123456", home)
        page = self.client.get("/p/ajuda").text
        self.assertNotIn("<script>x</script>", page)
        self.assertNotIn('href="javascript', page)
        self.assertIn('href="https://exemplo.test"', page)
        self.assertEqual(self.client.get("/p/termos").status_code, 200)
        res = self.client.post("/admin/site/media", data={
            "csrf": self.csrf, "file": (io.BytesIO(b"<svg onload=x>"), "a.png")})
        self.assertFalse(site.MEDIA_DIR.is_dir() and list(site.MEDIA_DIR.iterdir()), res.status_code)
        self.client.post("/admin/site/media", data={
            "csrf": self.csrf, "file": (io.BytesIO(b"\x89PNG\r\n\x1a\n123"), "a.png")})
        name = next(site.MEDIA_DIR.iterdir()).name
        self.assertEqual(self.client.get(f"/site-media/{name}").status_code, 200)

    def test_maintenance_and_closed_registration(self):
        auth, _, _ = self.account()
        self.login()
        self.post("/admin/security/save", maintenance="1")
        self.assertEqual(self.client.get("/api/auth/me", headers=auth).status_code, 503)
        self.assertEqual(self.client.get("/api/health").status_code, 200)
        self.post("/admin/security/save")
        self.assertEqual(self.client.post("/api/auth/register", json={}).status_code, 403)


class Releases(Base):
    @staticmethod
    def apk(folder="lib/arm64-v8a/"):
        data = io.BytesIO()
        with zipfile.ZipFile(data, "w") as z:
            z.writestr("AndroidManifest.xml", "x")
            z.writestr(folder + "libapp.so", "x" * 100)
        return data.getvalue()

    def upload(self, content, **data):
        fields = {"version": "1.1.0", "build": "2", "notes": "## Novo\n- Sobre a app", **data}
        return self.post("/admin/releases/upload", arm64=(io.BytesIO(content), "app.apk"), **fields)

    def test_publish_check_and_download(self):
        self.assertEqual(self.client.get("/api/app/version").json["build"], 0)
        self.login()
        content = self.apk()
        self.upload(content)  # rascunho: ainda não é proposto a ninguém
        self.assertEqual(self.client.get("/api/app/version").json["build"], 0)
        name = "flw-downloader-1.1.0-arm64-v8a.apk"
        self.assertEqual(self.client.get(f"/download/{name}").status_code, 404)
        self.upload(content, published="1")
        info = self.client.get("/api/app/version?abi=arm64-v8a").json
        self.assertEqual((info["version"], info["build"], info["url"]), ("1.1.0", 2, f"/download/{name}"))
        self.assertEqual(info["sha256"], hashlib.sha256(content).hexdigest())
        res = self.client.get(info["url"])
        self.assertEqual(res.data, content)
        res.close()
        self.assertEqual(self.client.get("/api/app/version?abi=armeabi-v7a").json["build"], 0)
        self.assertIn("Sobre a app", self.client.get(info["notes_url"]).text)
        self.assertEqual(self.client.get("/versoes").status_code, 200)

    def test_only_the_right_apk_is_accepted(self):
        self.login()
        for content in (b"nao sou um zip", self.apk("lib/x86_64/")):
            self.upload(content, published="1")
            self.assertEqual(self.client.get("/api/app/version").json["build"], 0)
        self.assertEqual(list((TMP / "releases").glob("*")) if (TMP / "releases").exists() else [], [])


class AdImages(Base):
    def test_upload_image_and_explain_a_server_path(self):
        self.login()
        fields = {"title": "Coro", "placement": "home_banner", "active": "1"}
        res = self.post("/admin/ads/save", image_url="/mnt/home101/a.png", **fields)
        self.assertEqual(res.status_code, 400)
        self.assertIn("caminho de pastas", res.text)
        self.assertIn('value="Coro"', res.text)
        png = b"\x89PNG\r\n\x1a\n" + b"0" * 20
        self.post("/admin/ads/save", image_url="", image_file=(io.BytesIO(png), "a.png"), **fields)
        ad = self.db("SELECT image_url FROM ads", (), "one")
        self.assertRegex(ad["image_url"], r"^/site-media/[a-f0-9]{16}\.png$")
        res = self.client.get(ad["image_url"])
        self.assertEqual(res.data, png)
        res.close()
        (site.MEDIA_DIR / ad["image_url"].rsplit("/", 1)[1]).unlink()


class Operations(Base):
    def test_backup_can_be_restored(self):
        _, uid, _ = self.account()
        self.db("UPDATE users SET name = %s WHERE app_id = %s", ("O'Brien \\ \"x\"; -- ção\nfim", uid))
        self.login()
        self.post("/admin/backups/run")
        name = sorted((TMP / "backups").glob("flw-*.tar.gz"))[-1].name
        self.assertEqual(self.client.get(f"/admin/backups/{name}").status_code, 200)
        with tarfile.open(TMP / "backups" / name) as archive:
            sql = gzip.decompress(archive.extractfile("base.sql.gz").read()).decode()
        copy = "flw_restore_test"
        self.db(f"CREATE DATABASE `{copy}` CHARACTER SET utf8mb4")
        try:
            import pymysql
            from pymysql.constants import CLIENT
            conn = pymysql.connect(**{**api.DB_CONFIG, "database": copy}, client_flag=CLIENT.MULTI_STATEMENTS)
            with conn.cursor() as cur:
                cur.execute(sql)
                while cur.nextset():
                    pass
            conn.close()
            for table in ("users", "contact_messages", "app_api_keys"):
                self.assertEqual(self.db(f"SELECT COUNT(*) AS n FROM `{copy}`.{table}", (), "one"),
                                 self.db(f"SELECT COUNT(*) AS n FROM {table}", (), "one"), table)
            self.assertEqual(self.db(f"SELECT name FROM `{copy}`.users WHERE app_id = %s", (uid,), "one"),
                             self.db("SELECT name FROM users WHERE app_id = %s", (uid,), "one"))
        finally:
            self.db(f"DROP DATABASE `{copy}`")

    def test_backup_schedule(self):
        config = {"frequency": "daily", "hour": 3, "last_run": "2026-12-27"}
        at = store.datetime.fromisoformat
        self.assertTrue(scheduler.backup_due(config, at("2026-12-28T03:05")))
        self.assertFalse(scheduler.backup_due(config, at("2026-12-28T02:00")))
        self.assertFalse(scheduler.backup_due({**config, "frequency": "weekly"}, at("2026-12-28T04:00")))
        self.assertFalse(scheduler.backup_due({**config, "frequency": "off"}, at("2027-03-01T04:00")))

    def test_cookie_upload(self):
        good = b"# Netscape HTTP Cookie File\n.youtube.com\tTRUE\t/\tTRUE\t0\tSID\tnovo\n"
        send = lambda data, token="t" * 40: self.client.post(  # noqa: E731
            "/api/tools/cookies", data=data, headers={"Authorization": f"Bearer {token}"}).status_code
        self.assertEqual(send(good, "errada"), 401)
        self.assertEqual(send(b"<html>"), 400)
        self.assertEqual(send(good.replace(b".youtube.com", b".meubanco.test")), 400)
        self.assertEqual(send(good), 200)
        self.assertEqual((TMP / "cookies.txt").read_bytes(), good)


def tearDownModule():
    api._db_run(f"DROP DATABASE `{TEST_DB}`")
    shutil.rmtree(TMP, ignore_errors=True)


if __name__ == "__main__":
    unittest.main()
