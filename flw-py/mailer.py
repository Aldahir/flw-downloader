"""Todos os emails passam por aqui, como no server/mailer.js da app web.

Cada mensagem fica registada em `mail_log`. Só é enviada de facto com SMTP_URL definido no .env
(ex.: smtps://utilizador:palavra-passe@smtp.exemplo.com:465; a palavra-passe pode ir antes em MAIL_PWD). Sem SMTP, o texto completo vai para
logs/emails.log, para quem tem acesso a este computador poder ler o código de reposição.
"""
import urllib.request
import re
import json
import logging
import os
import smtplib
import ssl
import threading
from datetime import datetime
from email.message import EmailMessage
from pathlib import Path
from urllib.parse import unquote, urlparse

from email_templates import render

OUTBOX = Path(__file__).parent / "logs" / "emails.log"

def configured() -> bool:
    return bool(os.getenv("SMTP_URL"))


def _deliver(to, subject, text, page):
    url = urlparse(os.environ["SMTP_URL"])
    secure = url.scheme == "smtps"
    msg = EmailMessage()
    msg["From"] = os.getenv("MAIL_FROM") or "FLW Downloader <no-reply@flw.local>"
    msg["To"] = to
    msg["Subject"] = subject
    msg.set_content(text)
    msg.add_alternative(page, subtype="html")
    context = ssl.create_default_context()
    if secure:
        server = smtplib.SMTP_SSL(url.hostname, url.port or 465, timeout=20, context=context)
    else:
        server = smtplib.SMTP(url.hostname, url.port or 587, timeout=20)
    with server:
        if not secure:
            server.starttls(context=context)  # nunca envia a palavra-passe sem cifra
        if url.username:
            # MAIL_PWD (opcional) vale mais do que a do SMTP_URL e não precisa de símbolos codificados.
            server.login(unquote(url.username), os.getenv("MAIL_PWD") or unquote(url.password or ""))
        server.send_message(msg)


def send(db_run, to, template, data=None, wait=False):
    """Envia em segundo plano: o pedido HTTP não espera pelo servidor de email."""
    subject, text, page = render(template, data)

    def work():
        sent = 0
        try:
            if configured():
                _deliver(to, subject, text, page)
                sent = 1
            else:
                OUTBOX.parent.mkdir(exist_ok=True)
                with open(OUTBOX, "a", encoding="utf-8") as f:
                    f.write(f"--- {datetime.now():%Y-%m-%d %H:%M:%S} para {to}\n{subject}\n{text}\n")
                os.chmod(OUTBOX, 0o600)
        except Exception:
            logging.exception("Falhou o envio de email (%s)", template)
        try:
            db_run("INSERT INTO mail_log (to_email, template, subject, sent) VALUES (%s, %s, %s, %s)",
                   (to, template, subject, sent))
        except Exception:
            logging.exception("Não foi possível registar o email em mail_log")

    thread = threading.Thread(target=work, daemon=True)
    thread.start()
    # Comandos de terminal: não sair antes de o email seguir. No cPanel, uma tarefa em segundo
    # plano pode ficar parada depois de o pedido responder, por isso o envio termina primeiro.
    if wait or os.getenv("FLW_MULTIPROCESS") == "1":
        thread.join(None if wait else 45)


# --- SMS (mesmas variáveis que server/sms.js na web) ---
def sms_configured() -> bool:
    url = urlparse(os.getenv("SMS_API_URL", ""))
    return url.scheme == "https" or url.hostname in ("127.0.0.1", "localhost")


def send_sms(phone, text):
    """Envia em segundo plano por um serviço HTTP que aceita JSON."""
    to = re.sub(r"[\s().-]", "", phone or "")
    if re.fullmatch(r"9\d{8}", to):
        to = "+244" + to
    if not sms_configured() or not re.fullmatch(r"\+?\d{8,15}", to):
        return
    body = {os.getenv("SMS_FIELD_TO", "to"): to, os.getenv("SMS_FIELD_TEXT", "text"): text}
    if os.getenv("SMS_SENDER"):
        body[os.getenv("SMS_FIELD_FROM", "from")] = os.getenv("SMS_SENDER")
    headers = {"Content-Type": "application/json"}
    if os.getenv("SMS_API_KEY"):
        headers["Authorization"] = "Bearer " + os.getenv("SMS_API_KEY")

    def work():
        try:
            urllib.request.urlopen(urllib.request.Request(
                os.getenv("SMS_API_URL"), json.dumps(body).encode(), headers), timeout=10).close()
        except Exception as error:  # noqa: BLE001
            print("[sms]", error)

    threading.Thread(target=work, daemon=True).start()
