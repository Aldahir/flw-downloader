"""Pagamentos (aprovar e recusar), planos e o bónus de transcrição."""
import re

from flask import abort, request, send_file
import os

import billing
import store

LIMITS = ("storage_mb", "ttl_minutes", "daily", "hq", "qr", "days")


def routes(panel):
    db = panel.db

    @panel.route("/payments", "payments")
    def payments():
        billing.load(db)
        status = request.args.get("status", "")
        where = "WHERE p.status = %s" if status in ("pending", "approved", "rejected") else ""
        rows = db("SELECT p.id, p.reference, p.item_id, p.amount_kz, p.status, p.note, p.proof_url, "
                  "CONVERT_TZ(p.created_at, @@session.time_zone, '+01:00') AS created_at, "
                  f"u.name, u.email FROM payment_requests p JOIN users u ON u.id = p.user_id {where} "
                  "ORDER BY p.status = 'pending' DESC, p.created_at DESC LIMIT 200",
                  (status,) if where else (), "all")
        for row in rows:
            row["label"] = billing.BY_ID.get(row["item_id"], {}).get("label", row["item_id"])
        return panel.page("payments", "payments", rows=rows, status=status)

    @panel.route("/payments/<pid>/proof", "payments")
    def proof(pid):
        row = db("SELECT proof_url FROM payment_requests WHERE id = %s", (pid,), "one")
        name = os.path.basename((row or {}).get("proof_url") or "")
        path = billing.PROOFS_DIR / name
        if not name or not path.is_file():
            abort(404)
        return send_file(path)

    @panel.route("/review", "payments", methods=("POST",))
    def review():
        billing.load(db)
        approved = request.form.get("action") == "approve"
        reference = request.form.get("reference", "")
        note = request.form.get("note", "").strip()
        if not approved and not note:
            return panel.done("payments", "Escreve o motivo da recusa.", "warning")
        if not billing.review(db, reference, approved, note):
            return panel.done("payments", "Esse pedido já foi tratado.", "info")
        panel.audit("pagamento aprovado" if approved else "pagamento recusado", f"{reference} {note}")
        return panel.done("payments", "Plano ativado." if approved else "Pedido recusado.")

    @panel.route("/plans", "plans")
    def plans():
        return panel.page("plans", "plans", plans=billing.catalogue(db), reward=store.get(db, "reward"))

    @panel.route("/plans/save", "plans", methods=("POST",))
    def plan_save():
        form = request.form
        plans = billing.catalogue(db)
        current = next((p for p in plans if p["id"] == form.get("id")), None)
        plan_id = current["id"] if current else form.get("id", "").strip().lower()
        label = form.get("label", "").strip()
        if not re.fullmatch(r"[a-z][a-z0-9_]{1,19}", plan_id) or not label:
            return panel.done("plans", "O identificador só leva letras minúsculas, números e _.", "error")
        try:
            price = int(form.get("price") or 0)
            numbers = {k: int(form[k]) if form.get(k, "").strip() else None for k in LIMITS}
        except ValueError:
            return panel.done("plans", "Os limites têm de ser números inteiros.", "error")
        if price < 0 or any(numbers[k] is None or numbers[k] < 1 for k in ("storage_mb", "ttl_minutes", "days")) \
                or numbers["qr"] is None or any(v is not None and v < 0 for v in numbers.values()):
            return panel.done("plans", "Preenche armazenamento, minutos, QR e dias com valores positivos.", "error")
        is_free = plan_id == "free"
        plan = {
            "id": plan_id, "label": label[:40], "price": 0 if is_free else price,
            "popular": form.get("popular") == "1",
            "active": True if is_free else form.get("active") == "1",
            "benefits": [b.strip()[:120] for b in form.get("benefits", "").splitlines() if b.strip()][:12],
            **numbers,
        }
        if not is_free and price <= 0:
            return panel.done("plans", "Um plano pago precisa de um preço.", "error")
        if current:
            plans[plans.index(current)] = plan
        else:
            plans.append(plan)
        store.put(db, "plans", plans)
        billing.load(db)
        panel.audit("plano guardado", f"{plan_id} {price} Kz")
        return panel.done("plans", f"Plano {label} guardado.")

    @panel.route("/plans/reward", "plans", methods=("POST",))
    def reward_save():
        try:
            amount, goal = int(request.form["amount_kz"]), int(request.form["goal"])
        except (KeyError, ValueError):
            return panel.done("plans", "Valor e número de transcrições têm de ser inteiros.", "error")
        if not 0 <= amount <= 1_000_000 or not 1 <= goal <= 1000:
            return panel.done("plans", "Valores fora do intervalo.", "error")
        store.put(db, "reward", {"enabled": request.form.get("enabled") == "1", "amount_kz": amount, "goal": goal})
        panel.audit("bónus alterado", f"{amount} Kz por {goal}")
        return panel.done("plans", "Bónus de transcrição guardado.")
