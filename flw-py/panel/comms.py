"""Mensagens recebidas (separadas por tipo), notificações e emails."""
from flask import abort, g, request

import re
import unicodedata
import mailer
import scheduler
import store

BOXES = {"report": "Denúncias", "complaint": "Reclamações", "contact": "Contactos", "refund": "Reembolsos",
         "reward": "Prémios"}
STATES = {"new": "Novo", "open": "Em tratamento", "done": "Resolvido"}
# Denúncias antigas chegavam como contacto ou reclamação com o assunto "Denúncia: …".
IS_REPORT = "(kind = 'report' OR subject LIKE 'Denúncia:%%')"


def personalise(text, name):
    """Troca {nome} pelo nome da conta; sem nome, desaparece com a vírgula que o antecede."""
    if name:
        return text.replace("{nome}", name)
    return re.sub(r",?[ \t]*\{nome\}", "", text)


def _condition(box):
    if box == "report":
        return IS_REPORT, ()
    if box == "contact":
        known = ("report", "complaint", "refund", "reward")
        return f"kind NOT IN (%s, %s, %s, %s) AND NOT {IS_REPORT}", known
    return f"kind = %s AND NOT {IS_REPORT}", (box,)


def routes(panel):
    db = panel.db

    @panel.route("/messages", "messages")
    def messages():
        box = request.args.get("box", "report")
        if box not in BOXES:
            box = "report"
        counts = {}
        for key in BOXES:
            where, params = _condition(key)
            counts[key] = db(f"SELECT COUNT(*) AS n FROM contact_messages WHERE status <> 'done' AND {where}",
                             params, "one")["n"]
        where, params = _condition(box)
        rows = db("SELECT id, kind, name, email, subject, message, status, reply, replied_at, "
                  "CONVERT_TZ(created_at, @@session.time_zone, '+01:00') AS created_at "
                  f"FROM contact_messages WHERE {where} ORDER BY status = 'done', id DESC LIMIT 100", params, "all")
        return panel.page("messages", "messages", rows=rows, box=box, boxes=BOXES, counts=counts, states=STATES)

    @panel.route("/messages/update", "messages", methods=("POST",))
    def message_update():
        row = db("SELECT id, email, name, subject FROM contact_messages WHERE id = %s",
                 (request.form.get("id", type=int),), "one")
        if not row:
            abort(404)
        box = request.form.get("box", "report")
        status = request.form.get("status")
        reply = request.form.get("reply", "").strip()
        if status in STATES:
            db("UPDATE contact_messages SET status = %s WHERE id = %s", (status, row["id"]))
        if reply:
            db("UPDATE contact_messages SET reply = %s, replied_at = %s WHERE id = %s",
               (reply[:5000], store.now(), row["id"]))
            scheduler.queue_email(db, row["email"], f"Re: {row['subject']} (FLW-{row['id']:05d})", reply[:5000])
            scheduler.send_queued(db, 1)
        panel.audit("mensagem tratada", f"FLW-{row['id']:05d} {status}")
        return panel.done("messages", "Resposta enviada." if reply else "Estado guardado.", box=box)

    @panel.route("/notifications", "comms")
    def notifications():
        rows = db("SELECT n.*, u.email, (SELECT COUNT(*) FROM notification_reads r WHERE r.notification_id = n.id) "
                  "AS reads_count FROM notifications n LEFT JOIN users u ON u.app_id = n.user_id "
                  "ORDER BY n.id DESC LIMIT 100", (), "all")
        return panel.page("notifications", "notifications", rows=rows, rules=store.get(db, "automations"),
                          now=store.now())

    def recipient(audience, email):
        """Devolve (app_id, erro) para um destinatário único."""
        if audience != "user":
            return None, None
        row = db("SELECT app_id FROM users WHERE email = %s", (email,), "one")
        return (row["app_id"], None) if row else (None, "Não há conta com esse email.")

    @panel.route("/notifications/create", "comms", methods=("POST",))
    def notification_create():
        form = request.form
        title, body = form.get("title", "").strip(), form.get("body", "").strip()
        audience, kind = form.get("audience"), form.get("kind", "info")
        if not title or not body or audience not in ("all", "free", "paid", "user") \
                or kind not in ("info", "success", "warning"):
            return panel.done("notifications", "Preenche o título, o texto e os destinatários.", "error")
        user_id, problem = recipient(audience, form.get("email", "").strip().lower())
        if problem:
            return panel.done("notifications", problem, "error")
        try:
            send_at = store.from_local(form["send_at"]) if form.get("send_at") else None
        except ValueError:
            return panel.done("notifications", "Data de envio inválida.", "error")
        scheduler.notify(db, title, body, audience, user_id, send_at, kind, form.get("by_email") == "1",
                         created_by=g.admin["email"])
        panel.audit("notificação criada", title)
        return panel.done("notifications", "Notificação agendada." if send_at and send_at > store.now()
                          else "Notificação publicada.")

    @panel.route("/notifications/cancel", "comms", methods=("POST",))
    def notification_cancel():
        db("UPDATE notifications SET cancelled = 1 WHERE id = %s", (request.form.get("id", type=int),))
        panel.audit("notificação retirada", request.form.get("id"))
        return panel.done("notifications", "Notificação retirada da app.")

    @panel.route("/notifications/automations", "comms", methods=("POST",))
    def automations_save():
        rules = store.get(db, "automations")
        for name, rule in rules.items():
            rule["on"] = request.form.get(f"{name}:on") == "1"
            rule["title"] = request.form.get(f"{name}:title", "").strip()[:120] or rule["title"]
            rule["body"] = request.form.get(f"{name}:body", "").strip()[:1000] or rule["body"]
            if "days" in rule:
                rule["days"] = max(1, min(365, request.form.get(f"{name}:days", rule["days"], type=int)))
        store.put(db, "automations", rules)
        panel.audit("automatismos alterados")
        return panel.done("notifications", "Notificações automáticas guardadas.")

    @panel.route("/emails", "comms")
    def emails():
        return panel.page(
            "emails", "emails", configured=mailer.configured(),
            waiting=db("SELECT COUNT(*) AS n FROM email_outbox WHERE sent_at IS NULL", (), "one")["n"],
            rows=db("SELECT to_email, subject, template, sent, created_at FROM mail_log ORDER BY id DESC LIMIT 100",
                    (), "all"))

    @panel.route("/emails/send", "comms", methods=("POST",))
    def email_send():
        form = request.form
        # Texto colado no Mac pode trazer o acento separado da letra; a base troca-o por "?".
        subject, body = (unicodedata.normalize("NFC", form.get(k, "").strip()) for k in ("subject", "body"))
        audience = form.get("audience")
        if not subject or not body or audience not in ("all", "free", "paid", "user"):
            return panel.done("emails", "Preenche o assunto, o texto e os destinatários.", "error")
        if audience == "user":  # pode ser qualquer endereço
            targets = [form.get("email", "").strip().lower()]
            if "@" not in targets[0]:
                return panel.done("emails", "Indica o email do destinatário.", "error")
        else:
            targets = scheduler.audience_emails(db, audience)
        for email in targets:
            row = db("SELECT name FROM users WHERE email = %s", (email,), "one")
            name = (row or {}).get("name", "").strip()
            scheduler.queue_email(db, email, personalise(subject, name), personalise(body, name))
        sent = scheduler.send_queued(db, 5)  # o resto segue pelo agendador
        panel.audit("email enviado", f"{subject} ({len(targets)})")
        left = len(targets) - sent
        return panel.done("emails", f"{sent} enviados; {left} em fila." if left > 0 else f"{sent} enviado(s).")

    @panel.route("/emails/flush", "comms", methods=("POST",))
    def email_flush():
        return panel.done("emails", f"{scheduler.send_queued(db)} email(s) enviados.")
