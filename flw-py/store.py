"""Tabelas e definições partilhadas pela administração, pela API da app e pelo agendador.

As definições ficam em `app_settings` (uma linha JSON por chave) para valerem em todos os
processos do servidor sem editar o .env.
"""
import copy
import json
import time
from datetime import datetime, timedelta, timezone

CACHE_SECONDS = 15
_cache = {}
_ready = set()

DEFAULTS = {
    "security": {
        "idle_minutes": 480, "max_hours": 12, "max_failures": 5, "lock_minutes": 15, "staff_password_min": 12,
        "allowed_ips": "", "app_login_failures": 8, "app_register_per_hour": 10,
        "allow_registrations": True, "maintenance": False, "ask_security_questions": True,
    },
    "reward": {"enabled": True, "amount_kz": 2000, "goal": 10},
    "ads": {"enabled": True, "hide_for_paid": True},
    # Identificadores públicos do Google (AdSense no site, AdMob na app); vazios = desligado.
    "google_ads": {"enabled": False, "adsense_client": "", "slot_top": "", "slot_footer": "", "admob_banner": ""},
    "automations": {
        "welcome": {"on": True, "title": "Bem-vindo ao FLW Downloader",
                    "body": "Cola um link no início para fazeres o teu primeiro download."},
        "plan_expiring": {"on": True, "days": 3, "title": "O teu plano está a terminar",
                          "body": "Renova para continuares sem limite diário."},
        "inactive": {"on": False, "days": 14, "title": "Sentimos a tua falta",
                     "body": "Há novidades à tua espera na app."},
    },
    "backup": {"frequency": "daily", "hour": 3, "keep": 7, "include_uploads": True, "last_run": ""},
    "site": {
        "brand": "FLW Media API",
        "title": "Documentação da API — Mídia & QR Code",
        "heading": "Documentação Técnica — API de Transferência de Mídia & QR Code",
        "footer": "Mídia e vectores sob controlo, sem excessos.",
        "announcement": "",
        "logo": "",
        "styles": "",
        "scripts": "",
        "hidden_sections": [],
    },
    "about": {
        "owner": "Aldair Cajicua",
        "description": "## A app\nO FLW Downloader transfere vídeos e músicas a partir de uma ligação e cria "
                       "e lê códigos QR, tudo no mesmo sítio.\n\n## Vantagens\n- Escolhes vídeo ou áudio e a "
                       "qualidade\n- Playlists inteiras\n- Leitor de música e vídeo incluído\n- Conversão para "
                       "MP3 no telemóvel\n- Gerar e ler códigos QR",
    },
    "roles": {
        "admin": ["dashboard", "users", "payments", "plans", "messages", "comms", "ads", "blocking",
                  "insights", "site", "backups", "system"],
        "finance": ["dashboard", "payments", "plans"],
        "support": ["dashboard", "users", "messages", "comms"],
        "editor": ["dashboard", "site", "ads"],
    },
}

TABLES = [
    """CREATE TABLE IF NOT EXISTS app_settings (
        k VARCHAR(80) NOT NULL PRIMARY KEY, v MEDIUMTEXT NOT NULL)""",
    """CREATE TABLE IF NOT EXISTS admin_users (
        id INT AUTO_INCREMENT PRIMARY KEY,
        email VARCHAR(160) NOT NULL UNIQUE, name VARCHAR(120) NOT NULL, role VARCHAR(20) NOT NULL,
        password_hash VARCHAR(255) NOT NULL, active TINYINT(1) NOT NULL DEFAULT 1,
        created_at DATETIME NOT NULL, last_login_at DATETIME NULL)""",
    """CREATE TABLE IF NOT EXISTS admin_sessions (
        id CHAR(64) NOT NULL PRIMARY KEY, admin_id INT NOT NULL, ip CHAR(64) NOT NULL,
        agent VARCHAR(200) NOT NULL, csrf CHAR(32) NOT NULL, verified_user INT NULL, verified_at DATETIME NULL,
        created_at DATETIME NOT NULL, last_seen DATETIME NOT NULL, revoked TINYINT(1) NOT NULL DEFAULT 0)""",
    """CREATE TABLE IF NOT EXISTS admin_failures (
        ip CHAR(64) NOT NULL, at DATETIME NOT NULL, INDEX (at))""",
    """CREATE TABLE IF NOT EXISTS audit_log (
        id BIGINT AUTO_INCREMENT PRIMARY KEY, actor VARCHAR(160) NOT NULL, action VARCHAR(60) NOT NULL,
        detail VARCHAR(500) NOT NULL DEFAULT '', at DATETIME NOT NULL, INDEX (at))""",
    """CREATE TABLE IF NOT EXISTS user_questions (
        user_id INT NOT NULL PRIMARY KEY, q1 INT NOT NULL, q2 INT NOT NULL, q3 INT NOT NULL,
        salt CHAR(32) NOT NULL, h1 CHAR(128) NOT NULL, h2 CHAR(128) NOT NULL, h3 CHAR(128) NOT NULL,
        updated_at DATETIME NOT NULL)""",
    """CREATE TABLE IF NOT EXISTS notifications (
        id INT AUTO_INCREMENT PRIMARY KEY, title VARCHAR(120) NOT NULL, body VARCHAR(1000) NOT NULL,
        kind VARCHAR(10) NOT NULL DEFAULT 'info', audience VARCHAR(10) NOT NULL DEFAULT 'all',
        user_id INT NULL, send_at DATETIME NOT NULL, by_email TINYINT(1) NOT NULL DEFAULT 0,
        emailed_at DATETIME NULL, cancelled TINYINT(1) NOT NULL DEFAULT 0, dedupe VARCHAR(80) NULL UNIQUE,
        created_by VARCHAR(160) NOT NULL DEFAULT 'sistema', created_at DATETIME NOT NULL,
        INDEX (send_at), INDEX (user_id))""",
    """CREATE TABLE IF NOT EXISTS notification_reads (
        notification_id INT NOT NULL, user_id INT NOT NULL, PRIMARY KEY (notification_id, user_id))""",
    """CREATE TABLE IF NOT EXISTS email_optout (
        email VARCHAR(200) NOT NULL PRIMARY KEY, at DATETIME NOT NULL)""",
    """CREATE TABLE IF NOT EXISTS email_outbox (
        id BIGINT AUTO_INCREMENT PRIMARY KEY, to_email VARCHAR(200) NOT NULL, subject VARCHAR(200) NOT NULL,
        body TEXT NOT NULL, created_at DATETIME NOT NULL, sent_at DATETIME NULL, INDEX (sent_at))""",
    """CREATE TABLE IF NOT EXISTS ads (
        id INT AUTO_INCREMENT PRIMARY KEY, title VARCHAR(120) NOT NULL, placement VARCHAR(30) NOT NULL,
        image_url VARCHAR(500) NOT NULL DEFAULT '', link_url VARCHAR(500) NOT NULL DEFAULT '',
        active TINYINT(1) NOT NULL DEFAULT 1, starts_on DATE NULL, ends_on DATE NULL,
        impressions INT NOT NULL DEFAULT 0, clicks INT NOT NULL DEFAULT 0, created_at DATETIME NOT NULL)""",
    """CREATE TABLE IF NOT EXISTS blocked_rules (
        id INT AUTO_INCREMENT PRIMARY KEY, kind VARCHAR(10) NOT NULL, value VARCHAR(300) NOT NULL,
        reason VARCHAR(200) NOT NULL DEFAULT '', active TINYINT(1) NOT NULL DEFAULT 1,
        hits INT NOT NULL DEFAULT 0, created_at DATETIME NOT NULL)""",
    # Contadores agregados: não guardam quem fez o quê.
    """CREATE TABLE IF NOT EXISTS usage_events (
        day DATE NOT NULL, platform VARCHAR(10) NOT NULL, event VARCHAR(30) NOT NULL,
        value VARCHAR(40) NOT NULL DEFAULT '', total INT NOT NULL DEFAULT 0,
        PRIMARY KEY (day, platform, event, value))""",
    # Uma linha por pessoa e dia, com o identificador baralhado, só para contar utilizadores ativos.
    """CREATE TABLE IF NOT EXISTS usage_days (
        day DATE NOT NULL, user_hash CHAR(32) NOT NULL, platform VARCHAR(10) NOT NULL,
        PRIMARY KEY (day, user_hash, platform))""",
    """CREATE TABLE IF NOT EXISTS site_pages (
        slug VARCHAR(60) NOT NULL PRIMARY KEY, title VARCHAR(160) NOT NULL, body MEDIUMTEXT NOT NULL,
        published TINYINT(1) NOT NULL DEFAULT 1, updated_at DATETIME NOT NULL)""",
    """CREATE TABLE IF NOT EXISTS app_releases (
        id INT AUTO_INCREMENT PRIMARY KEY, version VARCHAR(20) NOT NULL UNIQUE, build INT NOT NULL UNIQUE,
        notes MEDIUMTEXT NOT NULL, published TINYINT(1) NOT NULL DEFAULT 0, released_at DATETIME NOT NULL,
        arm64_file VARCHAR(120) NULL, arm64_sha256 CHAR(64) NULL, arm64_size BIGINT NULL,
        arm32_file VARCHAR(120) NULL, arm32_sha256 CHAR(64) NULL, arm32_size BIGINT NULL)""",
    """CREATE TABLE IF NOT EXISTS site_menu (
        id INT AUTO_INCREMENT PRIMARY KEY, location VARCHAR(10) NOT NULL, label VARCHAR(80) NOT NULL,
        url VARCHAR(500) NOT NULL, position INT NOT NULL DEFAULT 0)""",
]

# Colunas acrescentadas a tabelas que já existiam.
COLUMNS = [
    ("contact_messages", "status", "VARCHAR(12) NOT NULL DEFAULT 'new'"),
    ("contact_messages", "reply", "TEXT NULL"),
    ("contact_messages", "replied_at", "DATETIME NULL"),
    ("users", "blocked_reason", "VARCHAR(200) NOT NULL DEFAULT ''"),
    ("ads", "format", "VARCHAR(20) NOT NULL DEFAULT ''"),
]


def now():
    """UTC sem fuso, como o MySQL o guarda."""
    return datetime.now(timezone.utc).replace(tzinfo=None, microsecond=0)


def to_local(value):
    """UTC -> hora de Luanda (UTC+1)."""
    return value + timedelta(hours=1) if value else None


def from_local(text):
    """'2026-12-28T14:30' em Luanda -> UTC. Levanta ValueError se não for uma data."""
    return datetime.fromisoformat(text) - timedelta(hours=1)


def ensure(db_run):
    """Cria o que faltar, uma vez por processo e por base."""
    key = db_run("SELECT DATABASE() AS d", (), "one")["d"]
    if key in _ready:
        return
    for sql in TABLES:
        db_run(sql)
    for table, column, definition in COLUMNS:
        found = db_run("SELECT COUNT(*) AS n FROM information_schema.columns WHERE table_schema = DATABASE() "
                       "AND table_name = %s AND column_name = %s", (table, column), "one")["n"]
        if not found and db_run("SELECT COUNT(*) AS n FROM information_schema.tables WHERE table_schema = DATABASE() "
                                "AND table_name = %s", (table,), "one")["n"]:
            try:
                db_run(f"ALTER TABLE `{table}` ADD COLUMN `{column}` {definition}")
            except Exception as error:  # outro processo acabou de a criar
                if getattr(error, "args", [None])[0] != 1060:
                    raise
    _ready.add(key)


def get(db_run, key):
    """Definição guardada, completada com os valores por omissão."""
    cached = _cache.get(key)
    if not cached or time.monotonic() - cached[0] > CACHE_SECONDS:
        ensure(db_run)
        row = db_run("SELECT v FROM app_settings WHERE k = %s", (key,), "one")
        cached = (time.monotonic(), json.loads(row["v"]) if row else None)
        _cache[key] = cached
    saved, default = cached[1], copy.deepcopy(DEFAULTS.get(key))
    if saved is None:
        return default
    if isinstance(default, dict) and isinstance(saved, dict) and key != "roles":
        default.update(saved)
        return default
    return copy.deepcopy(saved)


def put(db_run, key, value):
    ensure(db_run)
    db_run("INSERT INTO app_settings (k, v) VALUES (%s, %s) ON DUPLICATE KEY UPDATE v = VALUES(v)",
           (key, json.dumps(value, ensure_ascii=False)))
    _cache.pop(key, None)
