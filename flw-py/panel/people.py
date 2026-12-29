"""Utilizadores da app (com verificação por 3 perguntas), equipa, segurança e registo de atividade."""
import ipaddress
import re
from datetime import timedelta

from flask import abort, g, request
from werkzeug.security import generate_password_hash

import appapi
import billing
import scheduler
import store

from . import PERMISSIONS, ROLES

VERIFIED_MINUTES = 10
PER_PAGE = 50
# Ações que exigem identidade confirmada (ou um motivo escrito pelo proprietário).
SENSITIVE = {"email", "reset_password", "delete"}


def _verified(uid):
    row = g.sess
    return (row["verified_user"] == uid and row["verified_at"]
            and store.now() - row["verified_at"] < timedelta(minutes=VERIFIED_MINUTES))


def _number(name, low, high, default):
    try:
        return max(low, min(high, int(request.form.get(name, default))))
    except ValueError:
        return default


def routes(panel):
    db = panel.db

    @panel.route("/users", "users")
    def users():
        q = request.args.get("q", "").strip()
        status = request.args.get("status", "")
        page = max(1, request.args.get("page", 1, type=int))
        like = "%" + q.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%"
        where, params = "(name LIKE %s OR email LIKE %s)", [like, like]
        if status in ("active", "deactivated", "pending"):
            where += " AND status = %s"
            params.append(status)
        total = db(f"SELECT COUNT(*) AS n FROM users WHERE {where}", params, "one")["n"]
        rows = db(f"SELECT app_id, name, email, status, created_at FROM users WHERE {where} "
                  "ORDER BY created_at DESC LIMIT %s OFFSET %s", [*params, PER_PAGE, (page - 1) * PER_PAGE], "all")
        billing.load(db)
        for row in rows:
            row["plan_label"] = billing.BY_ID[billing.plan_of(db, row["app_id"])]["label"]
        return panel.page("users", "users", rows=rows, q=q, status=status, page_number=page, total=total,
                          pages=max(1, -(-total // PER_PAGE)))

    def find(uid):
        user = db("SELECT app_id, id, name, email, phone, status, blocked_reason, created_at FROM users "
                  "WHERE app_id = %s", (uid,), "one")
        if not user:
            abort(404)
        return user

    @panel.route("/users/<int:uid>", "users")
    def user_detail(uid):
        user = find(uid)
        billing.load(db)
        questions = db("SELECT q1, q2, q3 FROM user_questions WHERE user_id = %s", (uid,), "one")
        return panel.page(
            "user", "users", user=user, plan=billing.BY_ID[billing.plan_of(db, uid)],
            plans=[p for p in billing.PLANS if p["price"]], today=billing.usage_of(db, f"u:{uid}")[0],
            questions=[appapi.QUESTIONS[questions[k]] for k in ("q1", "q2", "q3")] if questions else [],
            verified=_verified(uid),
            jobs=db("SELECT title, url, status, created_at FROM download_jobs WHERE user_id = %s "
                    "ORDER BY created_at DESC LIMIT 10", (uid,), "all"),
            payments=db("SELECT reference, item_id, amount_kz, status, created_at FROM payment_requests "
                        "WHERE user_id = %s ORDER BY created_at DESC LIMIT 10", (user["id"],), "all"),
            messages=db("SELECT id, kind, subject, status, created_at FROM contact_messages WHERE user_id = %s "
                        "ORDER BY id DESC LIMIT 10", (uid,), "all"),
            sessions=db("SELECT COUNT(*) AS n FROM app_api_keys WHERE user_id = %s AND is_revoked = 0",
                        (uid,), "one")["n"])

    @panel.route("/users/<int:uid>/verify", "users", methods=("POST",))
    def user_verify(uid):
        find(uid)
        row = db("SELECT * FROM user_questions WHERE user_id = %s", (uid,), "one")
        if not row:
            return panel.done("user_detail", "Esta conta ainda não definiu as perguntas.", "warning", uid=uid)
        key = f"perguntas:{uid}"
        recent = db("SELECT COUNT(*) AS n FROM audit_log WHERE action = 'verificação falhada' AND detail = %s "
                    "AND at > %s", (key, store.now() - timedelta(hours=1)), "one")["n"]
        if recent >= 3:
            return panel.done("user_detail", "Três tentativas falhadas. Espera uma hora.", "error", uid=uid)
        if not appapi.answers_match(row, [request.form.get(f"a{i}", "") for i in (1, 2, 3)]):
            panel.audit("verificação falhada", key)
            return panel.done("user_detail", "As respostas não conferem.", "error", uid=uid)
        db("UPDATE admin_sessions SET verified_user = %s, verified_at = %s WHERE id = %s",
           (uid, store.now(), g.sess["id"]))
        panel.audit("identidade confirmada", key)
        return panel.done("user_detail", f"Identidade confirmada durante {VERIFIED_MINUTES} minutos.", uid=uid)

    def apply(user, action):
        """Faz a ação pedida sobre uma conta e devolve (mensagem, nível)."""
        uid = user["app_id"]
        if action == "reset":
            db("DELETE FROM download_usage WHERE subject = %s AND day = %s", (f"u:{uid}", billing.today()))
            return "Limite de hoje reposto.", "success"
        if action == "grant":
            billing.load(db)
            plan = request.form.get("plan")
            if not billing.BY_ID.get(plan, {}).get("price"):
                return "Escolhe um plano pago.", "error"
            billing.activate(db, user["id"], plan, _number("days", 1, 730, 30))
            return "Plano ativado.", "success"
        if action == "cancel_plan":
            db("UPDATE subscriptions SET status = 'canceled', canceled_at = UTC_TIMESTAMP(3) "
               "WHERE user_id = %s AND status = 'active'", (user["id"],))
            return "Plano cancelado. A conta voltou ao Gratuito.", "success"
        if action == "block" and user["status"] == "active":
            db("UPDATE users SET status = 'deactivated', blocked_reason = %s WHERE app_id = %s",
               (request.form.get("reason", "").strip()[:200], uid))
            return "Conta bloqueada.", "success"
        if action == "unblock" and user["status"] == "deactivated":
            db("UPDATE users SET status = 'active', blocked_reason = '' WHERE app_id = %s", (uid,))
            return "Conta desbloqueada.", "success"
        if action == "logout":
            db("UPDATE app_api_keys SET is_revoked = 1 WHERE user_id = %s", (uid,))
            return "Sessões terminadas em todos os dispositivos.", "success"
        if action == "reset_password":
            db("UPDATE app_api_keys SET is_revoked = 1 WHERE user_id = %s", (uid,))
            scheduler.queue_email(db, user["email"], "Repõe a tua palavra-passe",
                                  "As tuas sessões foram terminadas pela equipa de apoio. Na app, escolhe "
                                  "“Esqueci-me da palavra-passe” para definires uma nova.")
            scheduler.send_queued(db, 1)
            return "Sessões terminadas e instruções enviadas por email.", "success"
        if action == "email":
            email = request.form.get("email", "").strip().lower()
            if not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
                return "Email inválido.", "error"
            if db("SELECT app_id FROM users WHERE email = %s AND app_id <> %s", (email, uid), "one"):
                return "Já há uma conta com esse email.", "error"
            db("UPDATE users SET email = %s WHERE app_id = %s", (email, uid))
            db("UPDATE app_api_keys SET is_revoked = 1 WHERE user_id = %s", (uid,))
            return "Email alterado.", "success"
        return "Nada mudou.", "info"

    @panel.route("/users/action", "users", methods=("POST",))
    def user_action():
        action = request.form.get("action", "")
        user = find(request.form.get("uid", type=int))
        uid = user["app_id"]
        if action in SENSITIVE and not _verified(uid):
            reason = request.form.get("reason", "").strip()
            if g.admin["role"] != "owner" or len(reason) < 10:
                return panel.done("user_detail", "Confirma primeiro a identidade com as três perguntas "
                                  "(o proprietário pode avançar escrevendo o motivo).", "warning", uid=uid)
            panel.audit("sem verificação", f"{action} em {uid}: {reason}")
        if action == "delete":
            billing.forget(db, user["id"])
            db("DELETE FROM user_questions WHERE user_id = %s", (uid,))
            db("DELETE FROM users WHERE app_id = %s", (uid,))
            panel.audit("conta eliminada", uid)
            return panel.done("users", "Conta eliminada.")
        message, level = apply(user, action)
        panel.audit(f"utilizador: {action}", uid)
        return panel.done("user_detail", message, level, uid=uid)

    # --- equipa e papéis (só o proprietário)
    @panel.route("/staff", "owner")
    def staff():
        return panel.page("staff", "staff", rows=db("SELECT * FROM admin_users ORDER BY name", (), "all"),
                          roles=ROLES, permissions=PERMISSIONS, matrix=store.get(db, "roles"),
                          minimum=store.get(db, "security")["staff_password_min"])

    @panel.route("/staff/save", "owner", methods=("POST",))
    def staff_save():
        form = request.form
        member = form.get("id", type=int)
        role = form.get("role")
        password = form.get("password", "")
        minimum = int(store.get(db, "security")["staff_password_min"])
        if role not in ROLES:
            return panel.done("staff", "Papel desconhecido.", "error")
        if password and len(password) < minimum:
            return panel.done("staff", f"A palavra-passe precisa de {minimum} caracteres.", "error")
        if member:
            active = int(form.get("active") == "1")
            db("UPDATE admin_users SET role = %s, active = %s WHERE id = %s", (role, active, member))
            if password:
                db("UPDATE admin_users SET password_hash = %s WHERE id = %s",
                   (generate_password_hash(password), member))
            db("UPDATE admin_sessions SET revoked = 1 WHERE admin_id = %s", (member,))
            panel.audit("equipa alterada", f"{member} {role} ativo={active}")
            return panel.done("staff", "Membro atualizado. Terá de entrar de novo.")
        email, name = form.get("email", "").strip().lower(), form.get("name", "").strip()
        if "@" not in email or not name or not password:
            return panel.done("staff", "Indica nome, email e palavra-passe.", "error")
        if db("SELECT id FROM admin_users WHERE email = %s", (email,), "one"):
            return panel.done("staff", "Já existe um membro com esse email.", "error")
        db("INSERT INTO admin_users (email, name, role, password_hash, created_at) VALUES (%s, %s, %s, %s, %s)",
           (email[:160], name[:120], role, generate_password_hash(password), store.now()))
        panel.audit("membro criado", f"{email} {role}")
        return panel.done("staff", "Membro criado.")

    @panel.route("/staff/roles", "owner", methods=("POST",))
    def staff_roles():
        matrix = {role: [p for p in PERMISSIONS if request.form.get(f"{role}:{p}")] for role in ROLES}
        store.put(db, "roles", matrix)
        panel.audit("privilégios alterados")
        return panel.done("staff", "Privilégios guardados.")

    # --- segurança
    @panel.route("/security", "owner")
    def security():
        sessions = db(
            "SELECT s.id, s.admin_id, s.agent, s.created_at, s.last_seen, a.name FROM admin_sessions s "
            "LEFT JOIN admin_users a ON a.id = s.admin_id WHERE s.revoked = 0 AND s.last_seen > %s "
            "ORDER BY s.last_seen DESC",
            (store.now() - timedelta(minutes=int(store.get(db, "security")["idle_minutes"])),), "all")
        return panel.page("security", "security", rules=store.get(db, "security"), sessions=sessions,
                          current=g.sess["id"], address=panel.address())

    @panel.route("/security/save", "owner", methods=("POST",))
    def security_save():
        allowed = request.form.get("allowed_ips", "").replace(",", " ").split()
        try:
            networks = [ipaddress.ip_network(a, strict=False) for a in allowed]
            mine = not networks or any(ipaddress.ip_address(panel.address()) in n for n in networks)
        except ValueError:
            return panel.done("security", "Há um endereço IP mal escrito.", "error")
        if not mine:  # evita que o proprietário se tranque fora
            return panel.done("security", f"A lista tem de incluir o teu endereço ({panel.address()}).", "error")
        old = store.get(db, "security")
        store.put(db, "security", {
            "idle_minutes": _number("idle_minutes", 2, 1440, old["idle_minutes"]),
            "max_hours": _number("max_hours", 1, 72, old["max_hours"]),
            "max_failures": _number("max_failures", 3, 20, old["max_failures"]),
            "lock_minutes": _number("lock_minutes", 1, 1440, old["lock_minutes"]),
            "staff_password_min": _number("staff_password_min", 10, 64, old["staff_password_min"]),
            "allowed_ips": " ".join(allowed),
            "app_login_failures": _number("app_login_failures", 3, 50, old["app_login_failures"]),
            "app_register_per_hour": _number("app_register_per_hour", 1, 1000, old["app_register_per_hour"]),
            **{k: request.form.get(k) == "1" for k in
               ("allow_registrations", "maintenance", "ask_security_questions")},
        })
        panel.audit("segurança alterada")
        return panel.done("security", "Definições de segurança guardadas.")

    @panel.route("/security/sessions", "owner", methods=("POST",))
    def security_sessions():
        if request.form.get("action") == "app_logout_all":
            db("UPDATE app_api_keys SET is_revoked = 1")
            panel.audit("todas as sessões da app terminadas")
            return panel.done("security", "Todos os utilizadores terão de entrar de novo.")
        db("UPDATE admin_sessions SET revoked = 1 WHERE id = %s", (request.form.get("id", ""),))
        panel.audit("sessão terminada")
        return panel.done("security", "Sessão terminada.")

    @panel.route("/audit", "owner")
    def audit():
        return panel.page("audit", "audit",
                          rows=db("SELECT actor, action, detail, at FROM audit_log ORDER BY id DESC LIMIT 200",
                                  (), "all"))
