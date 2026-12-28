"""Testa o painel de administração numa base MySQL própria, apagada no fim.

    python test_admin.py
"""
import os
import re
import shutil
import tempfile
import unittest

TEST_DB = "flw_admin_test"
PASSWORD = "so-para-o-teste-1234"
os.environ.update(DB_NAME=TEST_DB, SMTP_URL="", FLW_MULTIPROCESS="0", ADMIN_PASSWORD=PASSWORD,
                  DOWNLOAD_DIR=tempfile.mkdtemp(prefix="flw-test-"))

import app as api  # noqa: E402
import billing  # noqa: E402


class Admin(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        assert api.DB_CONFIG["database"] == TEST_DB

    @classmethod
    def tearDownClass(cls):
        api._db_run(f"DROP DATABASE `{TEST_DB}`")
        shutil.rmtree(api.DOWNLOAD_DIR, ignore_errors=True)

    def setUp(self):
        self.client = api.app.test_client()
        api._db_run("CREATE TABLE IF NOT EXISTS admin_failures (ip CHAR(64) NOT NULL, at DATETIME NOT NULL)")
        api._db_run("DELETE FROM admin_failures")

    def login(self):
        self.assertEqual(self.client.post("/admin/login", data={"password": PASSWORD}).status_code, 302)
        return re.search(r'name="csrf" value="(\w+)"', self.client.get("/admin/").text).group(1)

    def test_locked_without_login(self):
        for path in ("/admin/", "/admin/users", "/admin/payments", "/admin/messages", "/admin/errors"):
            self.assertEqual(self.client.get(path).status_code, 401, path)

    def test_disabled_without_password(self):
        os.environ["ADMIN_PASSWORD"] = "curta"
        try:
            self.assertEqual(self.client.get("/admin/").status_code, 404)
        finally:
            os.environ["ADMIN_PASSWORD"] = PASSWORD

    def test_too_many_attempts(self):
        for _ in range(5):
            self.assertEqual(self.client.post("/admin/login", data={"password": "x"}).status_code, 401)
        self.assertEqual(self.client.post("/admin/login", data={"password": PASSWORD}).status_code, 429)

    def test_pages_payment_and_block(self):
        res = self.client.post("/api/auth/register", json={
            "name": "<b>ana</b>", "email": "ana@exemplo.test", "password": "teste-1234"})
        auth = {"Authorization": f"Bearer {res.json['access_token']}"}
        app_id = res.json["user"]["id"]
        reference = self.client.post("/api/billing/payments", headers=auth,
                                     json={"plan": "pro_base"}).json["reference"]
        csrf = self.login()
        for path in ("/admin/", "/admin/users", "/admin/payments", "/admin/messages", "/admin/errors"):
            self.assertEqual(self.client.get(path).status_code, 200, path)
        self.assertNotIn("<b>ana</b>", self.client.get("/admin/users").text)

        form = {"reference": reference, "action": "approve"}
        self.assertEqual(self.client.post("/admin/review", data=form).status_code, 400)  # sem csrf
        self.assertEqual(billing.plan_of(api._db_run, app_id), "free")
        for _ in range(2):
            self.client.post("/admin/review", data={**form, "csrf": csrf})
        self.assertEqual(billing.plan_of(api._db_run, app_id), "pro_base")
        self.assertEqual(api._db_run("SELECT COUNT(*) AS n FROM subscriptions", (), "one")["n"], 1)

        self.client.post("/admin/users/action", data={"csrf": csrf, "uid": app_id, "action": "block"})
        self.assertEqual(self.client.get("/api/auth/me", headers=auth).status_code, 401)


if __name__ == "__main__":
    unittest.main()
