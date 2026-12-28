"""Planos, pedidos de pagamento e aprovação (mesmas regras de server/plans.js e payments.js da web).

O pagamento é feito fora da app (Multicaixa ou transferência) e confirmado por uma pessoa:
    flask --app app payments                  # pedidos à espera
    flask --app app approve-payment FLW-XXXXXX
"""
import copy
import os
import secrets
from datetime import datetime, timedelta, timezone
from pathlib import Path

import click
from flask import g, jsonify, request

import mailer
import store

PROOFS_DIR = Path(__file__).parent / "uploads" / "proofs"
PROOF_TYPES = {b"\xff\xd8\xff": "jpg", b"\x89PNG": "png", b"%PDF": "pdf"}
PLANS = [
    {"id": "free", "label": "Gratuito", "price": 0, "popular": False, "benefits": [
        "5 downloads por dia", "1 desses downloads acima de 720p", "1 GB de armazenamento",
        "Ficheiros disponíveis durante 60 minutos"]},
    {"id": "pro_base", "label": "Pro Base", "price": 4000, "popular": False, "benefits": [
        "Downloads sem limite diário, na qualidade máxima", "Playlists completas",
        "5 GB de armazenamento", "Ficheiros disponíveis durante 30 dias", "Fila prioritária"]},
    {"id": "pro_plus", "label": "Pro Plus", "price": 7000, "popular": True, "benefits": [
        "Downloads sem limite diário, na qualidade máxima", "Playlists completas",
        "15 GB de armazenamento", "Ficheiros disponíveis durante 30 dias", "Fila prioritária"]},
    {"id": "pro_max", "label": "Pro Max", "price": 10000, "popular": False, "benefits": [
        "Downloads sem limite diário, na qualidade máxima", "Playlists completas",
        "30 GB de armazenamento", "Ficheiros disponíveis durante 60 dias", "Fila prioritária"]},
]
BY_ID = {p["id"]: p for p in PLANS}

# Limites de cada plano (iguais a server/plans.js da web). `daily: None` = sem limite diário.
RULES = {
    "free": {"storage_mb": 1024, "ttl_minutes": 60, "daily": 5, "hq": 1, "qr": 5},
    "pro_base": {"storage_mb": 5 * 1024, "ttl_minutes": 30 * 24 * 60, "daily": None, "hq": None, "qr": 50},
    "pro_plus": {"storage_mb": 15 * 1024, "ttl_minutes": 30 * 24 * 60, "daily": None, "hq": None, "qr": 150},
    "pro_max": {"storage_mb": 30 * 1024, "ttl_minutes": 60 * 24 * 60, "daily": None, "hq": None, "qr": 500},
}
FREE_MAX_HEIGHT = 720  # no plano gratuito, acima disto (ou "melhor qualidade") é o download máximo do dia
DEFAULT_DAYS = 30

# Os planos acima são o ponto de partida; a administração pode editá-los (chave `plans` das definições).
_DEFAULTS = [{**p, **RULES[p["id"]], "days": DEFAULT_DAYS, "active": True} for p in PLANS]
_DAYS = {}


def catalogue(db_run):
    """Todos os planos, incluindo os retirados de venda, com os limites de cada um."""
    return store.get(db_run, "plans") or copy.deepcopy(_DEFAULTS)


def load(db_run):
    """Atualiza PLANS, BY_ID e RULES com o que está guardado. Barato: as definições têm cache."""
    plans = store.get(db_run, "plans")
    if not plans:  # nada editado na administração: valem os planos deste ficheiro
        return
    PLANS[:] = [{k: p[k] for k in ("id", "label", "price", "popular", "benefits")} for p in plans if p["active"]]
    for plan in plans:  # um plano retirado continua a valer para quem já o tem
        BY_ID[plan["id"]] = {k: plan[k] for k in ("id", "label", "price", "popular", "benefits")}
        RULES[plan["id"]] = {k: plan[k] for k in ("storage_mb", "ttl_minutes", "daily", "hq", "qr")}
        _DAYS[plan["id"]] = plan["days"]


class LimitError(Exception):
    def __init__(self, message, code, status=429):
        super().__init__(message)
        self.code, self.status = code, status


def today():
    """O dia conta na hora de Luanda (UTC+1)."""
    return (datetime.now(timezone.utc) + timedelta(hours=1)).date()


def plan_of(db_run, app_id):
    row = db_run(
        "SELECT s.plan FROM subscriptions s JOIN users u ON u.id = s.user_id "
        "WHERE u.app_id = %s AND s.status = 'active' AND (s.renews_at IS NULL OR s.renews_at > UTC_TIMESTAMP()) "
        "ORDER BY s.id DESC LIMIT 1", (app_id,), "one") if app_id is not None else None
    return row["plan"] if row and row["plan"] in RULES else "free"


def usage_of(db_run, subject):
    row = db_run("SELECT downloads, hq FROM download_usage WHERE subject = %s AND day = %s",
                 (subject, today()), "one")
    return (row["downloads"], row["hq"]) if row else (0, 0)


def _locked_usage(cur, subject, day):
    cur.execute("INSERT IGNORE INTO download_usage (subject, day) VALUES (%s, %s)", (subject, day))
    cur.execute("SELECT downloads, hq FROM download_usage WHERE subject = %s AND day = %s FOR UPDATE",
                (subject, day))
    return cur.fetchone()


def charge(get_db, app_id, job_id, plan, hq):
    """Conta um download do plano gratuito; a transação impede que dois pedidos usem a mesma vaga."""
    rules = RULES[plan]
    if rules["daily"] is None:
        return
    subject, day = f"u:{app_id}", today()
    conn = get_db()
    try:
        conn.begin()
        with conn.cursor() as cur:
            used = _locked_usage(cur, subject, day)
            if used["downloads"] >= rules["daily"]:
                raise LimitError(f"Já fizeste os {rules['daily']} downloads gratuitos de hoje. "
                                 "Volta amanhã ou passa para o Pro, sem limite diário.",
                                 "daily_downloads_exceeded")
            if hq and used["hq"] >= rules["hq"]:
                raise LimitError("Já usaste o download em qualidade máxima de hoje. Escolhe até "
                                 f"{FREE_MAX_HEIGHT}p, ou passa para o Pro.", "daily_hq_used")
            cur.execute("UPDATE download_usage SET downloads = downloads + 1, hq = hq + %s "
                        "WHERE subject = %s AND day = %s", (int(hq), subject, day))
            cur.execute("INSERT INTO download_charges (job_id, subject, day, hq) VALUES (%s, %s, %s, %s)",
                        (job_id, subject, day, int(hq)))
        conn.commit()
    except BaseException:
        conn.rollback()
        raise
    finally:
        conn.close()


def refund(get_db, job_id):
    """Devolve a vaga de um download que falhou ou foi cancelado (só uma vez)."""
    conn = get_db()
    try:
        conn.begin()
        with conn.cursor() as cur:
            cur.execute("SELECT subject, day, hq FROM download_charges WHERE job_id = %s FOR UPDATE", (job_id,))
            row = cur.fetchone()
            if row:
                cur.execute("DELETE FROM download_charges WHERE job_id = %s", (job_id,))
                cur.execute("UPDATE download_usage SET downloads = GREATEST(0, downloads - 1), "
                            "hq = GREATEST(0, hq - %s) WHERE subject = %s AND day = %s",
                            (row["hq"], row["subject"], row["day"]))
        conn.commit()
    finally:
        conn.close()


def take_qr(get_db, app_id, plan):
    """Quota diária de códigos QR pedidos ao servidor (a app cria os seus no telemóvel)."""
    limit, subject, day = RULES[plan]["qr"], f"qr:{app_id}", today()
    conn = get_db()
    try:
        conn.begin()
        with conn.cursor() as cur:
            if _locked_usage(cur, subject, day)["downloads"] >= limit:
                raise LimitError(f"Atingiste os {limit} códigos QR de hoje na API.", "daily_qr_exceeded")
            cur.execute("UPDATE download_usage SET downloads = downloads + 1 WHERE subject = %s AND day = %s",
                        (subject, day))
        conn.commit()
    except BaseException:
        conn.rollback()
        raise
    finally:
        conn.close()


def ensure_tables(cur):
    """Numa base já unificada com a web estas tabelas existem; numa instalação nova são criadas."""
    cur.execute("""
        CREATE TABLE IF NOT EXISTS subscriptions (
            id BIGINT AUTO_INCREMENT PRIMARY KEY,
            user_id CHAR(12) NOT NULL,
            plan VARCHAR(20) NOT NULL DEFAULT 'free',
            status ENUM('active','canceled','past_due') NOT NULL DEFAULT 'active',
            started_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
            renews_at DATETIME(3) NULL,
            canceled_at DATETIME(3) NULL,
            INDEX (user_id, status)
        )
    """)
    cur.execute("""
        CREATE TABLE IF NOT EXISTS payment_requests (
            id CHAR(12) NOT NULL PRIMARY KEY,
            user_id CHAR(12) NOT NULL,
            kind ENUM('plan','storage_addon') NOT NULL,
            item_id VARCHAR(20) NOT NULL,
            amount_kz INT NOT NULL,
            reference VARCHAR(20) NOT NULL,
            proof_url VARCHAR(255) NULL,
            status ENUM('pending','approved','rejected') NOT NULL DEFAULT 'pending',
            note VARCHAR(255) NOT NULL DEFAULT '',
            created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
            reviewed_at DATETIME(3) NULL,
            INDEX (user_id, status)
        )
    """)
    cur.execute("""
        CREATE TABLE IF NOT EXISTS download_usage (
            subject VARCHAR(80) NOT NULL, day DATE NOT NULL,
            downloads INT NOT NULL DEFAULT 0, hq INT NOT NULL DEFAULT 0,
            PRIMARY KEY (subject, day)
        )
    """)
    cur.execute("""
        CREATE TABLE IF NOT EXISTS download_charges (
            job_id VARCHAR(64) NOT NULL PRIMARY KEY,
            subject VARCHAR(80) NOT NULL, day DATE NOT NULL, hq TINYINT(1) NOT NULL DEFAULT 0
        )
    """)


def activate(db_run, user_id, plan, days=None):
    """Ativa um plano. `user_id` é o `users.id` (partilhado com a web)."""
    db_run("INSERT INTO subscriptions (user_id, plan, renews_at) "
           "VALUES (%s, %s, UTC_TIMESTAMP(3) + INTERVAL %s DAY)",
           (user_id, plan, int(days or _DAYS.get(plan, DEFAULT_DAYS))))


def forget(db_run, user_id):
    """Ao apagar a conta: saem os comprovativos e os pedidos por tratar.
    Os pagamentos já decididos ficam como registo, sem ficheiro nem ligação a uma pessoa."""
    for row in db_run("SELECT proof_url FROM payment_requests WHERE user_id = %s AND proof_url IS NOT NULL",
                      (user_id,), "all"):
        (PROOFS_DIR / Path(row["proof_url"]).name).unlink(missing_ok=True)
    db_run("DELETE FROM payment_requests WHERE user_id = %s AND status = 'pending'", (user_id,))
    db_run("UPDATE payment_requests SET proof_url = NULL WHERE user_id = %s", (user_id,))


def review(db_run, reference, approved, note="", wait=False):
    """Aprova ou recusa um pedido pendente. Devolve False se já não estiver pendente."""
    row = db_run("SELECT p.*, u.email FROM payment_requests p JOIN users u ON u.id = p.user_id "
                 "WHERE p.reference = %s AND p.status = 'pending'", (reference,), "one")
    # A condição no UPDATE impede que dois cliques ativem o plano duas vezes.
    if not row or not db_run(
            "UPDATE payment_requests SET status = %s, note = %s, reviewed_at = UTC_TIMESTAMP(3) "
            "WHERE id = %s AND status = 'pending'",
            ("approved" if approved else "rejected", note[:255], row["id"])):
        return False
    if approved:
        activate(db_run, row["user_id"], row["item_id"])
    label = BY_ID.get(row["item_id"], {}).get("label", row["item_id"])
    mailer.send(db_run, row["email"], "payment_approved" if approved else "payment_rejected",
                {"label": label, "note": note}, wait=wait)
    return True


def register(app, require_jwt, db_run, storage_used):
    def web_id():
        uid = g.current_user["id"]
        return db_run("SELECT id FROM users WHERE app_id = %s", (uid,), "one")["id"]

    @app.route("/api/billing", methods=["GET"])
    @require_jwt
    def api_billing():
        uid = web_id()
        sub = db_run(
            "SELECT plan, renews_at FROM subscriptions WHERE user_id = %s AND status = 'active' "
            "AND (renews_at IS NULL OR renews_at > UTC_TIMESTAMP()) ORDER BY id DESC LIMIT 1", (uid,), "one")
        plan = sub["plan"] if sub and sub["plan"] in BY_ID else "free"
        rows = db_run(
            "SELECT id, item_id, amount_kz, reference, status, note, proof_url IS NOT NULL AS has_proof "
            "FROM payment_requests WHERE user_id = %s ORDER BY created_at DESC LIMIT 10", (uid,), "all")
        env = {"entity": "PAYMENT_ENTITY", "reference": "PAYMENT_REFERENCE", "iban": "PAYMENT_IBAN",
               "bank": "PAYMENT_BANK_NAME", "multicaixa": "PAYMENT_MULTICAIXA"}
        app_id = g.current_user["id"]
        rules = RULES[plan]
        downloads, hq = usage_of(db_run, f"u:{app_id}")
        limited = rules["daily"] is not None
        return jsonify({
            "usage": {
                "limited": limited,
                "per_day": rules["daily"],
                "downloads_left": max(0, rules["daily"] - downloads) if limited else None,
                "hq_left": max(0, rules["hq"] - hq) if limited else None,
                "max_height": FREE_MAX_HEIGHT,
                "storage_used_mb": round(storage_used(app_id) / 1048576, 1),
                "storage_mb": rules["storage_mb"],
            },
            "plans": PLANS,
            "current": {"plan": plan, "label": BY_ID[plan]["label"],
                        "until": sub["renews_at"].strftime("%d/%m/%Y") if plan != "free" and sub["renews_at"] else None},
            "payment": {k: os.getenv(v) for k, v in env.items() if os.getenv(v)},
            "requests": [{**r, "label": BY_ID.get(r["item_id"], {}).get("label", r["item_id"]),
                          "has_proof": bool(r["has_proof"])} for r in rows],
        })

    @app.route("/api/billing/payments", methods=["POST"])
    @require_jwt
    def api_billing_request():
        wanted = (request.get_json(silent=True) or {}).get("plan")
        plan = next((p for p in PLANS if p["id"] == wanted), None)  # só planos à venda
        if not plan or not plan["price"]:
            return jsonify({"error": "Escolhe um plano pago."}), 400
        uid = web_id()
        if db_run("SELECT id FROM payment_requests WHERE user_id = %s AND status = 'pending'", (uid,), "one"):
            return jsonify({"error": "Já tens um pedido à espera de confirmação."}), 409
        reference = f"FLW-{secrets.token_hex(3).upper()}"
        db_run("INSERT INTO payment_requests (id, user_id, kind, item_id, amount_kz, reference) "
               "VALUES (%s, %s, 'plan', %s, %s, %s)",
               (secrets.token_hex(6), uid, plan["id"], plan["price"], reference))
        mailer.send(db_run, g.current_user["email"], "payment_pending",
                    {"label": plan["label"], "amount": plan["price"], "reference": reference})
        return jsonify({"message": "Pedido registado.", "reference": reference}), 201

    @app.route("/api/billing/payments/<pid>/proof", methods=["POST"])
    @require_jwt
    def api_billing_proof(pid):
        row = db_run("SELECT id FROM payment_requests WHERE id = %s AND user_id = %s AND status = 'pending'",
                     (pid, web_id()), "one")
        if not row:
            return jsonify({"error": "Pedido não encontrado."}), 404
        upload = request.files.get("file")
        data = upload.read(5 * 1024 * 1024 + 1) if upload else b""
        ext = next((e for magic, e in PROOF_TYPES.items() if data.startswith(magic)), None)
        if not ext or len(data) > 5 * 1024 * 1024:
            return jsonify({"error": "Envia uma imagem JPG/PNG ou um PDF até 5 MB."}), 400
        PROOFS_DIR.mkdir(parents=True, exist_ok=True)
        name = f"{row['id']}.{ext}"
        (PROOFS_DIR / name).write_bytes(data)
        db_run("UPDATE payment_requests SET proof_url = %s WHERE id = %s", (name, row["id"]))
        return jsonify({"message": "Comprovativo enviado."})

    @app.cli.command("payments")
    def payments_command():
        """Lista os pedidos de pagamento à espera."""
        for r in db_run("SELECT p.reference, p.item_id, p.amount_kz, p.proof_url, u.email FROM payment_requests p "
                        "JOIN users u ON u.id = p.user_id WHERE p.status = 'pending'", (), "all"):
            click.echo(f"{r['reference']}  {r['item_id']}  {r['amount_kz']} Kz  {r['email']}  "
                       f"comprovativo: {PROOFS_DIR / r['proof_url'] if r['proof_url'] else 'não enviado'}")

    @app.cli.command("approve-payment")
    @click.argument("reference")
    def approve_command(reference):
        """Confirma um pagamento e ativa o plano por 30 dias."""
        if not review(db_run, reference, True, wait=True):
            raise click.ClickException("Não há pedido pendente com essa referência.")
        click.echo("Aprovado.")

    @app.cli.command("reject-payment")
    @click.argument("reference")
    @click.option("--motivo", default="")
    def reject_command(reference, motivo):
        """Recusa um pedido de pagamento."""
        if not review(db_run, reference, False, motivo, wait=True):
            raise click.ClickException("Não há pedido pendente com essa referência.")
        click.echo("Recusado.")
