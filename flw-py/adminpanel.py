"""Administração em /admin: pagamentos, utilizadores, mensagens e estado do servidor.

Só existe se o .env tiver ADMIN_PASSWORD com pelo menos 12 caracteres; sem isso /admin responde 404.
Não usa as contas da app: o registo não confirma o email, por isso um email de administrador
não serviria de prova de identidade.
"""
import hashlib
import hmac
import os
import secrets
from datetime import datetime, timedelta, timezone

import jwt
from flask import Blueprint, abort, redirect, render_template_string, request, send_file

import billing

COOKIE = "flw_admin"
SESSION_HOURS = 2
WINDOW_MINUTES = 15
MAX_FAILURES_IP = 5
MAX_FAILURES_ALL = 30

PAGE = """<!doctype html>
<html lang="pt"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex"><title>FLW · Administração</title>
<style>
:root{color-scheme:light dark;--line:#8884;--accent:#6d4aff}
body{font:15px/1.45 system-ui,sans-serif;margin:0 auto;max-width:1000px;padding:16px}
header{display:flex;flex-wrap:wrap;gap:14px;align-items:center;border-bottom:1px solid var(--line);padding-bottom:10px}
header b{margin-right:auto}a{color:var(--accent)}a.on{font-weight:700}
.cards{display:flex;flex-wrap:wrap;gap:10px}.card{border:1px solid var(--line);border-radius:12px;padding:12px 16px;min-width:140px}
.card strong{display:block;font-size:24px}
.scroll{overflow-x:auto}table{border-collapse:collapse;width:100%;margin-top:12px}
td,th{border-bottom:1px solid var(--line);padding:8px;text-align:left;vertical-align:top}
form{display:inline}button,input,select{font:inherit;padding:6px 10px;border-radius:8px;border:1px solid var(--line)}
button{cursor:pointer;background:var(--accent);color:#fff;border:0}button.no{background:#c0392b}
.msg{background:#6d4aff22;border-radius:8px;padding:10px 12px}pre{white-space:pre-wrap;margin:0;font:inherit}
</style></head><body>
{% if not logged %}
<h1>Administração FLW</h1>
{% if message %}<p class="msg">{{ message }}</p>{% endif %}
<form method="post" action="{{ url_for('admin.login') }}">
<input type="password" name="password" placeholder="Palavra-passe de administração" autocomplete="current-password" required autofocus>
<button>Entrar</button></form>
{% else %}
<header><b>FLW · Administração</b>
{% for key, label in [('home','Resumo'),('payments','Pagamentos'),('users','Utilizadores'),('messages','Mensagens'),('errors','Falhas')] %}
<a href="{{ url_for('admin.' + key) }}" class="{{ 'on' if tab == key }}">{{ label }}</a>{% endfor %}
<form method="post" action="{{ url_for('admin.logout') }}"><input type="hidden" name="csrf" value="{{ csrf }}"><button>Sair</button></form>
</header>
{% if message %}<p class="msg">{{ message }}</p>{% endif %}

{% if tab == 'home' %}
<h2>Resumo</h2><div class="cards">{% for label, value in cards %}<div class="card">{{ label }}<strong>{{ value }}</strong></div>{% endfor %}</div>

{% elif tab == 'payments' %}
<h2>Pagamentos</h2><div class="scroll"><table><tr><th>Referência</th><th>Conta</th><th>Plano</th><th>Valor</th><th>Comprovativo</th><th>Estado</th></tr>
{% for p in rows %}<tr><td>{{ p.reference }}<br><small>{{ p.created_at.strftime('%d/%m/%Y %H:%M') }}</small></td><td>{{ p.name }}<br><small>{{ p.email }}</small></td>
<td>{{ p.label }}</td><td>{{ p.amount_kz }} Kz</td>
<td>{% if p.proof_url %}<a href="{{ url_for('admin.proof', pid=p.id) }}" target="_blank">Abrir</a>{% else %}—{% endif %}</td>
<td>{% if p.status == 'pending' %}
<form method="post" action="{{ url_for('admin.review') }}" onsubmit="return confirm('Confirmas que o pagamento entrou e queres ativar o plano?')">
<input type="hidden" name="csrf" value="{{ csrf }}"><input type="hidden" name="reference" value="{{ p.reference }}">
<button name="action" value="approve">Aprovar</button></form>
<form method="post" action="{{ url_for('admin.review') }}">
<input type="hidden" name="csrf" value="{{ csrf }}"><input type="hidden" name="reference" value="{{ p.reference }}">
<input name="note" placeholder="Motivo" maxlength="200"><button class="no" name="action" value="reject">Recusar</button></form>
{% else %}{{ 'Aprovado' if p.status == 'approved' else 'Recusado' }}{% if p.note %}<br><small>{{ p.note }}</small>{% endif %}{% endif %}</td></tr>
{% else %}<tr><td colspan="6">Não há pedidos.</td></tr>{% endfor %}</table></div>

{% elif tab == 'users' %}
<h2>Utilizadores</h2>
<form method="get"><input name="q" value="{{ q }}" placeholder="Nome ou email"> <button>Procurar</button></form>
<div class="scroll"><table><tr><th>Conta</th><th>Plano</th><th>Hoje</th><th>Criada</th><th>Ações</th></tr>
{% for u in rows %}<tr><td>{{ u.name }}<br><small>{{ u.email }}</small>{% if u.status != 'active' %}<br><b>{{ 'Por ativar' if u.status == 'pending' else 'Bloqueada' }}</b>{% endif %}</td>
<td>{{ u.plan_label }}</td><td>{{ u.today }}</td><td>{{ u.created_at.strftime('%d/%m/%Y') }}</td>
<td>
<form method="post" action="{{ url_for('admin.user_action') }}">
<input type="hidden" name="csrf" value="{{ csrf }}"><input type="hidden" name="uid" value="{{ u.app_id }}">
<button name="action" value="reset">Repor limite de hoje</button></form>
<form method="post" action="{{ url_for('admin.user_action') }}" onsubmit="return confirm('Ativar o plano escolhido por 30 dias?')">
<input type="hidden" name="csrf" value="{{ csrf }}"><input type="hidden" name="uid" value="{{ u.app_id }}">
<select name="plan">{% for p in plans %}{% if p.price %}<option value="{{ p.id }}">{{ p.label }}</option>{% endif %}{% endfor %}</select>
<button name="action" value="grant">Dar 30 dias</button></form>
<form method="post" action="{{ url_for('admin.user_action') }}" onsubmit="return confirm('Confirmas?')">
<input type="hidden" name="csrf" value="{{ csrf }}"><input type="hidden" name="uid" value="{{ u.app_id }}">
{% if u.status == 'active' %}<button class="no" name="action" value="block">Bloquear</button>
{% elif u.status == 'deactivated' %}<button name="action" value="unblock">Desbloquear</button>{% endif %}</form>
</td></tr>{% else %}<tr><td colspan="5">Nenhum utilizador.</td></tr>{% endfor %}</table></div>

{% elif tab == 'messages' %}
<h2>Mensagens</h2><div class="scroll"><table><tr><th>Protocolo</th><th>De</th><th>Mensagem</th></tr>
{% for m in rows %}<tr><td>FLW-{{ '%05d' % m.id }}<br><small>{{ m.kind }}<br>{{ m.created_at.strftime('%d/%m/%Y %H:%M') }}</small></td>
<td>{{ m.name }}<br><a href="mailto:{{ m.email }}">{{ m.email }}</a></td><td><b>{{ m.subject }}</b><pre>{{ m.message }}</pre></td></tr>
{% else %}<tr><td colspan="3">Sem mensagens.</td></tr>{% endfor %}</table></div>

{% elif tab == 'errors' %}
<h2>Downloads falhados</h2><div class="scroll"><table><tr><th>Quando</th><th>Endereço</th><th>Erro</th></tr>
{% for j in rows %}<tr><td>{{ j.updated_at.strftime('%d/%m %H:%M') }}</td><td style="word-break:break-all">{{ j.url }}</td><td>{{ j.error }}</td></tr>
{% else %}<tr><td colspan="3">Sem falhas.</td></tr>{% endfor %}</table></div>
{% endif %}
{% endif %}
</body></html>"""


def register(app, db_run, secret, health):
    """`secret` assina o cookie; `health` devolve pares (nome, valor) sobre o servidor."""
    bp = Blueprint("admin", __name__, url_prefix="/admin")
    ready = {"done": False}

    def password():
        value = os.getenv("ADMIN_PASSWORD", "")
        return value if len(value) >= 12 else None

    def signing_key():
        # Mudar a palavra-passe de administração termina as sessões abertas.
        return hmac.new(secret.encode(), f"admin:{password()}".encode(), hashlib.sha256).hexdigest()

    def session():
        try:
            return jwt.decode(request.cookies.get(COOKIE, ""), signing_key(), algorithms=["HS256"])
        except jwt.InvalidTokenError:
            return None

    def page(tab="", message="", logged=True, status=200, **context):
        data = session() if logged else None
        return render_template_string(PAGE, tab=tab, logged=logged, csrf=(data or {}).get("csrf", ""),
                                      message=message or request.args.get("m", ""), **context), status

    @bp.before_request
    def guard():
        if not password():
            abort(404)
        if not ready["done"]:
            db_run("CREATE TABLE IF NOT EXISTS admin_failures ("
                   "ip CHAR(64) NOT NULL, at DATETIME NOT NULL, INDEX (at))")
            ready["done"] = True
        if request.endpoint == "admin.login":
            return None
        data = session()
        if not data:
            return page(logged=False, status=401)
        if request.method == "POST" and not hmac.compare_digest(request.form.get("csrf", ""), data["csrf"]):
            abort(400)
        return None

    @bp.after_request
    def headers(response):
        response.headers["Cache-Control"] = "no-store"
        response.headers["X-Frame-Options"] = "DENY"
        response.headers["Referrer-Policy"] = "same-origin"
        response.headers["X-Content-Type-Options"] = "nosniff"
        return response

    @bp.route("/login", methods=["POST"])
    def login():
        ip = hmac.new(secret.encode(), (request.remote_addr or "").encode(), hashlib.sha256).hexdigest()
        since = datetime.now(timezone.utc).replace(tzinfo=None) - timedelta(minutes=WINDOW_MINUTES)
        db_run("DELETE FROM admin_failures WHERE at < %s", (since,))
        count = db_run("SELECT COUNT(*) AS total, COALESCE(SUM(ip = %s), 0) AS mine FROM admin_failures",
                       (ip,), "one")
        if count["mine"] >= MAX_FAILURES_IP or count["total"] >= MAX_FAILURES_ALL:
            return page(logged=False, status=429,
                        message=f"Demasiadas tentativas. Tenta daqui a {WINDOW_MINUTES} minutos.")
        if not hmac.compare_digest(request.form.get("password", "").encode(), password().encode()):
            db_run("INSERT INTO admin_failures (ip, at) VALUES (%s, UTC_TIMESTAMP())", (ip,))
            return page(logged=False, status=401, message="Palavra-passe errada.")
        expires = datetime.now(timezone.utc) + timedelta(hours=SESSION_HOURS)
        token = jwt.encode({"csrf": secrets.token_hex(16), "exp": expires}, signing_key(), algorithm="HS256")
        response = redirect("/admin/")
        response.set_cookie(COOKIE, token, max_age=SESSION_HOURS * 3600, path="/admin", httponly=True,
                            samesite="Strict", secure=request.is_secure)
        return response

    @bp.route("/logout", methods=["POST"])
    def logout():
        response = redirect("/admin/")
        response.delete_cookie(COOKIE, path="/admin")
        return response

    @bp.route("/", methods=["GET"])
    def home():
        def count(sql, params=()):
            return db_run(sql, params, "one")["n"]

        cards = [
            ("Utilizadores", count("SELECT COUNT(*) AS n FROM users")),
            ("Novos (7 dias)", count("SELECT COUNT(*) AS n FROM users WHERE created_at > NOW() - INTERVAL 7 DAY")),
            ("Downloads hoje", count("SELECT COALESCE(SUM(downloads), 0) AS n FROM download_usage WHERE day = %s",
                                     (billing.today(),))),
            ("A descarregar", count("SELECT COUNT(*) AS n FROM download_jobs WHERE status IN "
                                    "('queued', 'starting', 'downloading', 'processing')")),
            ("Pagamentos à espera", count("SELECT COUNT(*) AS n FROM payment_requests WHERE status = 'pending'")),
            ("Planos ativos", count("SELECT COUNT(DISTINCT user_id) AS n FROM subscriptions WHERE status = 'active' "
                                    "AND plan <> 'free' AND (renews_at IS NULL OR renews_at > UTC_TIMESTAMP())")),
        ]
        return page("home", cards=cards + health())

    @bp.route("/payments", methods=["GET"])
    def payments():
        rows = db_run(
            "SELECT p.id, p.reference, p.item_id, p.amount_kz, p.status, p.note, p.proof_url, p.created_at, "
            "u.name, u.email FROM payment_requests p JOIN users u ON u.id = p.user_id "
            "ORDER BY p.status = 'pending' DESC, p.created_at DESC LIMIT 100", (), "all")
        for row in rows:
            row["label"] = billing.BY_ID.get(row["item_id"], {}).get("label", row["item_id"])
        return page("payments", rows=rows)

    @bp.route("/payments/<pid>/proof", methods=["GET"])
    def proof(pid):
        row = db_run("SELECT proof_url FROM payment_requests WHERE id = %s", (pid,), "one")
        name = os.path.basename((row or {}).get("proof_url") or "")
        path = billing.PROOFS_DIR / name
        if not name or not path.is_file():
            abort(404)
        return send_file(path)

    @bp.route("/review", methods=["POST"])
    def review():
        approved = request.form.get("action") == "approve"
        done = billing.review(db_run, request.form.get("reference", ""), approved,
                              request.form.get("note", "").strip())
        message = ("Plano ativado." if approved else "Pedido recusado.") if done else "Esse pedido já foi tratado."
        return redirect(f"/admin/payments?m={message}")

    @bp.route("/users", methods=["GET"])
    def users():
        q = request.args.get("q", "").strip()
        like = "%" + q.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%"
        rows = db_run("SELECT app_id, name, email, status, created_at FROM users "
                      "WHERE name LIKE %s OR email LIKE %s ORDER BY created_at DESC LIMIT 100", (like, like), "all")
        for row in rows:
            row["plan_label"] = billing.BY_ID[billing.plan_of(db_run, row["app_id"])]["label"]
            row["today"] = billing.usage_of(db_run, f"u:{row['app_id']}")[0]
        return page("users", rows=rows, q=q, plans=billing.PLANS)

    @bp.route("/users/action", methods=["POST"])
    def user_action():
        action = request.form.get("action")
        user = db_run("SELECT app_id, id, status FROM users WHERE app_id = %s",
                      (request.form.get("uid", type=int),), "one")
        if not user:
            abort(404)
        message = "Nada mudou."
        if action == "reset":
            db_run("DELETE FROM download_usage WHERE subject = %s AND day = %s",
                   (f"u:{user['app_id']}", billing.today()))
            message = "Limite de hoje reposto."
        elif action == "grant" and billing.BY_ID.get(request.form.get("plan"), {}).get("price"):
            billing.activate(db_run, user["id"], request.form["plan"])
            message = "Plano ativado por 30 dias."
        elif action == "block" and user["status"] == "active":
            db_run("UPDATE users SET status = 'deactivated' WHERE app_id = %s", (user["app_id"],))
            message = "Conta bloqueada."
        elif action == "unblock" and user["status"] == "deactivated":
            db_run("UPDATE users SET status = 'active' WHERE app_id = %s", (user["app_id"],))
            message = "Conta desbloqueada."
        return redirect(f"/admin/users?m={message}")

    @bp.route("/messages", methods=["GET"])
    def messages():
        return page("messages", rows=db_run(
            "SELECT id, kind, name, email, subject, message, created_at FROM contact_messages "
            "ORDER BY id DESC LIMIT 100", (), "all"))

    @bp.route("/errors", methods=["GET"])
    def errors():
        return page("errors", rows=db_run(
            "SELECT url, error, updated_at FROM download_jobs WHERE status = 'error' "
            "ORDER BY updated_at DESC LIMIT 50", (), "all"))

    app.register_blueprint(bp)
