"""Planos, pedidos de pagamento e aprovação (mesmas regras de server/plans.js e payments.js da web).

O pagamento é feito fora da app (Multicaixa ou transferência) e confirmado por uma pessoa:
    flask --app app payments                  # pedidos à espera
    flask --app app approve-payment FLW-XXXXXX
"""
import os
import secrets
from pathlib import Path

import click
from flask import g, jsonify, request

import mailer

PROOFS_DIR = Path(__file__).parent / "uploads" / "proofs"
PROOF_TYPES = {b"\xff\xd8\xff": "jpg", b"\x89PNG": "png", b"%PDF": "pdf"}
PLANS = [
    {"id": "free", "label": "Gratuito", "price": 0, "popular": False, "benefits": [
        "5 downloads por dia", "1 desses downloads acima de 720p", "1 GB de armazenamento",
        "Ficheiros disponíveis durante 60 minutos"]},
    {"id": "pro_base", "label": "Pro Base", "price": 4000, "popular": False, "benefits": [
        "Downloads sem limite diário, na qualidade máxima", "Transcrição e legendas",
        "5 GB de armazenamento", "Ficheiros disponíveis durante 30 dias", "Fila prioritária"]},
    {"id": "pro_plus", "label": "Pro Plus", "price": 7000, "popular": True, "benefits": [
        "Downloads sem limite diário, na qualidade máxima", "Transcrição e legendas",
        "15 GB de armazenamento", "Ficheiros disponíveis durante 30 dias", "Fila prioritária"]},
    {"id": "pro_max", "label": "Pro Max", "price": 10000, "popular": False, "benefits": [
        "Downloads sem limite diário, na qualidade máxima", "Transcrição e legendas",
        "30 GB de armazenamento", "Ficheiros disponíveis durante 60 dias", "Fila prioritária"]},
]
BY_ID = {p["id"]: p for p in PLANS}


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


def register(app, require_jwt, db_run):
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
        return jsonify({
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
        plan = BY_ID.get((request.get_json(silent=True) or {}).get("plan"))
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

    def pending(reference):
        row = db_run("SELECT p.*, u.email FROM payment_requests p JOIN users u ON u.id = p.user_id "
                     "WHERE p.reference = %s AND p.status = 'pending'", (reference,), "one")
        if not row:
            raise click.ClickException("Não há pedido pendente com essa referência.")
        return row

    @app.cli.command("payments")
    def payments_command():
        """Lista os pedidos de pagamento à espera."""
        for r in db_run("SELECT p.reference, p.item_id, p.amount_kz, p.proof_url, u.email FROM payment_requests p "
                        "JOIN users u ON u.id = p.user_id WHERE p.status = 'pending'", (), "all"):
            click.echo(f"{r['reference']}  {r['item_id']}  {r['amount_kz']} Kz  {r['email']}  "
                       f"comprovativo: {PROOFS_DIR / r['proof_url'] if r['proof_url'] else 'não enviado'}")

    def review(reference, approved, note=""):
        row = pending(reference)
        label = BY_ID.get(row["item_id"], {}).get("label", row["item_id"])
        db_run("UPDATE payment_requests SET status = %s, note = %s, reviewed_at = UTC_TIMESTAMP(3) WHERE id = %s",
               ("approved" if approved else "rejected", note[:255], row["id"]))
        if approved:
            db_run("INSERT INTO subscriptions (user_id, plan, renews_at) "
                   "VALUES (%s, %s, UTC_TIMESTAMP(3) + INTERVAL 30 DAY)", (row["user_id"], row["item_id"]))
        mailer.send(db_run, row["email"], "payment_approved" if approved else "payment_rejected",
                    {"label": label, "note": note}, wait=True)

    @app.cli.command("approve-payment")
    @click.argument("reference")
    def approve_command(reference):
        """Confirma um pagamento e ativa o plano por 30 dias."""
        review(reference, True)
        click.echo("Aprovado.")

    @app.cli.command("reject-payment")
    @click.argument("reference")
    @click.option("--motivo", default="")
    def reject_command(reference, motivo):
        """Recusa um pedido de pagamento."""
        review(reference, False, motivo)
        click.echo("Recusado.")
