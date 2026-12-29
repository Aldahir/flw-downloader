"""Trabalhos periódicos: notificações, emails em fila, automatismos, cópias de segurança e limpeza.

No cPanel, em Cron Jobs, de 5 em 5 minutos:
    cd ~/flw-server && ~/virtualenv/flw-server/3.11/bin/python scheduler.py
Sem cron, corre também em segundo plano enquanto houver pedidos (menos pontual).
"""
import gzip
import os
import shutil
import tarfile
import tempfile
from datetime import timedelta
from pathlib import Path

import billing
import mailer
import store

HERE = Path(__file__).resolve().parent
BACKUP_DIR = Path(os.getenv("BACKUP_DIR") or HERE / "backups")
UPLOADS_DIR = HERE / "uploads"
EMAILS_PER_RUN = 30


def queue_email(db_run, to, subject, body):
    db_run("INSERT INTO email_outbox (to_email, subject, body, created_at) VALUES (%s, %s, %s, %s)",
           (to, subject[:200], body, store.now()))


def audience_emails(db_run, audience, user_id=None):
    """Emails das contas ativas a que um aviso se destina."""
    paid = ("EXISTS (SELECT 1 FROM subscriptions s WHERE s.user_id = u.id AND s.status = 'active' "
            "AND s.plan <> 'free' AND (s.renews_at IS NULL OR s.renews_at > UTC_TIMESTAMP()))")
    where, params = "u.status = 'active'", []
    if audience == "user":
        where += " AND u.app_id = %s"
        params.append(user_id)
    elif audience == "paid":
        where += f" AND {paid}"
    elif audience == "free":
        where += f" AND NOT {paid}"
    if audience != "user":  # quem pediu para sair não recebe envios em massa
        where += " AND u.email NOT IN (SELECT email FROM email_optout)"
    return [r["email"] for r in db_run(f"SELECT u.email FROM users u WHERE {where}", params, "all")]


def notify(db_run, title, body, audience="all", user_id=None, send_at=None, kind="info", by_email=False,
           dedupe=None, created_by="sistema"):
    """Cria um aviso. Com `dedupe`, o mesmo aviso automático não se repete."""
    store.ensure(db_run)
    return db_run(
        "INSERT IGNORE INTO notifications (title, body, kind, audience, user_id, send_at, by_email, dedupe, "
        "created_by, created_at) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s)",
        (title[:120], body[:1000], kind, audience, user_id, send_at or store.now(), int(by_email), dedupe,
         created_by, store.now()))


def _automations(db_run):
    rules = store.get(db_run, "automations")
    rule = rules["plan_expiring"]
    if rule["on"]:
        for row in db_run(
                "SELECT u.app_id, s.id FROM subscriptions s JOIN users u ON u.id = s.user_id "
                "WHERE s.status = 'active' AND s.plan <> 'free' AND s.renews_at > UTC_TIMESTAMP() "
                "AND s.renews_at <= UTC_TIMESTAMP() + INTERVAL %s DAY", (int(rule["days"]),), "all"):
            notify(db_run, rule["title"], rule["body"], "user", row["app_id"], kind="warning",
                   dedupe=f"plan:{row['id']}")
    rule = rules["inactive"]
    if rule["on"]:
        month = store.now().strftime("%Y%m")
        for row in db_run(
                "SELECT u.app_id FROM users u WHERE u.status = 'active' AND u.created_at < NOW() - INTERVAL %s DAY "
                "AND NOT EXISTS (SELECT 1 FROM app_api_keys k WHERE k.user_id = u.app_id "
                "AND k.last_used_at > NOW() - INTERVAL %s DAY) LIMIT 500",
                (int(rule["days"]),) * 2, "all"):
            notify(db_run, rule["title"], rule["body"], "user", row["app_id"],
                   dedupe=f"idle:{row['app_id']}:{month}")


def _queue_notification_emails(db_run):
    for note in db_run("SELECT id, title, body, audience, user_id FROM notifications WHERE by_email = 1 "
                       "AND emailed_at IS NULL AND cancelled = 0 AND send_at <= %s", (store.now(),), "all"):
        # Marca antes de enfileirar: dois processos não enviam o mesmo aviso duas vezes.
        if db_run("UPDATE notifications SET emailed_at = %s WHERE id = %s AND emailed_at IS NULL",
                  (store.now(), note["id"])):
            for email in audience_emails(db_run, note["audience"], note["user_id"]):
                queue_email(db_run, email, note["title"], note["body"])


def send_queued(db_run, limit=EMAILS_PER_RUN):
    sent = 0
    for row in db_run("SELECT id, to_email, subject, body FROM email_outbox WHERE sent_at IS NULL "
                      "ORDER BY id LIMIT %s", (limit,), "all"):
        if db_run("UPDATE email_outbox SET sent_at = %s WHERE id = %s AND sent_at IS NULL", (store.now(), row["id"])):
            mailer.send(db_run, row["to_email"], "admin_message",
                        {"subject": row["subject"], "body": row["body"],
                         "unsubscribe_email": row["to_email"]}, wait=True)
            sent += 1
    return sent


def _dump_sql(connect, out):
    """Cópia completa da base em SQL, sem depender do programa mysqldump."""
    conn = connect()
    try:
        with conn.cursor() as cur:
            out.write("SET NAMES utf8mb4;\nSET FOREIGN_KEY_CHECKS=0;\n")
            cur.execute("SHOW FULL TABLES WHERE Table_type = 'BASE TABLE'")
            tables = [next(iter(row.values())) for row in cur.fetchall()]
            for table in tables:
                cur.execute(f"SHOW CREATE TABLE `{table}`")
                out.write(f"DROP TABLE IF EXISTS `{table}`;\n{cur.fetchone()['Create Table']};\n")
                cur.execute(f"SHOW COLUMNS FROM `{table}`")
                # As colunas calculadas não aceitam valores ao restaurar.
                columns = [c["Field"] for c in cur.fetchall()
                           if not any(g in c["Extra"] for g in ("VIRTUAL GENERATED", "STORED GENERATED"))]
                names = ", ".join(f"`{c}`" for c in columns)
                cur.execute(f"SELECT {names} FROM `{table}`")
                while rows := cur.fetchmany(200):
                    values = ",\n".join("(" + ", ".join(conn.escape(row[c]) for c in columns) + ")" for row in rows)
                    out.write(f"INSERT INTO `{table}` ({names}) VALUES\n{values};\n")
            out.write("SET FOREIGN_KEY_CHECKS=1;\n")
    finally:
        conn.close()


def backup(db_run, connect, include_uploads=True):
    """Cria um .tar.gz com a base (e os ficheiros enviados) fora das pastas públicas."""
    BACKUP_DIR.mkdir(parents=True, exist_ok=True)
    os.chmod(BACKUP_DIR, 0o700)
    name = f"flw-{store.to_local(store.now()):%Y%m%d-%H%M%S}.tar.gz"
    target = BACKUP_DIR / name
    with tempfile.TemporaryDirectory(dir=BACKUP_DIR) as tmp:
        sql = Path(tmp) / "base.sql.gz"
        with gzip.open(sql, "wt", encoding="utf-8") as out:
            _dump_sql(connect, out)
        partial = Path(tmp) / name
        with tarfile.open(partial, "w:gz") as archive:
            archive.add(sql, "base.sql.gz")
            if include_uploads and UPLOADS_DIR.is_dir():
                archive.add(UPLOADS_DIR, "uploads")
        os.chmod(partial, 0o600)
        partial.replace(target)
    keep = max(1, int(store.get(db_run, "backup")["keep"]))
    for old in sorted(BACKUP_DIR.glob("flw-*.tar.gz"), reverse=True)[keep:]:
        old.unlink(missing_ok=True)
    return name


def backup_due(config, local_now):
    """Só depois da hora marcada, e uma vez por dia ou por semana."""
    if config["frequency"] not in ("daily", "weekly") or local_now.hour < int(config["hour"]):
        return False
    today = local_now.date()
    if not config["last_run"]:
        return True
    last = type(today).fromisoformat(config["last_run"])
    return today - last >= timedelta(days=1 if config["frequency"] == "daily" else 7)


def _scheduled_backup(db_run, connect):
    config = store.get(db_run, "backup")
    local = store.to_local(store.now())
    if not backup_due(config, local):
        return None
    store.put(db_run, "backup", {**config, "last_run": local.date().isoformat()})
    return backup(db_run, connect, config["include_uploads"])


def _cleanup(db_run):
    db_run("DELETE FROM admin_sessions WHERE created_at < %s", (store.now() - timedelta(days=30),))
    db_run("DELETE FROM usage_days WHERE day < %s", (store.now().date() - timedelta(days=120),))
    db_run("DELETE FROM email_outbox WHERE sent_at < %s", (store.now() - timedelta(days=30),))


def run(db_run, connect):
    """Uma passagem. Um bloqueio na base impede duas ao mesmo tempo."""
    store.ensure(db_run)
    billing.load(db_run)
    lock = connect()
    try:
        with lock.cursor() as cur:
            cur.execute("SELECT GET_LOCK(CONCAT('flw_scheduler_', DATABASE()), 0) AS ok")
            if not cur.fetchone()["ok"]:
                return None
        _automations(db_run)
        _queue_notification_emails(db_run)
        result = {"emails": send_queued(db_run), "backup": _scheduled_backup(db_run, connect)}
        _cleanup(db_run)
        return result
    finally:
        lock.close()  # fechar a ligação liberta o bloqueio


def free_space_mb():
    return shutil.disk_usage(HERE).free // 1048576


if __name__ == "__main__":
    os.environ.setdefault("FLW_WORKER", "1")  # não repetir o arranque do servidor web
    import app as api

    print(run(api._db_run, api.get_db))
