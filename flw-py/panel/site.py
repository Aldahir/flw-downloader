"""Gestão do site: textos da página inicial, páginas, menus, imagens e ficheiros externos."""
import re
import secrets
from pathlib import Path
from urllib.parse import urlparse

from flask import abort, g, render_template, request, send_from_directory
from markupsafe import Markup, escape

import appapi
import store

MEDIA_DIR = Path(__file__).resolve().parent.parent / "uploads" / "site"
IMAGE_TYPES = {b"\x89PNG": "png", b"\xff\xd8\xff": "jpg", b"GIF8": "gif", b"RIFF": "webp"}
MAX_IMAGE = 2 * 1024 * 1024
TEXT_KEYS = ("brand", "title", "heading", "footer", "announcement")
LOCATIONS = {"sidebar": "Barra lateral", "footer": "Rodapé"}

# Páginas criadas na primeira utilização; o texto pode depois ser mudado na administração.
DEFAULT_PAGES = {
    "termos": ("Termos de Utilização", "## O serviço\nO FLW Downloader permite transferir conteúdos a partir de "
               "ligações e gerar códigos QR.\n\n## A tua responsabilidade\nDescarrega apenas conteúdos teus ou "
               "para os quais tenhas autorização."),
    "privacidade": ("Política de Privacidade", "## O que recolhemos\nOs dados da tua conta, o histórico dos teus "
                    "downloads e as mensagens que envias.\n\n## Utilização da aplicação\nContamos, de forma "
                    "agregada, que ecrãs e definições são usados e em que plataforma, para melhorar a aplicação. "
                    "Não guardamos o que descarregas nessas contagens.\n\n## Os teus direitos\nPodes pedir uma cópia "
                    "dos teus dados ou apagar a conta em qualquer momento."),
}


def save_image(upload):
    """Guarda uma imagem enviada e devolve o nome; `None` se não for PNG, JPG, GIF ou WebP até 2 MB."""
    data = upload.read(MAX_IMAGE + 1) if upload else b""
    ext = next((e for magic, e in IMAGE_TYPES.items() if data.startswith(magic)), None)
    if not ext or len(data) > MAX_IMAGE:
        return None
    MEDIA_DIR.mkdir(parents=True, exist_ok=True)
    name = f"{secrets.token_hex(8)}.{ext}"
    (MEDIA_DIR / name).write_bytes(data)
    return name


def markdown(text):
    """Um subconjunto seguro: títulos, listas, negrito, ligações https e imagens do site."""
    def inline(value):
        value = str(escape(value))
        value = re.sub(r"!\[([^\]]*)\]\((/site-media/[\w.\-]+|https://[^\s)\"]+)\)",
                       r'<img src="\2" alt="\1" style="max-width:100%">', value)
        value = re.sub(r"\[([^\]]+)\]\((https://[^\s)\"]+|/[\w/\-.#]*|mailto:[^\s)\"]+)\)",
                       r'<a href="\2" rel="noopener">\1</a>', value)
        return re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", value)

    out, items = [], []

    def close_list():
        if items:
            out.append("<ul>" + "".join(f"<li>{i}</li>" for i in items) + "</ul>")
            items.clear()

    for block in (text or "").replace("\r", "").split("\n"):
        line = block.strip()
        if line.startswith(("- ", "* ")):
            items.append(inline(line[2:]))
            continue
        close_list()
        if not line:
            continue
        level = len(line) - len(line.lstrip("#"))
        if 1 <= level <= 3 and line[level:].startswith(" "):
            out.append(f"<h{level + 1}>{inline(line[level + 1:])}</h{level + 1}>")
        else:
            out.append(f"<p>{inline(line)}</p>")
    close_list()
    return Markup("\n".join(out))


def _valid_url(value):
    if value.startswith(("/", "#")) and not value.startswith("//"):
        return True
    return urlparse(value).scheme in ("https", "mailto")


def _dependencies(value):
    """Uma ligação https por linha."""
    links = [v.strip() for v in value.splitlines() if v.strip()]
    ok = all(urlparse(v).scheme == "https" and urlparse(v).netloc and '"' not in v for v in links)
    return links if ok else None


def seed(db):
    store.ensure(db)
    for slug, (title, body) in DEFAULT_PAGES.items():
        db("INSERT IGNORE INTO site_pages (slug, title, body, updated_at) VALUES (%s, %s, %s, %s)",
           (slug, title, body, store.now()))


def context(db):
    """O que as páginas públicas precisam de saber."""
    seed(db)
    config = store.get(db, "site")
    menu = db("SELECT location, label, url FROM site_menu ORDER BY position, id", (), "all")
    pages = db("SELECT slug, title FROM site_pages WHERE published = 1 ORDER BY title", (), "all")
    return {
        "site": config, "pages": pages,
        "styles": config["styles"].split(), "scripts": config["scripts"].split(),
        "sidebar_links": [m for m in menu if m["location"] == "sidebar"],
        "footer_links": [m for m in menu if m["location"] == "footer"],
        "ads": appapi.live_ads(db, "web_"),
    }


def public_routes(app, db):
    @app.route("/p/<slug>", methods=["GET"])
    def site_page(slug):
        data = context(db)
        page = db("SELECT title, body, updated_at FROM site_pages WHERE slug = %s AND published = 1", (slug,), "one")
        if not page:
            abort(404)
        return render_template("page.html", page=page, content=markdown(page["body"]), **data)

    @app.route("/site-media/<name>", methods=["GET"])
    def site_media(name):
        if not re.fullmatch(r"[a-f0-9]{16}\.(png|jpg|gif|webp)", name):
            abort(404)
        response = send_from_directory(MEDIA_DIR, name, max_age=86400)
        response.headers["X-Content-Type-Options"] = "nosniff"
        return response


def routes(panel):
    db = panel.db

    @panel.route("/site", "site")
    def site():
        seed(db)
        edit = request.args.get("page", "")
        page = db("SELECT * FROM site_pages WHERE slug = %s", (edit,), "one") if edit else None
        media = sorted(MEDIA_DIR.glob("*.*"), key=lambda f: f.stat().st_mtime, reverse=True) \
            if MEDIA_DIR.is_dir() else []
        return panel.page(
            "site", "site", config=store.get(db, "site"), editing=page, locations=LOCATIONS,
            pages=db("SELECT slug, title, published, updated_at FROM site_pages ORDER BY title", (), "all"),
            links=db("SELECT * FROM site_menu ORDER BY location, position, id", (), "all"),
            media=[f.name for f in media[:60]])

    @panel.route("/site/texts", "site", methods=("POST",))
    def site_texts():
        config = store.get(db, "site")
        for key in TEXT_KEYS:
            config[key] = request.form.get(key, "").strip()[:500]
        logo = request.form.get("logo", "").strip()
        if logo and not re.fullmatch(r"/site-media/[\w.]+", logo):
            return panel.done("site", "Escolhe o logótipo entre as imagens carregadas.", "error")
        config["logo"] = logo
        config["hidden_sections"] = [s.strip() for s in request.form.get("hidden_sections", "").split(",")
                                     if re.fullmatch(r"[\w\-]+", s.strip())]
        store.put(db, "site", config)
        panel.audit("textos do site alterados")
        return panel.done("site", "Textos guardados.")

    # Ficheiros externos executam código no site: só o proprietário.
    @panel.route("/site/dependencies", "owner", methods=("POST",))
    def site_dependencies():
        styles = _dependencies(request.form.get("styles", ""))
        scripts = _dependencies(request.form.get("scripts", ""))
        if styles is None or scripts is None:
            return panel.done("site", "Usa um endereço https por linha.", "error")
        store.put(db, "site", {**store.get(db, "site"), "styles": "\n".join(styles), "scripts": "\n".join(scripts)})
        panel.audit("dependências do site alteradas", " ".join(styles + scripts))
        return panel.done("site", "Dependências guardadas.")

    @panel.route("/site/page", "site", methods=("POST",))
    def page_save():
        slug = request.form.get("slug", "").strip().lower()
        if not re.fullmatch(r"[a-z0-9][a-z0-9\-]{1,58}", slug):
            return panel.done("site", "O endereço da página só leva letras, números e hífen.", "error")
        if request.form.get("action") == "delete":
            if slug in DEFAULT_PAGES:
                return panel.done("site", "Os termos e a privacidade não podem ser apagados.", "warning")
            db("DELETE FROM site_pages WHERE slug = %s", (slug,))
            panel.audit("página apagada", slug)
            return panel.done("site", "Página apagada.")
        title, body = request.form.get("title", "").strip(), request.form.get("body", "")
        if not title:
            return panel.done("site", "A página precisa de um título.", "error")
        published = 1 if slug in DEFAULT_PAGES else int(request.form.get("published") == "1")
        db("INSERT INTO site_pages (slug, title, body, published, updated_at) VALUES (%s, %s, %s, %s, %s) "
           "ON DUPLICATE KEY UPDATE title = VALUES(title), body = VALUES(body), published = VALUES(published), "
           "updated_at = VALUES(updated_at)", (slug, title[:160], body[:100_000], published, store.now()))
        panel.audit("página guardada", slug)
        return panel.done("site", "Página guardada.", page=slug)

    @panel.route("/site/menu", "site", methods=("POST",))
    def menu_save():
        if request.form.get("action") == "delete":
            db("DELETE FROM site_menu WHERE id = %s", (request.form.get("id", type=int),))
            return panel.done("site", "Ligação removida.")
        location, label = request.form.get("location"), request.form.get("label", "").strip()
        url = request.form.get("url", "").strip()
        if location not in LOCATIONS or not label or not _valid_url(url):
            return panel.done("site", "Indica o texto e um endereço (/p/…, https:// ou mailto:).", "error")
        db("INSERT INTO site_menu (location, label, url, position) VALUES (%s, %s, %s, %s)",
           (location, label[:80], url[:500], request.form.get("position", 0, type=int)))
        panel.audit("ligação criada", f"{label} {url}")
        return panel.done("site", "Ligação adicionada.")

    @panel.route("/site/media", "site", methods=("POST",))
    def media_upload():
        if request.form.get("action") == "delete":
            name = Path(request.form.get("name", "")).name
            if re.fullmatch(r"[a-f0-9]{16}\.(png|jpg|gif|webp)", name):
                (MEDIA_DIR / name).unlink(missing_ok=True)
                panel.audit("imagem apagada", name)
            return panel.done("site", "Imagem apagada.")
        name = save_image(request.files.get("file"))
        if not name:
            return panel.done("site", "Escolhe uma imagem PNG, JPG, GIF ou WebP até 2 MB.", "error")
        panel.audit("imagem carregada", name)
        return panel.done("site", f"Imagem carregada: /site-media/{name}")
