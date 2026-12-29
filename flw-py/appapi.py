"""Rotas que a app e o site usam para aquilo que se configura na administração:
definições públicas, avisos, publicidade, perguntas de segurança, métricas e cookies.
"""
import hashlib
import hmac
import os
import re
import secrets
import unicodedata
from datetime import timedelta
from pathlib import Path
from urllib.parse import urlparse

from flask import g, jsonify, request, render_template

import billing
import email_templates
import store

QUESTIONS = {
    1: "Como se chamava a tua primeira escola?",
    2: "Em que cidade nasceu a tua mãe?",
    3: "Qual era o nome do teu primeiro animal de estimação?",
    4: "Qual é o nome do meio do teu irmão ou irmã mais velho?",
    5: "Em que rua moravas quando eras criança?",
    6: "Qual foi o teu primeiro trabalho?",
    7: "Como se chamava o teu professor preferido?",
    8: "Qual é o teu prato preferido da infância?",
}
PLACEMENTS = {
    "app_all": "App e site: carrossel",
    "home_banner": "App: só no início", "downloads_banner": "App: só nos downloads", "progress_banner": "App: só no progresso",
    "web_header": "Site: topo", "web_sidebar": "Site: barra lateral", "web_footer": "Site: rodapé",
}
# Formatos habituais do Google Ads (largura, altura). Vazio = o da posição.
FORMATS = {"billboard": (970, 250), "leaderboard": (728, 90), "mobile_large": (320, 100), "medium": (300, 250)}
FORMAT_LABELS = {"": "Automático (conforme a posição)", "billboard": "Billboard 970×250",
                 "leaderboard": "Leaderboard 728×90", "mobile_large": "Banner grande para telemóvel 320×100",
                 "medium": "Retângulo médio 300×250"}
PLACEMENT_FORMAT = {"web_sidebar": "medium", "web_footer": "leaderboard"}


def google_ads(db_run):
    """A configuração do Google, só com o que está ligado."""
    config = store.get(db_run, "google_ads")
    return config if config["enabled"] else {**config, "adsense_client": "", "admob_banner": ""}


# Só se contam estes acontecimentos, com valores curtos; nada de texto livre nem endereços.
EVENTS = {"screen", "theme", "locale", "audio_mode", "feature", "consent"}
PLATFORMS = ("android", "ios", "web")
# Os mesmos nomes da app, mais os que só o site tem.
SITE_SCREENS = ("home", "downloads", "settings", "api", "ferramentas", "precos", "contacto", "app")
COOKIE_DOMAINS = ("youtube.com", "google.com", "googlevideo.com")
MAX_COOKIES_BYTES = 512 * 1024


def platform():
    header = (request.headers.get("X-FLW-Platform") or "").lower()
    if header in PLATFORMS:
        return header
    agent = (request.headers.get("User-Agent") or "").lower()
    return "android" if "dart" in agent and "android" in agent else "web"


def count(db_run, event, value="", where=None):
    db_run("INSERT INTO usage_events (day, platform, event, value, total) VALUES (%s, %s, %s, %s, 1) "
           "ON DUPLICATE KEY UPDATE total = total + 1",
           (store.to_local(store.now()).date(), where or platform(), event, value[:40]))


def normalize_answer(text):
    """Maiúsculas, acentos e espaços a mais não contam."""
    text = unicodedata.normalize("NFKD", text or "")
    text = "".join(c for c in text if not unicodedata.combining(c))
    return " ".join(text.lower().split())


def answer_hash(answer, salt):
    return hashlib.scrypt(normalize_answer(answer).encode(), salt=salt.encode(), n=16384, r=8, p=1,
                          dklen=64).hex()


def answers_match(row, answers):
    """Compara as três, sempre todas, para não revelar qual falhou pelo tempo."""
    results = [hmac.compare_digest(answer_hash(a, row["salt"]), row[f"h{i}"]) for i, a in enumerate(answers, 1)]
    return len(results) == 3 and all(results)


def blocked_reason(db_run, url, title=""):
    """Regra de bloqueio que apanha este endereço ou título, ou `None`."""
    store.ensure(db_run)
    host = (urlparse(url).hostname or "").lower().rstrip(".")
    for rule in db_run("SELECT id, kind, value, reason FROM blocked_rules WHERE active = 1", (), "all"):
        value = rule["value"].lower()
        hit = (host == value or host.endswith("." + value) if rule["kind"] == "domain"
               else value in url.lower() if rule["kind"] == "url"
               else value in (title or "").lower() or value in url.lower())
        if hit:
            db_run("UPDATE blocked_rules SET hits = hits + 1 WHERE id = %s", (rule["id"],))
            return rule["reason"] or "Este conteúdo está bloqueado."
    return None


def live_ads(db_run, prefix, count_view=True, every=False):
    """Um anúncio ativo por posição (`prefix` é 'web_' ou '' para a app)."""
    if not store.get(db_run, "ads")["enabled"]:
        return {}
    today = store.to_local(store.now()).date()
    found, items = {}, []
    for ad in db_run("SELECT id, placement, title, image_url, link_url, format FROM ads WHERE active = 1 "
                     "AND (starts_on IS NULL OR starts_on <= %s) AND (ends_on IS NULL OR ends_on >= %s) "
                     "ORDER BY RAND()", (today, today), "all"):
        is_web = ad["placement"].startswith("web_")
        if is_web == (prefix == "web_"):
            ad["box"] = ad["format"] or PLACEMENT_FORMAT.get(ad["placement"], "billboard")
            found.setdefault(ad["placement"], ad)
            items.append(ad)
    shown = items if every else list(found.values())
    if count_view and shown:
        ids = [a["id"] for a in shown]
        db_run(f"UPDATE ads SET impressions = impressions + 1 WHERE id IN ({','.join(['%s'] * len(ids))})", ids)
    # `every` dá a lista completa (carrossel); sem ele, um anúncio por posição.
    return sorted(items, key=lambda a: a["id"]) if every else found


def valid_cookie_file(data):
    """Aceita só um cookies.txt (formato Netscape) com cookies do YouTube ou da Google."""
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        return "O ficheiro não é texto."
    rows = [line for line in text.splitlines()
            if line.strip() and (not line.startswith("#") or line.startswith("#HttpOnly_"))]
    if not rows:
        return "O ficheiro não tem cookies."
    for row in rows:
        fields = row.split("\t")
        if len(fields) != 7:
            return "O formato não é o de um cookies.txt."
        domain = fields[0].removeprefix("#HttpOnly_").lstrip(".").lower()
        if not any(domain == d or domain.endswith("." + d) for d in COOKIE_DOMAINS):
            return "O ficheiro tem cookies de outros sites. Exporta só os do YouTube e da Google."
    return None


def save_cookies(target: Path, data: bytes):
    target.parent.mkdir(parents=True, exist_ok=True)
    partial = target.with_name(target.name + ".tmp")
    partial.write_bytes(data)
    os.chmod(partial, 0o600)
    partial.replace(target)


def register(app, require_jwt, db_run, password_matches, cookie_target):
    @app.before_request
    def prepare():
        if not request.path.startswith(("/api/", "/p/", "/admin", "/versoes", "/download/")) and request.path != "/":
            return None
        try:
            store.ensure(db_run)
            billing.load(db_run)
            security = store.get(db_run, "security")
        except Exception:  # a base em baixo não impede a rota de dar o seu próprio erro
            app.logger.exception("Definições indisponíveis")
            return None
        path = request.path
        if security["maintenance"] and path.startswith("/api/") and path not in ("/api/health", "/api/app/config", "/api/app/version"):
            return jsonify({"error": "Estamos em manutenção. Volta daqui a pouco.", "code": "maintenance"}), 503
        if not security["allow_registrations"] and path == "/api/auth/register":
            return jsonify({"error": "De momento não estamos a aceitar contas novas."}), 403
        return None

    @app.route("/abrir", methods=["GET"])
    def open_app():
        """Destino do botão dos emails: os programas de email não abrem flwdownloader://."""
        return render_template("open.html")

    @app.route("/newsletter/cancelar/<token>", methods=["GET", "POST"])
    def unsubscribe(token):
        email = email_templates.email_from_token(token)
        if email and request.method == "POST":  # só o botão cancela; abrir o link não basta
            store.ensure(db_run)
            db_run("INSERT IGNORE INTO email_optout (email, at) VALUES (%s, %s)", (email, store.now()))
            try:  # a lista da versão web vive na mesma base, quando existe
                db_run("UPDATE newsletter_subscribers SET unsubscribed_at = %s WHERE email = %s", (store.now(), email))
            except Exception:
                app.logger.info("Sem lista de newsletter da versão web")
        state = "invalid" if not email else "done" if request.method == "POST" else "ask"
        return render_template("unsubscribe.html", state=state), 200 if email else 400

    seen = set()

    @app.after_request
    def track_active(response):
        user = g.get("current_user")
        if user and request.path.startswith("/api/") and response.status_code < 400:
            day = store.to_local(store.now()).date()
            digest = hmac.new(app.config["USAGE_SALT"], str(user["id"]).encode(), hashlib.sha256).hexdigest()[:32]
            key = (day, digest, platform())
            if key not in seen:
                if len(seen) > 20000:
                    seen.clear()
                try:
                    db_run("INSERT IGNORE INTO usage_days (day, user_hash, platform) VALUES (%s, %s, %s)", key)
                    seen.add(key)
                except Exception:
                    app.logger.exception("Não foi possível contar o utilizador ativo")
        return response

    @app.route("/api/app/config", methods=["GET"])
    def api_app_config():
        reward = store.get(db_run, "reward")
        security = store.get(db_run, "security")
        return jsonify({
            "reward": reward,
            "maintenance": security["maintenance"],
            "ask_security_questions": security["ask_security_questions"],
            "questions": [{"id": k, "text": v} for k, v in QUESTIONS.items()],
        })

    def web_id():
        return db_run("SELECT id FROM users WHERE app_id = %s", (g.current_user["id"],), "one")["id"]

    @app.route("/api/app/ads", methods=["GET"])
    @require_jwt
    def api_app_ads():
        config = store.get(db_run, "ads")
        if config["hide_for_paid"] and billing.plan_of(db_run, g.current_user["id"]) != "free":
            return jsonify({"ads": {}, "items": []})
        unit = google_ads(db_run)["admob_banner"]
        items = live_ads(db_run, "", every=True)
        # `ads` continua a servir a versão 1.1.0 da app, que só mostra um por posição.
        single = {a["placement"]: a for a in items}
        return jsonify({"ads": single, "items": items, "google": {"banner": unit}})

    @app.route("/api/ads/<int:ad_id>/click", methods=["POST"])
    def api_ad_click(ad_id):
        db_run("UPDATE ads SET clicks = clicks + 1 WHERE id = %s", (ad_id,))
        return jsonify({"message": "ok"})

    @app.route("/api/notifications", methods=["GET"])
    @require_jwt
    def api_notifications():
        uid = g.current_user["id"]
        plan = "free" if billing.plan_of(db_run, uid) == "free" else "paid"
        rows = db_run(
            "SELECT n.id, n.title, n.body, n.kind, n.send_at, r.user_id IS NOT NULL AS is_read "
            "FROM notifications n JOIN users u ON u.app_id = %s "
            "LEFT JOIN notification_reads r ON r.notification_id = n.id AND r.user_id = u.app_id "
            "WHERE n.cancelled = 0 AND n.send_at <= %s "
            "AND (n.user_id = u.app_id OR (n.audience IN ('all', %s) AND n.send_at >= u.created_at - INTERVAL 1 DAY)) "
            "ORDER BY n.send_at DESC, n.id DESC LIMIT 50", (uid, store.now(), plan), "all")
        items = [{"id": r["id"], "title": r["title"], "body": r["body"], "kind": r["kind"],
                  "date": store.to_local(r["send_at"]).strftime("%d/%m/%Y %H:%M"), "read": bool(r["is_read"])}
                 for r in rows]
        return jsonify({"items": items, "unread": sum(not i["read"] for i in items)})

    @app.route("/api/notifications/read", methods=["POST"])
    @require_jwt
    def api_notifications_read():
        ids = (request.get_json(silent=True) or {}).get("ids")
        if not isinstance(ids, list) or len(ids) > 100 or not all(isinstance(i, int) for i in ids):
            return jsonify({"error": "Indica os avisos a marcar."}), 400
        for notification_id in ids:
            db_run("INSERT IGNORE INTO notification_reads (notification_id, user_id) VALUES (%s, %s)",
                   (notification_id, g.current_user["id"]))
        return jsonify({"message": "ok"})

    @app.route("/api/account/questions", methods=["GET"])
    @require_jwt
    def api_get_questions():
        row = db_run("SELECT q1, q2, q3 FROM user_questions WHERE user_id = %s", (g.current_user["id"],), "one")
        return jsonify({"configured": bool(row), "selected": [row["q1"], row["q2"], row["q3"]] if row else []})

    @app.route("/api/account/questions", methods=["PUT"])
    @require_jwt
    def api_set_questions():
        data = request.get_json(silent=True) or {}
        items = data.get("items")
        if not password_matches(data.get("password") or ""):
            return jsonify({"error": "A palavra-passe está incorreta."}), 400
        valid = (isinstance(items, list) and len(items) == 3 and all(isinstance(i, dict) for i in items)
                 and len({i.get("question") for i in items if isinstance(i.get("question"), int)}) == 3
                 and all(i["question"] in QUESTIONS and isinstance(i.get("answer"), str)
                         and 2 <= len(normalize_answer(i["answer"])) <= 100 for i in items))
        if not valid:
            return jsonify({"error": "Escolhe três perguntas diferentes e responde a todas."}), 400
        salt = secrets.token_hex(16)
        values = [g.current_user["id"], *[i["question"] for i in items], salt,
                  *[answer_hash(i["answer"], salt) for i in items], store.now()]
        db_run("REPLACE INTO user_questions (user_id, q1, q2, q3, salt, h1, h2, h3, updated_at) "
               "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)", values)
        return jsonify({"message": "Perguntas de segurança guardadas."})

    @app.route("/api/app/events", methods=["POST"])
    @require_jwt
    def api_events():
        events = (request.get_json(silent=True) or {}).get("events")
        if not isinstance(events, list):
            return jsonify({"error": "Indica os acontecimentos."}), 400
        for event in events[:30]:
            if not isinstance(event, dict):
                continue
            name, value = event.get("event"), str(event.get("value") or "")
            if name in EVENTS and re.fullmatch(r"[\w\-]{0,40}", value):
                count(db_run, name, value)
        return jsonify({"message": "ok"})

    @app.route("/api/site/visit", methods=["POST"])
    def api_site_visit():
        """Visitas sem sessão, contadas só a quem aceitou o aviso de cookies. Sem identificar ninguém."""
        screen = (request.get_json(silent=True) or {}).get("screen")
        if screen not in SITE_SCREENS:
            return jsonify({"error": "Ecrã inválido."}), 400
        if request.cookies.get("flw_consent") in ("accept", "accept_ads"):
            count(db_run, "screen", screen, "web")
        return jsonify({"message": "ok"})

    @app.route("/api/site/consent", methods=["POST"])
    def api_site_consent():
        choice = (request.get_json(silent=True) or {}).get("choice")
        if choice not in ("accept", "refuse"):
            return jsonify({"error": "Escolha inválida."}), 400
        count(db_run, "consent", choice, "web")
        return jsonify({"message": "ok"})

    @app.route("/api/tools/cookies", methods=["POST"])
    def api_upload_cookies():
        """Recebe o cookies.txt do script tools/update_cookies.py (chave própria, sem sessão)."""
        token = os.getenv("COOKIES_UPLOAD_TOKEN", "")
        if len(token) < 32:
            return jsonify({"error": "Não encontrado."}), 404
        sent = request.headers.get("Authorization", "").removeprefix("Bearer ").strip()
        if not hmac.compare_digest(sent.encode(), token.encode()):
            return jsonify({"error": "Chave errada."}), 401
        data = request.get_data()
        if len(data) > MAX_COOKIES_BYTES:
            return jsonify({"error": "Ficheiro demasiado grande."}), 413
        if problem := valid_cookie_file(data):
            return jsonify({"error": problem}), 400
        save_cookies(cookie_target(), data)
        return jsonify({"message": "Cookies atualizados."})


def usage_summary(db_run, days=30):
    since = store.to_local(store.now()).date() - timedelta(days=days - 1)
    events = db_run("SELECT event, value, platform, SUM(total) AS n FROM usage_events WHERE day >= %s "
                    "GROUP BY event, value, platform", (since,), "all")
    platforms = db_run("SELECT platform, COUNT(DISTINCT user_hash) AS n FROM usage_days WHERE day >= %s "
                       "GROUP BY platform ORDER BY n DESC", (since,), "all")
    frequency = db_run("SELECT CASE WHEN c = 1 THEN '1 dia' WHEN c <= 3 THEN '2 a 3 dias' "
                       "WHEN c <= 10 THEN '4 a 10 dias' ELSE 'mais de 10 dias' END AS label, COUNT(*) AS n "
                       "FROM (SELECT user_hash, COUNT(DISTINCT day) AS c FROM usage_days WHERE day >= %s "
                       "GROUP BY user_hash) x GROUP BY label ORDER BY MIN(c)", (since,), "all")
    groups = {}
    for row in events:
        bucket = groups.setdefault(row["event"], {})
        bucket[row["value"] or "—"] = bucket.get(row["value"] or "—", 0) + int(row["n"])
    return {
        "platforms": [(r["platform"], int(r["n"])) for r in platforms],
        "frequency": [(r["label"], int(r["n"])) for r in frequency],
        "groups": {k: sorted(v.items(), key=lambda x: -x[1])[:10] for k, v in groups.items()},
    }
