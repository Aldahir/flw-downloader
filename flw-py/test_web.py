"""A app web: os ficheiros que a página pede existem e as rotas que ela chama existem na API.

    python test_web.py
"""
import os
import re
import tempfile
import unittest
from pathlib import Path

os.environ.update(DB_NAME="flw_web_test", SMTP_URL="", FLW_MULTIPROCESS="0",
                  DOWNLOAD_DIR=tempfile.mkdtemp(prefix="flw-test-"))

import app as server  # noqa: E402

WEB = Path(__file__).parent / "static" / "web"


class Web(unittest.TestCase):
    def setUp(self):
        self.client = server.app.test_client()

    def test_pages(self):
        home = self.client.get("/")
        self.assertEqual(home.status_code, 200)
        self.assertIn('id="boot"', home.text)
        self.assertEqual(self.client.get("/docs").status_code, 200)
        shared = self.client.get("/app").text
        self.assertIn('property="og:url" content="https://twoceansmining.ao/app"', shared)
        self.assertIn("Descarrega a app", shared)
        for page in ("/", "/app", "/docs", "/versoes", "/p/termos"):
            with self.subTest(page=page):
                text = self.client.get(page).text
                for tag in ('name="description"', 'property="og:title"', 'property="og:image"', 'rel="apple-touch-icon"'):
                    self.assertEqual(text.count(tag), 1, tag)
        for path in ("/favicon.ico", "/apple-touch-icon.png", "/site.webmanifest", "/robots.txt", "/sitemap.xml",
                     "/static/web/assets/share/partilha.jpg", "/static/web/assets/share/icone-512.png"):
            with self.subTest(path=path):
                response = self.client.get(path)
                self.assertEqual(response.status_code, 200)
                response.close()
        for url in re.findall(r'(?:src|href)="(/static/[^"]+)"', home.text):
            with self.subTest(url=url):
                response = self.client.get(url)
                self.assertEqual(response.status_code, 200)
                response.close()

    def test_imports_and_files(self):
        for script in WEB.rglob("*.js"):
            if "vendor" in script.parts:
                continue
            text = script.read_text()
            for target in re.findall(r"""(?:from\s+|import\(\s*)['"](\.[^'"]+)['"]""", text):
                with self.subTest(script=script.name, target=target):
                    self.assertTrue((script.parent / target).resolve().is_file())
            for target in re.findall(r"""['"`](/static/[\w./\-]+\.\w+)""", text):
                with self.subTest(script=script.name, target=target):
                    self.assertTrue((Path(__file__).parent / target.lstrip("/")).is_file())

    def test_icons(self):
        for script in WEB.rglob("*.js"):
            if "vendor" in script.parts:
                continue
            for name in re.findall(r"""icon\(['"]([\w\-]+)['"]""", script.read_text()):
                with self.subTest(script=script.name, icon=name):
                    self.assertTrue((WEB / "assets" / "icons" / f"ui-{name}.svg").is_file())

    def test_api_routes_exist(self):
        rules = [re.sub(r"<[^>]+>", "X", r.rule) for r in server.app.url_map.iter_rules()]
        for script in WEB.rglob("*.js"):
            if "vendor" in script.parts:
                continue
            for path in re.findall(r"""['"`](/api/[^'"`?\s]*)""", script.read_text()):
                wanted = re.sub(r"\$\{[^}]+\}|\{id\}", "X", path).rstrip("…")
                with self.subTest(script=script.name, path=path):
                    self.assertIn(wanted, rules)


if __name__ == "__main__":
    unittest.main()
