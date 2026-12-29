"""Administração em /admin.

Só existe se o .env tiver ADMIN_PASSWORD com pelo menos 12 caracteres; sem isso /admin responde 404.
Essa palavra-passe (sem email) é a do proprietário, que cria a equipa com papéis e privilégios.
"""
import hashlib
import hmac
import ipaddress
import json
import os
import secrets
from datetime import timedelta
from functools import wraps

from flask import Blueprint, abort, g, jsonify, redirect, render_template, request
from werkzeug.security import check_password_hash

import store

COOKIE = "flw_admin"
FLASH = "flw_flash"
MAX_FAILURES_ALL = 30

PERMISSIONS = {
    "dashboard": "Dashboard", "users": "Utilizadores", "payments": "Pagamentos", "plans": "Planos e bónus",
    "messages": "Mensagens", "comms": "Notificações e emails", "ads": "Publicidade",
    "blocking": "Conteúdo bloqueado", "insights": "Utilização da app", "site": "Site",
    "backups": "Cópias de segurança", "system": "Servidor e cookies",
}
ROLES = {"admin": "Administração", "finance": "Financeiro", "support": "Apoio", "editor": "Conteúdo"}

# (grupo, [(rota, texto, permissão)]) — `owner` é exclusivo do proprietário.
MENU = [
    ("Geral", [("home", "Dashboard", "dashboard")]),
    ("Negócio", [("payments", "Pagamentos", "payments"), ("plans", "Planos e bónus", "plans"),
                 ("ads", "Publicidade", "ads")]),
    ("Pessoas", [("users", "Utilizadores", "users"), ("staff", "Equipa e papéis", "owner")]),
    ("Comunicação", [("messages", "Mensagens", "messages"), ("notifications", "Notificações", "comms"),
                     ("emails", "Emails", "comms")]),
    ("Produto", [("blocking", "Conteúdo bloqueado", "blocking"), ("insights", "Utilização", "insights"),
                 ("site", "Site", "site"), ("releases", "Versões da app", "owner")]),
    ("Sistema", [("security", "Segurança", "owner"), ("backups", "Cópias de segurança", "backups"),
                 ("server", "Servidor e cookies", "system"), ("audit", "Registo de atividade", "owner")]),
]


class Panel:
    """O que todos os módulos da administração partilham."""

    def __init__(self, app, db_run, connect, secret, health, cookie_target):
        self.app, self.db, self.connect, self.secret = app, db_run, connect, secret
        self.health, self.cookie_target = health, cookie_target
        self.bp = Blueprint("admin", __name__, url_prefix="/admin")

    # --- chaves e identidade
    @staticmethod
    def owner_password():
        value = os.getenv("ADMIN_PASSWORD", "")
        return value if len(value) >= 12 else None

    def digest(self, text):
        # Mudar a palavra-passe de administração termina todas as sessões abertas.
        key = f"{self.secret}:{self.owner_password()}".encode()
        return hmac.new(key, text.encode(), hashlib.sha256).hexdigest()

    def permissions(self, admin):
        if admin["role"] == "owner":
            return set(PERMISSIONS) | {"owner"}
        return set(store.get(self.db, "roles").get(admin["role"], []))

    def load_session(self):
        token = request.cookies.get(COOKIE, "")
        if not token:
            return None
        row = self.db("SELECT * FROM admin_sessions WHERE id = %s AND revoked = 0", (self.digest(token),), "one")
        if not row:
            return None
        rules, now = store.get(self.db, "security"), store.now()
        if (now - row["last_seen"] > timedelta(minutes=int(rules["idle_minutes"]))
                or now - row["created_at"] > timedelta(hours=int(rules["max_hours"]))):
            self.db("UPDATE admin_sessions SET revoked = 1 WHERE id = %s", (row["id"],))
            return None
        if row["admin_id"] == 0:
            admin = {"id": 0, "name": "Proprietário", "email": "proprietário", "role": "owner"}
        else:
            admin = self.db("SELECT id, name, email, role FROM admin_users WHERE id = %s AND active = 1",
                            (row["admin_id"],), "one")
        return (row, admin) if admin else None

    # --- respostas
    def audit(self, action, detail="", actor=None):
        who = actor or (g.admin["email"] if g.get("admin") else "anónimo")
        self.db("INSERT INTO audit_log (actor, action, detail, at) VALUES (%s, %s, %s, %s)",
                (who[:160], action[:60], str(detail)[:500], store.now()))

    def done(self, endpoint, message, level="success", **values):
        """Volta a uma página com um aviso (guardado num cookie, mostrado uma vez)."""
        from flask import url_for
        response = redirect(url_for("admin." + endpoint, **values))
        response.set_cookie(FLASH, self.digest(f"{level}|{message}") + "|" + json.dumps([level, message]),
                            max_age=60, path="/admin", httponly=True, samesite="Strict")
        return response

    def read_flash(self):
        try:
            signature, raw = request.cookies.get(FLASH, "").split("|", 1)
            level, message = json.loads(raw)
        except ValueError:
            return None
        return (level, message) if hmac.compare_digest(signature, self.digest(f"{level}|{message}")) else None

    def page(self, template, tab="", code=200, notice=None, **context):
        admin = g.get("admin")
        allowed = self.permissions(admin) if admin else set()
        menu = [(group, [i for i in items if i[2] in allowed]) for group, items in MENU]
        return render_template(
            f"admin/{template}.html", tab=tab, admin=admin, allowed=allowed,
            menu=[(group, items) for group, items in menu if items],
            csrf=g.sess["csrf"] if g.get("sess") else "", notice=notice or self.read_flash(),
            idle=int(store.get(self.db, "security")["idle_minutes"]), local=store.to_local, **context), code

    def route(self, rule, permission, methods=("GET",)):
        """Regista uma rota que exige sessão e o privilégio indicado."""
        def decorator(view):
            @wraps(view)
            def wrapped(*args, **kwargs):
                if permission and permission not in self.permissions(g.admin):
                    return self.page("error", code=403,
                                     message="A tua conta não tem acesso a esta área.")
                return view(*args, **kwargs)
            self.bp.add_url_rule(rule, view.__name__, wrapped, methods=list(methods))
            return wrapped
        return decorator

    # --- entrada e proteção
    def address(self):
        return request.remote_addr or ""

    def ip_allowed(self):
        rules = store.get(self.db, "security")["allowed_ips"].split()
        if not rules:
            return True
        try:
            ip = ipaddress.ip_address(self.address())
            return any(ip in ipaddress.ip_network(rule, strict=False) for rule in rules)
        except ValueError:
            return False

    def setup(self):
        bp = self.bp

        @bp.before_request
        def guard():
            if not self.owner_password():
                abort(404)
            store.ensure(self.db)
            if not self.ip_allowed():
                abort(404)
            g.admin = g.sess = None
            if request.endpoint == "admin.login":
                return None
            found = self.load_session()
            if not found:
                if request.path == "/admin/live":
                    return jsonify({"error": "Sessão terminada."}), 401
                return self.page("login", code=401)
            g.sess, g.admin = found
            if request.method == "POST" and not hmac.compare_digest(request.form.get("csrf", ""), g.sess["csrf"]):
                abort(400)
            # As atualizações automáticas não contam como atividade: senão a sessão nunca expirava.
            if request.path != "/admin/live":
                self.db("UPDATE admin_sessions SET last_seen = %s WHERE id = %s", (store.now(), g.sess["id"]))
            return None

        @bp.after_request
        def headers(response):
            response.headers["Cache-Control"] = "no-store"
            response.headers["X-Frame-Options"] = "DENY"
            response.headers["Referrer-Policy"] = "same-origin"
            response.headers["X-Content-Type-Options"] = "nosniff"
            response.headers["Content-Security-Policy"] = (
                "default-src 'self'; img-src 'self' https: data:; style-src 'self' 'unsafe-inline'; "
                "frame-ancestors 'none'; form-action 'self'")
            if FLASH in request.cookies and FLASH not in response.headers.get("Set-Cookie", ""):
                response.delete_cookie(FLASH, path="/admin")
            return response

        @bp.route("/login", methods=["POST"])
        def login():
            rules = store.get(self.db, "security")
            ip = self.digest(f"ip:{self.address()}")
            since = store.now() - timedelta(minutes=int(rules["lock_minutes"]))
            self.db("DELETE FROM admin_failures WHERE at < %s", (since,))
            count = self.db("SELECT COUNT(*) AS total, COALESCE(SUM(ip = %s), 0) AS mine FROM admin_failures",
                            (ip,), "one")
            if count["mine"] >= int(rules["max_failures"]) or count["total"] >= MAX_FAILURES_ALL:
                return self.page("login", code=429, notice=(
                    "error", f"Demasiadas tentativas. Tenta daqui a {rules['lock_minutes']} minutos."))
            email = request.form.get("email", "").strip().lower()
            password = request.form.get("password", "")
            admin_id = None
            if not email:
                if hmac.compare_digest(password.encode(), self.owner_password().encode()):
                    admin_id = 0
            else:
                row = self.db("SELECT id, password_hash FROM admin_users WHERE email = %s AND active = 1",
                              (email,), "one")
                if row and check_password_hash(row["password_hash"], password):
                    admin_id = row["id"]
                    self.db("UPDATE admin_users SET last_login_at = %s WHERE id = %s", (store.now(), admin_id))
            if admin_id is None:
                self.db("INSERT INTO admin_failures (ip, at) VALUES (%s, %s)", (ip, store.now()))
                self.audit("entrada falhada", "", actor=email or "proprietário")
                return self.page("login", code=401, notice=("error", "Email ou palavra-passe errados."))
            token = secrets.token_urlsafe(32)
            self.db("INSERT INTO admin_sessions (id, admin_id, ip, agent, csrf, created_at, last_seen) "
                    "VALUES (%s, %s, %s, %s, %s, %s, %s)",
                    (self.digest(token), admin_id, ip, request.headers.get("User-Agent", "")[:200],
                     secrets.token_hex(16), store.now(), store.now()))
            self.audit("entrou", "", actor=email or "proprietário")
            response = redirect("/admin/")
            response.set_cookie(COOKIE, token, max_age=int(rules["max_hours"]) * 3600, path="/admin",
                                httponly=True, samesite="Strict", secure=request.is_secure)
            return response

        @self.route("/logout", None, methods=("POST",))
        def logout():
            self.db("UPDATE admin_sessions SET revoked = 1 WHERE id = %s", (g.sess["id"],))
            response = redirect("/admin/")
            response.delete_cookie(COOKIE, path="/admin")
            return response

        @self.route("/ping", None, methods=("POST",))
        def ping():
            return jsonify({"message": "ok"})


def register(app, db_run, connect, secret, health, cookie_target):
    from . import comms, dashboard, growth, money, ops, people, releases, site

    panel = Panel(app, db_run, connect, secret, health, cookie_target)
    panel.setup()
    for module in (dashboard, people, money, comms, growth, site, releases, ops):
        module.routes(panel)
    app.register_blueprint(panel.bp)
    site.public_routes(app, db_run)
    releases.public_routes(app, db_run)
