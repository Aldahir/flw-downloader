"""Publicidade, conteúdo bloqueado e utilização agregada da app e do site."""
from urllib.parse import urlparse

from flask import abort, request

import re

import appapi
import store

from .site import save_image


def _https(value):
    """Endereço https, caminho do próprio site, ou vazio."""
    value = value.strip()[:500]
    if not value or value.startswith("/site-media/"):
        return value
    return value if urlparse(value).scheme == "https" and urlparse(value).netloc else None


def routes(panel):
    db = panel.db

    def show(**extra):
        rows = db("SELECT * FROM ads ORDER BY placement, id DESC", (), "all")
        today = store.to_local(store.now()).date()
        for ad in rows:
            ad["status"] = (("Inativo", "warning") if not ad["active"]
                            else ("Agendado", "info") if ad["starts_on"] and ad["starts_on"] > today
                            else ("Terminado", "error") if ad["ends_on"] and ad["ends_on"] < today
                            else ("No ar", "success"))
        draft = extra.get("draft")
        chosen = str(draft.get("id") if draft else request.args.get("id", ""))
        current = draft or next((ad for ad in rows if str(ad["id"]) == chosen), None)
        saved = next((ad for ad in rows if str(ad["id"]) == chosen), None)
        return panel.page("ads", "ads", rows=rows, current=current, saved=saved,
                          editing=bool(current) or chosen == "new",
                          placements=appapi.PLACEMENTS, formats=appapi.FORMAT_LABELS, config=store.get(db, "ads"),
                          google=store.get(db, "google_ads"), **extra)

    @panel.route("/ads", "ads")
    def ads():
        return show()

    @panel.route("/ads/save", "ads", methods=("POST",))
    def ad_save():
        form = request.form
        title, placement = form.get("title", "").strip(), form.get("placement")
        image, link = _https(form.get("image_url", "")), _https(form.get("link_url", ""))
        upload = request.files.get("image_file")
        problem = None
        if not title:
            problem = "Falta o título."
        elif placement not in appapi.PLACEMENTS:
            problem = "Escolhe a posição."
        elif link is None:
            problem = "A ligação tem de começar por https://."
        elif upload and upload.filename:
            name = save_image(upload)
            image = f"/site-media/{name}" if name else None
            problem = None if name else "A imagem tem de ser PNG, JPG, GIF ou WebP até 2 MB."
        elif image is None:
            problem = ("Na imagem, um caminho de pastas do servidor não serve. Carrega o ficheiro em "
                       "«Carregar imagem» ou cola um endereço que comece por https://.")
        if problem:
            # Devolve o que foi escrito, para não ser preciso repetir tudo.
            fields = ("id", "title", "placement", "image_url", "link_url", "starts_on", "ends_on", "format")
            draft = {k: form.get(k, "") for k in fields}
            draft["active"] = form.get("active") == "1"
            return show(notice=("error", problem), draft=draft, code=400)
        dates = [form.get(k) or None for k in ("starts_on", "ends_on")]
        shape = form.get("format", "") if form.get("format", "") in appapi.FORMATS else ""
        values = [title[:120], placement, image, link, int(form.get("active") == "1"), *dates, shape]
        ad_id = form.get("id", type=int)
        if ad_id:
            db("UPDATE ads SET title=%s, placement=%s, image_url=%s, link_url=%s, active=%s, starts_on=%s, "
               "ends_on=%s, format=%s WHERE id=%s", [*values, ad_id])
        else:
            db("INSERT INTO ads (title, placement, image_url, link_url, active, starts_on, ends_on, format, created_at) "
               "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)", [*values, store.now()])
        panel.audit("anúncio guardado", title)
        return panel.done("ads", "Anúncio guardado.")

    @panel.route("/ads/delete", "ads", methods=("POST",))
    def ad_delete():
        db("DELETE FROM ads WHERE id = %s", (request.form.get("id", type=int),))
        panel.audit("anúncio apagado", request.form.get("id"))
        return panel.done("ads", "Anúncio apagado.")

    @panel.route("/ads/config", "ads", methods=("POST",))
    def ad_config():
        store.put(db, "ads", {k: request.form.get(k) == "1" for k in ("enabled", "hide_for_paid")})
        panel.audit("publicidade configurada")
        return panel.done("ads", "Definições de publicidade guardadas.")

    @panel.route("/ads/google", "ads", methods=("POST",))
    def ad_google():
        rules = {"adsense_client": r"ca-pub-\d{16}", "slot_top": r"\d{6,20}", "slot_footer": r"\d{6,20}",
                 "admob_banner": r"ca-app-pub-\d{16}/\d{6,20}"}
        config = {key: request.form.get(key, "").strip() for key in rules}
        wrong = [key for key, rule in rules.items() if config[key] and not re.fullmatch(rule, config[key])]
        if wrong:
            return panel.done("ads", "Identificador do Google mal escrito: " + ", ".join(wrong) + ".", "error")
        store.put(db, "google_ads", {**config, "enabled": request.form.get("enabled") == "1"})
        panel.audit("Google Ads configurado")
        return panel.done("ads", "Definições do Google Ads guardadas.")

    @panel.route("/blocking", "blocking")
    def blocking():
        return panel.page("blocking", "blocking", rows=db("SELECT * FROM blocked_rules ORDER BY id DESC", (), "all"))

    @panel.route("/blocking/save", "blocking", methods=("POST",))
    def block_save():
        kind, value = request.form.get("kind"), request.form.get("value", "").strip().lower()
        if kind == "domain":
            value = (urlparse(value if "//" in value else "//" + value).hostname or "").removeprefix("www.")
        if kind not in ("domain", "url", "keyword") or len(value) < 3 or (kind == "domain" and "." not in value):
            return panel.done("blocking", "Indica um domínio, endereço ou palavra com 3 ou mais letras.", "error")
        db("INSERT INTO blocked_rules (kind, value, reason, created_at) VALUES (%s, %s, %s, %s)",
           (kind, value[:300], request.form.get("reason", "").strip()[:200], store.now()))
        panel.audit("bloqueio criado", f"{kind} {value}")
        return panel.done("blocking", "Regra criada.")

    @panel.route("/blocking/toggle", "blocking", methods=("POST",))
    def block_toggle():
        rule = db("SELECT id, active FROM blocked_rules WHERE id = %s", (request.form.get("id", type=int),), "one")
        if not rule:
            abort(404)
        if request.form.get("action") == "delete":
            db("DELETE FROM blocked_rules WHERE id = %s", (rule["id"],))
        else:
            db("UPDATE blocked_rules SET active = %s WHERE id = %s", (int(not rule["active"]), rule["id"]))
        panel.audit("bloqueio alterado", rule["id"])
        return panel.done("blocking", "Regra atualizada.")

    @panel.route("/insights", "insights")
    def insights():
        days = request.args.get("days", 30, type=int)
        days = days if days in (7, 30, 90) else 30
        return panel.page("insights", "insights", data=appapi.usage_summary(db, days), days=days)
