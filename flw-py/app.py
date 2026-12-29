import os
import hmac
import io
import re
import json
import time
import uuid
import socket
import sys
import subprocess
import secrets
import ipaddress
import shutil
import hashlib
import logging
import traceback
import threading
import unicodedata
from datetime import datetime, timedelta, timezone
from functools import lru_cache, wraps
from pathlib import Path
from urllib.parse import urlparse

from dotenv import load_dotenv
from flask import Flask, request, jsonify, render_template, send_file, g
from logging.handlers import RotatingFileHandler
from werkzeug.exceptions import HTTPException
from werkzeug.security import check_password_hash

import click
import jwt
import pymysql
import pymysql.cursors
import qrcode
import qrcode.image.svg
import yt_dlp
from yt_dlp.utils import DownloadError

import appapi
import billing
import mailer
import panel
import scheduler
import store
import workers
from panel import site

load_dotenv()

app = Flask(__name__)

# --- Configurações Base ---
BASE_DIR = Path(__file__).resolve().parent
DOWNLOAD_DIR = Path(os.getenv("DOWNLOAD_DIR", BASE_DIR / "downloads"))
DOWNLOAD_DIR.mkdir(parents=True, exist_ok=True)

JWT_SECRET = os.getenv("JWT_SECRET_KEY", "")
# Com um segredo conhecido ou curto, qualquer pessoa conseguia fabricar sessões.
if len(JWT_SECRET) < 16 or JWT_SECRET == "dev-secret-change-in-production":
    raise RuntimeError("Define JWT_SECRET_KEY no .env com pelo menos 16 caracteres aleatórios.")
JWT_ALGORITHM = "HS256"
TOKEN_TTL_DAYS = 365  # Chave válida por 1 ano

# MySQL
DB_CONFIG = {
    "host": os.getenv("DB_HOST", "127.0.0.1"),
    "port": int(os.getenv("DB_PORT", "3306")),
    "user": os.getenv("DB_USER", "root"),
    "password": os.getenv("DB_PASSWORD", ""),
    "database": os.getenv("DB_NAME", "flw_api"),
    "charset": "utf8mb4",
    "cursorclass": pymysql.cursors.DictCursor,
    "autocommit": True,
}


# yt-dlp (resolve caminho relativo à pasta do projecto e ignora ficheiros vazios)
def resolve_cookie_file():
    raw = (os.getenv("YTDLP_COOKIES") or "").strip()
    candidates = []
    if raw:
        p = Path(raw)
        if not p.is_absolute():
            p = BASE_DIR / p
        candidates.append(p)
    candidates.extend([
        BASE_DIR / "public" / "youtube-cookie.txt",
        BASE_DIR / "cookies.txt",
    ])
    for candidate in candidates:
        try:
            if candidate.is_file() and candidate.stat().st_size > 0:
                return candidate
        except OSError:
            continue
    return None


COOKIE_FILE = resolve_cookie_file()
FFMPEG_LOCATION = os.getenv("FFMPEG_LOCATION", "").strip() or None
JS_RUNTIME = os.getenv("YTDLP_JS_RUNTIME", "node").strip() or None


def _find_runtime(name):
    """Procura no PATH e no ambiente Python (onde o pip instala o deno)."""
    if not name:
        return None
    local = Path(sys.prefix) / "bin" / name
    return shutil.which(name) or (str(local) if local.is_file() else None)


if not _find_runtime(JS_RUNTIME) and _find_runtime("deno"):
    JS_RUNTIME = "deno"
JS_PATH = _find_runtime(JS_RUNTIME)

def own_ffmpeg(folder: Path):
    """A pasta, se o `ffmpeg` e o `ffprobe` dela arrancarem mesmo; senão o motivo, para o diagnóstico."""
    for name in ("ffmpeg", "ffprobe"):
        program = folder / name
        if not program.is_file():
            return None, f"falta {name}"
        try:
            done = subprocess.run([str(program), "-version"], stdin=subprocess.DEVNULL, capture_output=True, timeout=20)
        except (OSError, subprocess.SubprocessError) as error:
            return None, f"{name}: {getattr(error, 'strerror', None) or type(error).__name__}"
        if done.returncode != 0:
            return None, f"{name}: terminou com o código {done.returncode}"
    return str(folder), None


# A pasta `bin` ao lado da aplicação (a raiz da conta, no cPanel) só é usada se os programas funcionarem.
BIN_PROBLEM = None
if not FFMPEG_LOCATION:
    FFMPEG_LOCATION, BIN_PROBLEM = own_ffmpeg(BASE_DIR.parent / "bin")

# Alojamento sem FFmpeg nem Terminal: usa o que vem no pacote pip imageio-ffmpeg (sem ffprobe).
if not FFMPEG_LOCATION and not shutil.which("ffmpeg"):
    try:
        import imageio_ffmpeg
        FFMPEG_LOCATION = imageio_ffmpeg.get_ffmpeg_exe()
    except (ImportError, RuntimeError, OSError):
        pass
FORCE_GENERIC_EXTRACTOR = os.getenv("YTDLP_FORCE_GENERIC", "0").strip() == "1"
try:
    DOWNLOAD_TTL_HOURS = max(1, int(os.getenv("DOWNLOAD_TTL_HOURS", "24")))
except ValueError:
    DOWNLOAD_TTL_HOURS = 24

jobs = {}
jobs_lock = threading.Lock()
cancelled_jobs = set()  # ids cancelados pelo dono enquanto descarregam
# No cPanel os trabalhos correm em processos próprios (workers.py).
MULTIPROCESS = os.getenv("FLW_MULTIPROCESS") == "1"
IN_WORKER = os.getenv("FLW_WORKER") == "1"
ACTIVE_STATUSES = ("queued", "downloading", "processing")
ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")
ALLOW_PRIVATE_URLS = os.getenv("ALLOW_PRIVATE_URLS", "0") == "1"
LOGIN_MAX_FAILURES = 8
LOGIN_WINDOW_SECONDS = 15 * 60
NO_SALT, NO_HASH = "0" * 32, "0" * 128  # conta ainda só com o hash antigo da app
login_failures = {}  # (email, ip) -> instantes das tentativas falhadas

# --- Logging em ficheiro (rotação 2 MB, mantém últimos 3) ---
LOG_FILE = BASE_DIR / "app.log"
file_handler = RotatingFileHandler(LOG_FILE, maxBytes=2_000_000, backupCount=3, encoding="utf-8")
file_handler.setLevel(logging.ERROR)
file_handler.setFormatter(logging.Formatter(
    "[%(asctime)s] %(levelname)s em %(module)s:%(lineno)d — %(message)s"
))
app.logger.addHandler(file_handler)
app.logger.setLevel(logging.INFO)


# --- Helpers de Persistência de Tarefas (MySQL como fonte principal + fallback local) ---
def _job_meta_path(job_id: str) -> Path:
    return DOWNLOAD_DIR / job_id / "job.json"


def _is_safe_job_id(job_id: str) -> bool:
    return bool(job_id) and all(c.isalnum() or c in ("-", "_") for c in job_id) and len(job_id) <= 64


def _row_to_job(row: dict) -> dict:
    files = []
    raw_files = row.get("files_json")
    if raw_files:
        try:
            parsed = json.loads(raw_files)
            if isinstance(parsed, list):
                files = parsed
        except json.JSONDecodeError:
            files = []
    created = row.get("created_at")
    return {
        "id": row["id"],
        "user_id": row.get("user_id"),
        "url": row.get("url"),
        "title": row.get("title"),
        "format_id": row.get("format_id"),
        "status": row.get("status") or "queued",
        "percent": float(row.get("percent") or 0),
        "speed": row.get("speed") or "",
        "eta": row.get("eta") or "",
        "filename": row.get("filename"),
        "files": files,
        "file_path": row.get("file_path"),
        "folder": row.get("folder"),
        "error": row.get("error"),
        "created_at": created.isoformat() if hasattr(created, "isoformat") else created,
    }


def _upsert_job_db(snapshot: dict):
    conn = None
    try:
        conn = get_db()
        with conn.cursor() as cur:
            cur.execute(
                """
                INSERT INTO download_jobs (
                    id, user_id, url, title, format_id, status, percent,
                    speed, eta, filename, files_json, file_path, folder, error
                ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
                ON DUPLICATE KEY UPDATE
                    user_id = COALESCE(VALUES(user_id), user_id),
                    url = COALESCE(VALUES(url), url),
                    title = COALESCE(VALUES(title), title),
                    format_id = COALESCE(VALUES(format_id), format_id),
                    status = VALUES(status),
                    percent = VALUES(percent),
                    speed = VALUES(speed),
                    eta = VALUES(eta),
                    filename = COALESCE(VALUES(filename), filename),
                    files_json = VALUES(files_json),
                    file_path = COALESCE(VALUES(file_path), file_path),
                    folder = COALESCE(VALUES(folder), folder),
                    error = VALUES(error)
                """,
                (
                    snapshot.get("id"),
                    snapshot.get("user_id"),
                    snapshot.get("url"),
                    (snapshot.get("title") or None),
                    snapshot.get("format_id"),
                    snapshot.get("status") or "queued",
                    float(snapshot.get("percent") or 0),
                    (snapshot.get("speed") or "")[:64],
                    (snapshot.get("eta") or "")[:64],
                    snapshot.get("filename"),
                    json.dumps(snapshot.get("files") or [], ensure_ascii=False),
                    snapshot.get("file_path"),
                    snapshot.get("folder"),
                    snapshot.get("error"),
                ),
            )
    except Exception as e:
        app.logger.warning(f"Falha ao gravar job {snapshot.get('id')} no MySQL: {e}")
    finally:
        if conn:
            conn.close()


def is_cancelled(job_id: str) -> bool:
    # Cancelar apaga a pasta do trabalho; num processo separado é assim que se sabe.
    if IN_WORKER and not (DOWNLOAD_DIR / job_id / ".task").exists():
        cancelled_jobs.add(job_id)
    return job_id in cancelled_jobs


def save_job(job_id: str, updates: dict = None, initial: dict = None):
    if IN_WORKER and is_cancelled(job_id):
        return {}  # não voltar a criar um trabalho apagado
    with jobs_lock:
        if initial is not None:
            jobs[job_id] = dict(initial)
        elif job_id not in jobs:
            jobs[job_id] = {"id": job_id}
        if updates:
            jobs[job_id].update(updates)
        snapshot = dict(jobs[job_id])

    _upsert_job_db(snapshot)

    if _is_safe_job_id(job_id):
        try:
            job_folder = DOWNLOAD_DIR / job_id
            job_folder.mkdir(parents=True, exist_ok=True)
            meta_file = job_folder / "job.json"
            tmp_file = job_folder / "job.json.tmp"
            tmp_file.write_text(json.dumps(snapshot, ensure_ascii=False, indent=2), encoding="utf-8")
            tmp_file.replace(meta_file)
        except OSError as e:
            app.logger.warning(f"Não foi possível persistir estado local do job {job_id}: {e}")
    return snapshot


def load_job(job_id: str):
    if not _is_safe_job_id(job_id):
        return None

    # 1. Consulta primeiro a base de dados MySQL
    conn = None
    try:
        conn = get_db()
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM download_jobs WHERE id = %s", (job_id,))
            row = cur.fetchone()
            if row:
                data = _row_to_job(row)
                with jobs_lock:
                    jobs[job_id] = {**jobs.get(job_id, {}), **data}
                return dict(data)
    except Exception as e:
        app.logger.warning(f"Falha ao consultar job {job_id} no MySQL: {e}")
    finally:
        if conn:
            conn.close()

    # 2. Fallback: memória
    with jobs_lock:
        if job_id in jobs:
            return dict(jobs[job_id])

    # 3. Fallback: job.json em disco
    meta_file = _job_meta_path(job_id)
    if meta_file.is_file():
        try:
            data = json.loads(meta_file.read_text(encoding="utf-8"))
            if isinstance(data, dict) and data.get("id"):
                with jobs_lock:
                    jobs[job_id] = data
                return dict(data)
        except (OSError, json.JSONDecodeError) as e:
            app.logger.warning(f"Falha ao ler job.json de {job_id}: {e}")

    # 4. Reconstrói estado básico para pastas antigas em downloads/ sem job.json
    job_folder = DOWNLOAD_DIR / job_id
    if job_folder.is_dir():
        files = [f for f in job_folder.iterdir() if f.is_file() and f.name != "job.json" and not f.name.startswith(".")]
        if files:
            reconstructed = {
                "id": job_id,
                "status": "done",
                "percent": 100,
                "speed": "",
                "eta": "",
                "files": [f.name for f in files],
                "file_path": str(files[0]) if len(files) == 1 else None,
                "folder": str(job_folder),
                "error": None,
            }
            with jobs_lock:
                jobs[job_id] = reconstructed
            return dict(reconstructed)
    return None


def _job_mode(job: dict) -> str:
    names = job.get("files") or []
    audio = (".mp3", ".m4a", ".opus", ".ogg", ".aac", ".wav")
    if names:
        return "audio" if str(names[0]).lower().endswith(audio) else "video"
    return "audio" if str(job.get("format_id") or "").startswith("bestaudio") else "video"


def list_jobs_for_user(user_id):
    # 1. Lista directamente a partir da tabela download_jobs no MySQL
    conn = None
    try:
        conn = get_db()
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT * FROM download_jobs
                WHERE user_id = %s
                ORDER BY created_at DESC
                """,
                (user_id,),
            )
            rows = cur.fetchall()
        items = []
        for row in rows:
            job = _row_to_job(row)
            items.append({
                "id": job["id"],
                "status": job["status"],
                "percent": job["percent"],
                "url": job["url"],
                "title": job["title"],
                "format_id": job["format_id"],
                "files": job["files"],
                "filename": job["files"][0] if job["files"] else None,
                "mode": _job_mode(job),
                "error": job["error"],
                "created_at": job["created_at"],
            })
        return items
    except Exception as e:
        app.logger.warning(f"Falha ao listar jobs do MySQL (a usar fallback local): {e}")
    finally:
        if conn:
            conn.close()

    # 2. Fallback em disco/memória se MySQL estiver offline
    result = {}
    if DOWNLOAD_DIR.is_dir():
        for entry in DOWNLOAD_DIR.iterdir():
            if entry.is_dir() and _is_safe_job_id(entry.name):
                job = load_job(entry.name)
                if job:
                    result[job["id"]] = job

    with jobs_lock:
        for jid, jdata in jobs.items():
            result[jid] = dict(jdata)

    items = []
    for job in result.values():
        owner = job.get("user_id")
        if owner is None or str(owner) != str(user_id):
            continue
        items.append({
            "id": job.get("id"),
            "status": job.get("status"),
            "percent": job.get("percent", 0),
            "url": job.get("url"),
            "title": job.get("title"),
            "format_id": job.get("format_id"),
            "files": job.get("files", []),
            "filename": (job.get("files") or [None])[0],
            "mode": _job_mode(job),
            "error": job.get("error"),
            "created_at": job.get("created_at"),
        })

    items.sort(key=lambda x: x.get("created_at") or "", reverse=True)
    return items


def delete_job(job_id: str) -> bool:
    if not _is_safe_job_id(job_id):
        return False
    removed = False
    conn = None
    try:
        conn = get_db()
        with conn.cursor() as cur:
            affected = cur.execute("DELETE FROM download_jobs WHERE id = %s", (job_id,))
            if affected:
                removed = True
    except Exception as e:
        app.logger.warning(f"Falha ao apagar job {job_id} no MySQL: {e}")
    finally:
        if conn:
            conn.close()

    with jobs_lock:
        if job_id in jobs:
            del jobs[job_id]
            removed = True
    job_folder = DOWNLOAD_DIR / job_id
    if job_folder.is_dir():
        shutil.rmtree(job_folder, ignore_errors=True)
        removed = True
    return removed


def cleanup_old_downloads(max_age_hours: int = DOWNLOAD_TTL_HOURS, user_id=None) -> int:
    """Apaga os ficheiros antigos do servidor, mantendo o histórico (estado 'expired')."""
    removed_count = 0
    conn = None
    try:
        conn = get_db()
        with conn.cursor() as cur:
            sql = ("SELECT id, user_id, TIMESTAMPDIFF(MINUTE, updated_at, NOW()) AS age "
                   "FROM download_jobs WHERE status = 'done'")
            params = []
            if user_id is not None:
                sql += " AND user_id = %s"
                params.append(user_id)
            cur.execute(sql, params)
            plans = {}
            for row in cur.fetchall():
                uid = row["user_id"]
                if uid not in plans:
                    plans[uid] = billing.plan_of(_db_run, uid)
                limit = billing.RULES[plans[uid]]["ttl_minutes"]
                if user_id is not None:  # limpeza pedida pela própria conta
                    limit = min(limit, max_age_hours * 60)
                if row["age"] < limit:
                    continue
                shutil.rmtree(DOWNLOAD_DIR / row["id"], ignore_errors=True)
                cur.execute("UPDATE download_jobs SET status = 'expired' WHERE id = %s", (row["id"],))
                with jobs_lock:
                    jobs.pop(row["id"], None)
                removed_count += 1
    except Exception as e:
        app.logger.warning(f"Falha ao limpar jobs antigos no MySQL: {e}")
    finally:
        if conn:
            conn.close()

    # Pastas órfãs (só na limpeza global do arranque)
    if user_id is None and DOWNLOAD_DIR.is_dir():
        cutoff = time.time() - (max_age_hours * 3600)
        for entry in list(DOWNLOAD_DIR.iterdir()):
            if not entry.is_dir() or not _is_safe_job_id(entry.name):
                continue
            job = load_job(entry.name)
            if job and job.get("status") in (*ACTIVE_STATUSES, "done"):
                continue
            try:
                old = entry.stat().st_mtime < cutoff
            except OSError:
                continue
            if old:
                shutil.rmtree(entry, ignore_errors=True)
                removed_count += 1

    if removed_count:
        app.logger.info(f"Limpeza automática: {removed_count} pasta(s) removida(s).")
    return removed_count


# --- Helpers de Base de Dados ---
def get_db():
    return pymysql.connect(**DB_CONFIG)


def hash_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def is_valid_http_url(url: str) -> bool:
    """Só http(s) e, por omissão, só endereços públicos (evita acesso à rede interna)."""
    parsed = urlparse(url)
    if parsed.scheme not in ("http", "https") or not parsed.hostname:
        return False
    if ALLOW_PRIVATE_URLS:
        return True
    try:
        infos = socket.getaddrinfo(parsed.hostname, None)
    except (socket.gaierror, UnicodeError):
        return False
    return all(ipaddress.ip_address(i[4][0].split("%")[0]).is_global for i in infos)


def owned_job(job_id: str):
    """Devolve o job apenas se pertencer ao utilizador autenticado."""
    job = load_job(job_id)
    if not job or job.get("user_id") is None:
        return None
    if str(job["user_id"]) != str(g.current_user["id"]):
        return None
    return job


def ensure_database():
    """Cria a base de dados configurada, se ainda não existir."""
    name = DB_CONFIG["database"]
    if not re.fullmatch(r"[A-Za-z0-9_]+", name):
        raise ValueError("DB_NAME inválido.")
    conn = pymysql.connect(**{k: v for k, v in DB_CONFIG.items() if k != "database"})
    try:
        with conn.cursor() as cur:
            cur.execute("SHOW DATABASES LIKE %s", (name,))
            if not cur.fetchone():
                cur.execute(f"CREATE DATABASE `{name}` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci")
    finally:
        conn.close()


def init_db_and_demo_user():
    """Cria as tabelas (se não existirem) e garante um utilizador de exemplo."""
    conn = None
    try:
        ensure_database()
        conn = get_db()
        with conn.cursor() as cur:
            # Formato de contas da web: `id` (texto) identifica a conta em ambas; `app_id` é o número usado pela app.
            cur.execute(f"""
                CREATE TABLE IF NOT EXISTS users (
                    app_id INT AUTO_INCREMENT PRIMARY KEY,
                    id CHAR(12) NOT NULL UNIQUE,
                    name VARCHAR(120) NOT NULL,
                    email VARCHAR(160) NOT NULL UNIQUE,
                    salt CHAR(32) NOT NULL DEFAULT '{NO_SALT}',
                    hash CHAR(128) NOT NULL DEFAULT '{NO_HASH}',
                    password_hash VARCHAR(255) NOT NULL DEFAULT '',
                    status ENUM('active','deactivated','pending') NOT NULL DEFAULT 'active',
                    phone VARCHAR(30) NOT NULL DEFAULT '',
                    avatar_url VARCHAR(255) NULL,
                    app_avatar VARCHAR(255) NULL,
                    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
                )
            """)
            cur.execute("SHOW COLUMNS FROM users")
            missing = {"app_id", "id", "salt", "hash", "password_hash", "status", "app_avatar"} - {
                row["Field"] for row in cur.fetchall()}
            if missing:
                raise RuntimeError(
                    f"A tabela users de '{DB_CONFIG['database']}' está no formato antigo "
                    f"(faltam: {', '.join(sorted(missing))}). Converte-a com .db-backup/align.py.")
            cur.execute("""
                CREATE TABLE IF NOT EXISTS password_resets (
                    id CHAR(32) NOT NULL PRIMARY KEY,
                    user_id CHAR(12) NOT NULL,
                    code_hash CHAR(64) NOT NULL,
                    token_hash CHAR(64) NULL,
                    attempts INT NOT NULL DEFAULT 0,
                    expires_ms BIGINT NOT NULL,
                    INDEX (user_id), UNIQUE INDEX (token_hash), INDEX (expires_ms),
                    CONSTRAINT fk_reset_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
                )
            """)
            cur.execute("""
                CREATE TABLE IF NOT EXISTS register_attempts (
                    id BIGINT AUTO_INCREMENT PRIMARY KEY,
                    ip_hash CHAR(64) NOT NULL,
                    at_ms BIGINT NOT NULL,
                    INDEX (ip_hash, at_ms)
                )
            """)
            cur.execute("""
                CREATE TABLE IF NOT EXISTS mail_log (
                    id BIGINT AUTO_INCREMENT PRIMARY KEY,
                    to_email VARCHAR(200) NOT NULL,
                    template VARCHAR(60) NOT NULL,
                    subject VARCHAR(255) NOT NULL,
                    sent TINYINT(1) NOT NULL DEFAULT 0,
                    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
                )
            """)

            billing.ensure_tables(cur)

            cur.execute("""
                CREATE TABLE IF NOT EXISTS app_api_keys (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    user_id INT NOT NULL,
                    token_id VARCHAR(64) NOT NULL UNIQUE,
                    label VARCHAR(120) DEFAULT 'Chave Principal',
                    token_hash VARCHAR(255) NOT NULL,
                    expires_at DATETIME NOT NULL,
                    is_revoked TINYINT(1) NOT NULL DEFAULT 0,
                    last_used_at DATETIME NULL,
                    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
                    CONSTRAINT fk_api_keys_user FOREIGN KEY (user_id) REFERENCES users(app_id) ON DELETE CASCADE
                )
            """)
            cur.execute("""
                CREATE TABLE IF NOT EXISTS download_jobs (
                    id VARCHAR(64) PRIMARY KEY,
                    user_id INT NULL,
                    url TEXT NULL,
                    title VARCHAR(255) NULL,
                    format_id VARCHAR(120) NULL,
                    status VARCHAR(32) NOT NULL DEFAULT 'queued',
                    percent DOUBLE NOT NULL DEFAULT 0,
                    speed VARCHAR(64) NOT NULL DEFAULT '',
                    eta VARCHAR(64) NOT NULL DEFAULT '',
                    filename VARCHAR(255) NULL,
                    files_json TEXT NULL,
                    file_path VARCHAR(512) NULL,
                    folder VARCHAR(512) NULL,
                    error TEXT NULL,
                    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
                    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                    INDEX idx_download_jobs_user_created (user_id, created_at),
                    CONSTRAINT fk_download_jobs_user FOREIGN KEY (user_id) REFERENCES users(app_id) ON DELETE SET NULL
                )
            """)
            cur.execute("""
                CREATE TABLE IF NOT EXISTS contact_messages (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    user_id INT NOT NULL,
                    kind VARCHAR(32) NOT NULL,
                    name VARCHAR(120) NOT NULL,
                    email VARCHAR(160) NOT NULL,
                    subject VARCHAR(200) NOT NULL,
                    message TEXT NOT NULL,
                    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
                    CONSTRAINT fk_contact_user FOREIGN KEY (user_id) REFERENCES users(app_id) ON DELETE CASCADE
                )
            """)
            # Downloads interrompidos por um reinício do servidor nunca terminariam.
            # No cPanel (Passenger) há vários processos: um que arranca não pode dar por
            # perdidos os downloads que outro está a fazer, por isso só limpa os parados há horas.
            stale = " AND updated_at < NOW() - INTERVAL 6 HOUR" if os.getenv("FLW_MULTIPROCESS") == "1" else ""
            cur.execute(
                "UPDATE download_jobs SET status = 'error', error = 'Interrompido pelo reinício do servidor.' "
                "WHERE status IN ('queued', 'downloading', 'processing')" + stale
            )
            # Utilizador de exemplo (demo@api.local / demo123456): só em desenvolvimento, a pedido,
            # porque a palavra-passe é conhecida.
            if os.getenv("CREATE_DEMO_USER") == "1":
                cur.execute("SELECT app_id FROM users WHERE email = %s", ("demo@api.local",))
                if not cur.fetchone():
                    cur.execute(
                        "INSERT INTO users (id, name, email, salt, hash) VALUES (%s, %s, %s, %s, %s)",
                        (secrets.token_hex(6), "Utilizador Demo", "demo@api.local", *_new_password("demo123456")),
                    )
    except Exception as e:
        app.logger.error(f"Falha ao inicializar MySQL: {e}\n{traceback.format_exc()}")
    finally:
        if conn:
            conn.close()


def _web_hash(password: str, salt: str) -> str:
    """O mesmo scrypt da web (server/auth.js)."""
    return hashlib.scrypt(password.encode(), salt=salt.encode(), n=16384, r=8, p=1, dklen=64).hex()


def _new_password(password: str):
    salt = secrets.token_hex(16)
    return salt, _web_hash(password, salt)


def _password_ok(row, password: str) -> bool:
    # O hash da web manda: se ela mudar a palavra-passe, a antiga deixa de valer na app.
    if row["hash"] != NO_HASH:
        return hmac.compare_digest(_web_hash(password, row["salt"]), row["hash"])
    return bool(row["password_hash"]) and check_password_hash(row["password_hash"], password)


def _store_password(app_id, password: str):
    _db_run("UPDATE users SET salt = %s, hash = %s, password_hash = '' WHERE app_id = %s",
            (*_new_password(password), app_id))


def create_one_year_token(user_id: int, email: str, label: str = "Chave API (1 ano)"):
    """Gera um JWT válido por 365 dias e guarda o hash no MySQL."""
    now = datetime.now(timezone.utc)
    expires_at = now + timedelta(days=TOKEN_TTL_DAYS)
    jti = uuid.uuid4().hex

    payload = {
        "sub": str(user_id),
        "email": email,
        "jti": jti,
        "iat": int(now.timestamp()),
        "exp": int(expires_at.timestamp()),
    }
    token = jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGORITHM)
    expires_naive = expires_at.replace(tzinfo=None)

    conn = get_db()
    try:
        with conn.cursor() as cur:
            cur.execute(
                """
                INSERT INTO app_api_keys (user_id, token_id, label, token_hash, expires_at)
                VALUES (%s, %s, %s, %s, %s)
                """,
                (user_id, jti, label[:120], hash_token(token), expires_naive),
            )
    finally:
        conn.close()

    return token, jti, expires_at.isoformat()


# --- Decorator de Autenticação Bearer JWT ---
def require_jwt(f):
    @wraps(f)
    def decorated(*args, **kwargs):
        auth_header = request.headers.get("Authorization", "")
        token = None
        if auth_header.startswith("Bearer "):
            token = auth_header.split(" ", 1)[1].strip()
        # Permitir via query string apenas em /api/qrcode ou /api/file/<id>
        elif request.args.get("token") and (
            request.path in ("/api/qrcode",) or request.path.startswith("/api/file/")
        ):
            token = (request.args.get("token") or "").strip()

        if not token:
            return jsonify({"error": "Token Bearer ausente. Use o cabeçalho Authorization: Bearer <token>."}), 401

        try:
            payload = jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALGORITHM])
        except jwt.ExpiredSignatureError:
            return jsonify({"error": "Token expirado. Faça login novamente para gerar uma nova chave."}), 401
        except jwt.InvalidTokenError:
            return jsonify({"error": "Token JWT inválido."}), 401

        jti = payload.get("jti")
        user_id = payload.get("sub")

        conn = get_db()
        try:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT k.id, k.user_id, k.token_hash, k.expires_at, k.is_revoked, u.email, u.name, u.status
                    FROM app_api_keys k
                    JOIN users u ON u.app_id = k.user_id
                    WHERE k.token_id = %s AND k.user_id = %s
                    """,
                    (jti, user_id),
                )
                row = cur.fetchone()
                if not row:
                    return jsonify({"error": "Chave de API não encontrada no banco de dados."}), 401
                if row["is_revoked"] or row["status"] != "active":
                    return jsonify({"error": "Chave de API revogada ou utilizador inativo."}), 401
                if row["token_hash"] != hash_token(token):
                    return jsonify({"error": "Assinatura do token não corresponde ao registo."}), 401
                if row["expires_at"] < datetime.now(timezone.utc).replace(tzinfo=None):
                    return jsonify({"error": "Chave de API expirada."}), 401

                cur.execute("UPDATE app_api_keys SET last_used_at = NOW() WHERE id = %s", (row["id"],))
                g.current_user = {"id": row["user_id"], "email": row["email"], "name": row["name"], "jti": jti}
        finally:
            conn.close()

        return f(*args, **kwargs)

    return decorated


# --- Handlers Globais de Erro ---
@app.errorhandler(HTTPException)
def handle_http_exception(e):
    app.logger.warning(f"HTTP {e.code} em {request.path}: {e.description}")
    if request.path.startswith("/api/"):
        return jsonify({"error": e.description, "code": e.code}), e.code
    return e


@app.errorhandler(Exception)
def handle_unexpected_exception(e):
    error_trace = traceback.format_exc()
    app.logger.error(f"Exceção não tratada em {request.method} {request.path}\n{error_trace}")
    payload = {"error": "Ocorreu um erro interno no servidor.", "path": request.path}
    if os.getenv("FLASK_DEBUG", "0") == "1":
        payload["detail"] = str(e)
        payload["traceback"] = error_trace
    if request.path.startswith("/api/"):
        return jsonify(payload), 500
    return "<h1>Erro Interno</h1><p>O erro foi registado para análise.</p>", 500


# --- Helpers yt-dlp ---
def get_base_opts():
    opts = {
        "quiet": True,
        "no_warnings": True,
        "noprogress": True,  # a barra de progresso enchia o stderr.log
        "no_color": True,
    }
    if FORCE_GENERIC_EXTRACTOR:
        opts["force_generic_extractor"] = True

    cookie_file = resolve_cookie_file()
    if cookie_file:
        opts["cookiefile"] = str(cookie_file)
    if FFMPEG_LOCATION:
        opts["ffmpeg_location"] = FFMPEG_LOCATION
    if JS_RUNTIME:
        opts["js_runtimes"] = {JS_RUNTIME: {"path": JS_PATH} if JS_PATH else {}}
    return opts


# --- Rotas Públicas ---
def _site_data():
    try:
        return site.context(_db_run)
    except pymysql.err.MySQLError:  # as páginas continuam visíveis sem base
        return {"site": store.DEFAULTS["site"], "pages": [], "styles": [], "scripts": [],
                "sidebar_links": [], "footer_links": [], "ads": {}}


# Endereço público usado nas ligações de partilha (os dois domínios apontam para aqui).
app.jinja_env.globals["site_url"] = (os.getenv("SITE_URL") or "https://twoceansmining.ao").rstrip("/")
SHARE_DIR = Path(__file__).parent / "static" / "web" / "assets" / "share"


@app.route("/favicon.ico")
@app.route("/apple-touch-icon.png")
def site_icon():
    return send_file(SHARE_DIR / request.path.lstrip("/"), max_age=86400)


@app.route("/site.webmanifest")
def web_manifest():
    icons = [{"src": f"/static/web/assets/share/icone-{size}.png", "sizes": f"{size}x{size}", "type": "image/png",
              "purpose": "any maskable"} for size in (192, 512)]
    response = jsonify({"name": "FLW Downloader", "short_name": "FLW", "lang": "pt", "start_url": "/",
                        "display": "standalone", "background_color": "#eef0f5", "theme_color": "#2a2e37",
                        "description": "Baixa vídeos e áudio, converte para MP3 e cria códigos QR.", "icons": icons})
    response.mimetype = "application/manifest+json"
    return response


@app.route("/ads.txt")
def ads_txt():
    """O AdSense exige este ficheiro na raiz do site."""
    client = appapi.google_ads(_db_run)["adsense_client"]
    if not client:
        return "", 404
    return f"google.com, {client.removeprefix('ca-')}, DIRECT, f08c47fec0942fa0\n", 200, {"Content-Type": "text/plain"}


@app.route("/robots.txt")
def robots():
    lines = ["User-agent: *", "Disallow: /admin/", "Disallow: /api/",
             f"Sitemap: {app.jinja_env.globals['site_url']}/sitemap.xml"]
    return "\n".join(lines) + "\n", 200, {"Content-Type": "text/plain; charset=utf-8"}


@app.route("/sitemap.xml")
def sitemap():
    base = app.jinja_env.globals["site_url"]
    urls = "".join(f"<url><loc>{base}{path}</loc></url>"
                   for path in ("/", "/app", "/versoes", "/docs", "/p/termos", "/p/privacidade"))
    xml = f'<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">{urls}</urlset>'
    return xml, 200, {"Content-Type": "application/xml; charset=utf-8"}


@app.route("/")
@app.route("/app", endpoint="app_download")
def index():
    """A aplicação web: usa as mesmas rotas /api da app do telemóvel. `/app` abre a página de download."""
    data = _site_data()  # também atualiza os planos com o que a administração editou
    carousel, hide_for_paid, google = [], False, None
    try:
        billing.load(_db_run)
        # No site aparecem os anúncios do topo e todos os da app; barra lateral e rodapé têm lugar próprio.
        header = data["ads"].get("web_header")
        carousel = ([header] if header else []) + list(appapi.live_ads(_db_run, "", every=True) or [])
        hide_for_paid = store.get(_db_run, "ads")["hide_for_paid"]
        config = appapi.google_ads(_db_run)
        if config["adsense_client"]:
            google = {"client": config["adsense_client"], "top": config["slot_top"], "footer": config["slot_footer"]}
    except pymysql.err.MySQLError:
        pass
    return render_template("web.html", plans=billing.PLANS, carousel=carousel, hide_for_paid=hide_for_paid,
                           page="app" if request.path == "/app" else "", google=google, **data)


@app.route("/docs")
def api_docs():
    return render_template("index.html", **_site_data())


@lru_cache(maxsize=None)
def _runs(program, flag):
    """O programa existe e arranca neste servidor? (sem Terminal, é assim que se sabe)"""
    if not program:
        return False
    try:
        return subprocess.run([program, flag], stdin=subprocess.DEVNULL, capture_output=True, timeout=20).returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


# Tamanho máximo de um pedido (a foto vai até 2 MB e o comprovativo até 5 MB).
# Só a conversão recebe ficheiros grandes.
MAX_BODY_BYTES = 8 * 1024 * 1024


@app.before_request
def limit_body_size():
    large = {"/api/convert/mp3": MAX_CONVERT_BYTES, "/admin/releases/upload": panel.releases.MAX_UPLOAD}
    limit = large.get(request.path, MAX_BODY_BYTES)
    request.max_content_length = limit
    if (request.content_length or 0) > limit:
        return too_big(None)
    return None


@app.errorhandler(413)
def too_big(_error):
    return jsonify({"error": "O ficheiro ou pedido é demasiado grande.", "code": 413}), 413


# Campos que têm de ser texto: um número ou uma lista aqui rebentava com um erro 500.
TEXT_FIELDS = {"url", "email", "password", "name", "label", "kind", "subject", "message", "code", "token",
               "channel", "mode", "format_id", "format", "plan", "job_id", "current_password", "new_password"}


@app.before_request
def reject_malformed_json():
    if not request.path.startswith("/api/") or not request.is_json:
        return None
    data = request.get_json(silent=True)
    if data is None:
        return None
    if not isinstance(data, dict) or any(
            key in TEXT_FIELDS and value is not None and not isinstance(value, str) for key, value in data.items()):
        return jsonify({"error": "Pedido mal formado."}), 400
    return None


@app.route("/api/health", methods=["GET"])
def api_health():
    db_ok = False
    try:
        conn = get_db()
        with conn.cursor() as cur:
            cur.execute("SELECT 1")
        conn.close()
        db_ok = True
    except Exception as e:
        app.logger.error(f"Healthcheck DB falhou: {e}")

    cookie_file = resolve_cookie_file()
    return jsonify({
        "status": "ok" if db_ok else "degraded",
        "database": "connected" if db_ok else "error",
        "cookies_loaded": bool(cookie_file),
        "ffmpeg_location": FFMPEG_LOCATION or ("do sistema" if shutil.which("ffmpeg") else "não encontrado"),
        "js_runtime": JS_RUNTIME,
        "ffmpeg_ok": _runs(_tool("ffmpeg"), "-version"),
        "ffprobe_ok": _runs(_tool("ffprobe"), "-version"),
        "bin_problem": BIN_PROBLEM,
        "js_ok": _runs(JS_PATH, "--version"),
        "force_generic_extractor": FORCE_GENERIC_EXTRACTOR,
        "cleanup_ttl_hours": DOWNLOAD_TTL_HOURS,
        "yt_dlp_version": yt_dlp.version.__version__,
    })


# --- Autenticação e Chaves de API (1 ano) ---
def _setting(name, default):
    """Valor guardado na administração; sem nada guardado, o do .env ou do código."""
    try:
        row = _db_run("SELECT v FROM app_settings WHERE k = 'security'", (), "one")
        return int(json.loads(row["v"])[name]) if row else default
    except (pymysql.err.MySQLError, KeyError, ValueError):
        return default


# Alto de propósito: nas redes móveis muitas pessoas partilham o mesmo endereço.
REGISTER_MAX_PER_HOUR = int(os.getenv("REGISTER_MAX_PER_HOUR") or 10)


def register_allowed():
    """Conta a tentativa na base (vale para todos os processos) e diz se ainda cabe no limite."""
    ip = hmac.new(JWT_SECRET.encode(), f"register:{request.remote_addr}".encode(), hashlib.sha256).hexdigest()
    since = int(time.time() * 1000) - 3_600_000
    try:
        _db_run("DELETE FROM register_attempts WHERE at_ms < %s", (since,))
        _db_run("INSERT INTO register_attempts (ip_hash, at_ms) VALUES (%s, %s)", (ip, since + 3_600_000))
        count = _db_run("SELECT COUNT(*) AS n FROM register_attempts WHERE ip_hash = %s", (ip,), "one")["n"]
        if count <= _setting("app_register_per_hour", REGISTER_MAX_PER_HOUR):
            return True
        # A tentativa recusada não prolonga o bloqueio.
        _db_run("DELETE FROM register_attempts WHERE ip_hash = %s ORDER BY id DESC LIMIT 1", (ip,))
        return False
    except pymysql.err.MySQLError:
        app.logger.exception("Limite de registo indisponível")
        return True  # sem a tabela, registar continua a funcionar


@app.route("/api/auth/register", methods=["POST"])
def api_register():
    data = request.get_json(silent=True) or {}
    name = (data.get("name") or "").strip()
    email = (data.get("email") or "").strip().lower()
    password = data.get("password") or ""

    if not name or not email or "@" not in email or not 8 <= len(password) <= 200:
        return jsonify({"error": "Informe nome, email válido e password com pelo menos 8 caracteres."}), 400
    if not register_allowed():
        return jsonify({"error": "Demasiadas contas criadas a partir desta rede. Tenta daqui a uma hora."}), 429

    conn = get_db()
    try:
        with conn.cursor() as cur:
            cur.execute("SELECT app_id FROM users WHERE email = %s", (email,))
            if cur.fetchone():
                return jsonify({"error": "Já existe uma conta com este email."}), 409
            cur.execute(
                "INSERT INTO users (id, name, email, salt, hash) VALUES (%s, %s, %s, %s, %s)",
                (secrets.token_hex(6), name[:60], email, *_new_password(password)),
            )
            user_id = cur.lastrowid
    finally:
        conn.close()

    token, jti, expires_at = create_one_year_token(user_id, email, label="Chave inicial (registo)")
    welcome = store.get(_db_run, "automations")["welcome"]
    if welcome["on"]:
        app_id = _db_run("SELECT app_id FROM users WHERE id = (SELECT id FROM users WHERE email = %s)",
                         (email,), "one")["app_id"]
        scheduler.notify(_db_run, welcome["title"], welcome["body"], "user", app_id, dedupe=f"welcome:{app_id}")
    mailer.send(_db_run, email, "welcome", {"name": name[:60]})
    return jsonify({
        "message": "Conta criada e chave API de 1 ano emitida.",
        "user": {"id": user_id, "name": name, "email": email},
        "token_type": "Bearer",
        "access_token": token,
        "token_id": jti,
        "expires_at": expires_at,
    }), 201


@app.route("/api/auth/login", methods=["POST"])
def api_login():
    data = request.get_json(silent=True) or {}
    email = (data.get("email") or "").strip().lower()
    password = data.get("password") or ""
    label = (data.get("label") or "Chave gerada no login").strip()

    if not email or not password:
        return jsonify({"error": "Email e password são obrigatórios."}), 400

    attempt_key = (email, request.remote_addr)
    now = time.monotonic()
    max_failures = _setting("app_login_failures", LOGIN_MAX_FAILURES)
    with jobs_lock:
        recent = [t for t in login_failures.get(attempt_key, []) if now - t < LOGIN_WINDOW_SECONDS]
        login_failures[attempt_key] = recent
    if len(recent) >= max_failures:
        minutes = int((LOGIN_WINDOW_SECONDS - (now - recent[0])) // 60) + 1
        return jsonify({"error": f"Demasiadas tentativas. Tenta de novo dentro de {minutes} min."}), 429

    conn = get_db()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT app_id AS id, name, email, salt, hash, password_hash, status FROM users WHERE email = %s",
                (email,),
            )
            user = cur.fetchone()
    finally:
        conn.close()

    if not user or not _password_ok(user, password):
        with jobs_lock:
            login_failures.setdefault(attempt_key, []).append(now)
        return jsonify({"error": "Credenciais inválidas."}), 401

    with jobs_lock:
        login_failures.pop(attempt_key, None)
    if user["status"] == "pending":
        return jsonify({"error": "Falta ativar a conta na web com o código enviado por email."}), 403
    if user["status"] != "active":
        return jsonify({"error": "Esta conta está desativada, à espera de ser apagada."}), 403
    if user["hash"] == NO_HASH:  # primeiro login depois da conversão: passa a valer também na web
        _store_password(user["id"], password)

    token, jti, expires_at = create_one_year_token(user["id"], user["email"], label=label)
    return jsonify({
        "token_type": "Bearer",
        "access_token": token,
        "token_id": jti,
        "expires_at": expires_at,
        "user": {"id": user["id"], "name": user["name"], "email": user["email"]},
    })


@app.route("/api/auth/keys", methods=["GET"])
@require_jwt
def api_list_keys():
    conn = get_db()
    try:
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT token_id, label, expires_at, is_revoked, last_used_at, created_at
                FROM app_api_keys
                WHERE user_id = %s
                ORDER BY created_at DESC
                """,
                (g.current_user["id"],),
            )
            rows = cur.fetchall()
    finally:
        conn.close()

    for r in rows:
        for k in ("expires_at", "last_used_at", "created_at"):
            if r.get(k):
                r[k] = r[k].isoformat()
    return jsonify({"user": g.current_user, "keys": rows})


@app.route("/api/auth/keys/<token_id>", methods=["DELETE"])
@require_jwt
def api_revoke_key(token_id):
    conn = get_db()
    try:
        with conn.cursor() as cur:
            affected = cur.execute(
                "UPDATE app_api_keys SET is_revoked = 1 WHERE token_id = %s AND user_id = %s",
                (token_id, g.current_user["id"]),
            )
    finally:
        conn.close()

    if not affected:
        return jsonify({"error": "Chave não encontrada."}), 404
    key = _db_run("SELECT label FROM app_api_keys WHERE token_id = %s", (token_id,), "one")
    mailer.send(_db_run, g.current_user["email"], "api_key_deleted", {"keyName": key and key["label"]})
    return jsonify({"message": "Chave revogada com sucesso.", "token_id": token_id})


def _db_run(sql, params=(), fetch=None):
    conn = get_db()
    try:
        with conn.cursor() as cur:
            affected = cur.execute(sql, params)
            if fetch == "one":
                return cur.fetchone()
            if fetch == "all":
                return cur.fetchall()
            return affected
    finally:
        conn.close()


def _public_user():
    u = g.current_user
    return {"id": u["id"], "name": u["name"], "email": u["email"]}


def _password_matches(password: str) -> bool:
    row = _db_run("SELECT salt, hash, password_hash FROM users WHERE app_id = %s", (g.current_user["id"],), "one")
    return bool(row) and _password_ok(row, password)


AVATARS_DIR = Path(__file__).parent / "uploads" / "avatars"


def _avatar_file(uid):
    row = _db_run("SELECT app_avatar FROM users WHERE app_id = %s", (uid,), "one")
    name = (row or {}).get("app_avatar") or ""
    # A web guarda as fotos dela em avatar_url; as da app ficam em app_avatar.
    return AVATARS_DIR / Path(name).name if name.startswith("app/") else None


@app.route("/api/auth/me/avatar", methods=["GET"])
@require_jwt
def api_get_avatar():
    path = _avatar_file(g.current_user["id"])
    if not path or not path.is_file():
        return jsonify({"error": "Sem foto."}), 404
    return send_file(path)


@app.route("/api/auth/me/avatar", methods=["POST"])
@require_jwt
def api_set_avatar():
    upload = request.files.get("file")
    data = upload.read(2 * 1024 * 1024 + 1) if upload else b""
    ext = "jpg" if data.startswith(b"\xff\xd8\xff") else "png" if data.startswith(b"\x89PNG") else None
    if not ext or len(data) > 2 * 1024 * 1024:
        return jsonify({"error": "Escolhe uma imagem JPG ou PNG até 2 MB."}), 400
    uid = g.current_user["id"]
    old = _avatar_file(uid)
    AVATARS_DIR.mkdir(parents=True, exist_ok=True)
    name = f"{uid}-{secrets.token_hex(4)}.{ext}"
    (AVATARS_DIR / name).write_bytes(data)
    _db_run("UPDATE users SET app_avatar = %s WHERE app_id = %s", (f"app/{name}", uid))
    if old:
        old.unlink(missing_ok=True)
    return jsonify({"message": "Foto atualizada."})


@app.route("/api/auth/me/avatar", methods=["DELETE"])
@require_jwt
def api_delete_avatar():
    path = _avatar_file(g.current_user["id"])
    if path:
        path.unlink(missing_ok=True)
        _db_run("UPDATE users SET app_avatar = NULL WHERE app_id = %s", (g.current_user["id"],))
    return jsonify({"message": "Foto removida."})


@app.route("/api/auth/me", methods=["GET"])
@require_jwt
def api_me():
    return jsonify({"user": _public_user()})


@app.route("/api/auth/me", methods=["PUT"])
@require_jwt
def api_update_me():
    data = request.get_json(silent=True) or {}
    name = (data.get("name") or "").strip()
    email = (data.get("email") or "").strip().lower()
    if len(name) < 2 or "@" not in email:
        return jsonify({"error": "Informe um nome e um email válidos."}), 400
    uid = g.current_user["id"]
    if _db_run("SELECT app_id FROM users WHERE email = %s AND app_id <> %s", (email, uid), "one"):
        return jsonify({"error": "Já existe uma conta com este email."}), 409
    before = _db_run("SELECT name, email FROM users WHERE app_id = %s", (uid,), "one")
    # Quem tem o email controla a conta (recebe o código de reposição): mudá-lo pede a palavra-passe.
    if email != before["email"].lower() and not _password_matches(data.get("password") or ""):
        return jsonify({"error": "Para mudar o email, escreve a tua palavra-passe atual."}), 400
    _db_run("UPDATE users SET name = %s, email = %s WHERE app_id = %s", (name[:60], email[:160], uid))
    changes = [label for label, old, new in (("Nome", before["name"], name[:60]),
                                             ("Email", before["email"], email[:160])) if old != new]
    if changes:  # para o email antigo: é o dono que tem de saber se lho trocaram
        mailer.send(_db_run, before["email"], "account_updated", {"name": name[:60], "changes": ", ".join(changes)})
    return jsonify({"message": "Dados atualizados.", "user": {"id": uid, "name": name, "email": email}})


@app.route("/api/auth/password", methods=["POST"])
@require_jwt
def api_change_password():
    data = request.get_json(silent=True) or {}
    new = data.get("new_password") or ""
    if not 8 <= len(new) <= 200:
        return jsonify({"error": "A nova palavra-passe precisa de pelo menos 8 caracteres."}), 400
    if not _password_matches(data.get("current_password") or ""):
        return jsonify({"error": "A palavra-passe atual está incorreta."}), 400
    uid = g.current_user["id"]
    _store_password(uid, new)
    mailer.send(_db_run, g.current_user["email"], "password_changed")
    # Termina as outras sessões
    _db_run("UPDATE app_api_keys SET is_revoked = 1 WHERE user_id = %s AND token_id <> %s",
            (uid, g.current_user["jti"]))
    return jsonify({"message": "Palavra-passe alterada."})


RESET_MINUTES = 10
RESET_MAX_ATTEMPTS = 5
WRONG_CODE = "Código errado ou fora do prazo."
reset_requests = {}  # email -> instantes dos pedidos de código


def _reset_key(value: str) -> str:
    secret = os.getenv("IP_SECRET") or "flw-recovery"
    return hmac.new(secret.encode(), value.encode(), hashlib.sha256).hexdigest()


def _now_ms() -> int:
    return int(time.time() * 1000)


def _clear_login_lock(email):
    with jobs_lock:
        for key in [k for k in login_failures if k[0] == email]:
            login_failures.pop(key, None)
    secret = os.getenv("IP_SECRET") or "flw-login-lock"
    lock_id = hmac.new(secret.encode(), f"login:{email}".encode(), hashlib.sha256).hexdigest()
    try:
        _db_run("DELETE FROM login_locks WHERE id = %s", (lock_id,))
    except pymysql.err.MySQLError:
        pass  # instalação sem a app web


def _set_password(uid, password):
    """Grava a nova palavra-passe, termina todas as sessões (app e web) e levanta bloqueios."""
    user = _db_run("SELECT id, email FROM users WHERE app_id = %s", (uid,), "one")
    _store_password(uid, password)
    _db_run("UPDATE app_api_keys SET is_revoked = 1 WHERE user_id = %s", (uid,))
    _db_run("DELETE FROM password_resets WHERE user_id = %s", (user["id"],))
    try:
        _db_run("DELETE FROM sessions WHERE user_id = %s", (user["id"],))
    except pymysql.err.MySQLError:
        pass  # instalação sem a app web
    _clear_login_lock(user["email"].lower())


@app.route("/api/auth/recover", methods=["GET"])
def api_recover_channels():
    return jsonify({"email": True, "sms": mailer.sms_configured()})


@app.route("/api/auth/forgot-password", methods=["POST"])
def api_forgot_password():
    data = request.get_json(silent=True) or {}
    email = (data.get("email") or "").strip().lower()
    channel = "sms" if data.get("channel") == "sms" else "email"
    if "@" not in email:
        return jsonify({"error": "Informe um email válido."}), 400
    if channel == "sms" and not mailer.sms_configured():
        return jsonify({"error": "A recuperação por SMS ainda não está disponível."}), 503
    now = time.monotonic()
    with jobs_lock:
        recent = [t for t in reset_requests.get(email, []) if now - t < 86400]
        if len(recent) >= 5:
            return jsonify({"error": "Já pediste demasiados códigos. Tenta de novo amanhã."}), 429
        if recent and now - recent[-1] < 60:
            return jsonify({"error": f"Espera {int(60 - (now - recent[-1])) + 1} segundos para pedir outro código."}), 429
        reset_requests[email] = recent + [now]
    user = _db_run("SELECT id, name, phone FROM users WHERE email = %s AND status = 'active'", (email,), "one")
    if user and (channel == "email" or user["phone"]):
        code = f"{secrets.randbelow(10**6):06d}"
        reset_id = uuid.uuid4().hex
        _db_run("DELETE FROM password_resets WHERE user_id = %s", (user["id"],))  # só o último código vale
        _db_run("INSERT INTO password_resets (id, user_id, code_hash, expires_ms) VALUES (%s, %s, %s, %s)",
                (reset_id, user["id"], _reset_key(f"code:{reset_id}:{code}"), _now_ms() + RESET_MINUTES * 60_000))
        if channel == "sms":
            mailer.send_sms(user["phone"], f"FLW Downloader: o teu código é {code}. "
                                           f"Vale {RESET_MINUTES} minutos. Não o partilhes.")
        else:
            mailer.send(_db_run, email, "password_reset", {"code": code, "minutes": RESET_MINUTES})
    # A resposta é igual exista ou não a conta, para não revelar emails registados.
    return jsonify({
        "message": "Se existir uma conta com este email, enviámos um código.",
        "email_configured": mailer.configured(),
        "minutes": RESET_MINUTES,
    })


@app.route("/api/auth/verify-reset-code", methods=["POST"])
def api_verify_reset_code():
    data = request.get_json(silent=True) or {}
    email = (data.get("email") or "").strip().lower()
    code = re.sub(r"\D", "", str(data.get("code") or ""))
    wrong = (jsonify({"error": WRONG_CODE}), 400)
    row = _db_run("SELECT r.id, r.code_hash FROM password_resets r JOIN users u ON u.id = r.user_id "
                  "WHERE u.email = %s AND u.status = 'active'", (email,), "one")
    if not row or len(code) != 6:
        return wrong
    # Conta a tentativa antes de comparar, para pedidos em paralelo não passarem do limite.
    counted = _db_run("UPDATE password_resets SET attempts = attempts + 1 WHERE id = %s AND attempts < %s "
                      "AND token_hash IS NULL AND expires_ms > %s", (row["id"], RESET_MAX_ATTEMPTS, _now_ms()))
    if not counted or not hmac.compare_digest(row["code_hash"], _reset_key(f"code:{row['id']}:{code}")):
        return wrong
    token = secrets.token_urlsafe(32)
    if not _db_run("UPDATE password_resets SET token_hash = %s, expires_ms = %s WHERE id = %s AND token_hash IS NULL",
                   (_reset_key(f"token:{token}"), _now_ms() + RESET_MINUTES * 60_000, row["id"])):
        return wrong
    return jsonify({"token": token})


@app.route("/api/auth/reset-password", methods=["POST"])
def api_reset_password():
    data = request.get_json(silent=True) or {}
    password = data.get("password") or ""
    if not 8 <= len(password) <= 200:
        return jsonify({"error": "A nova palavra-passe precisa de pelo menos 8 caracteres."}), 400
    token_hash = _reset_key(f"token:{data.get('token') or ''}")
    row = _db_run("SELECT u.app_id, u.email FROM password_resets r JOIN users u ON u.id = r.user_id "
                  "WHERE r.token_hash = %s AND r.expires_ms > %s AND u.status = 'active'", (token_hash, _now_ms()), "one")
    # Uso único: só quem apagar a linha muda a palavra-passe.
    if not row or not _db_run("DELETE FROM password_resets WHERE token_hash = %s", (token_hash,)):
        return jsonify({"error": "O pedido expirou. Pede um novo código."}), 400
    _set_password(row["app_id"], password)
    mailer.send(_db_run, row["email"], "password_changed")
    return jsonify({"message": "Palavra-passe reposta. Já podes iniciar sessão."})


@app.route("/api/auth/logout", methods=["POST"])
@require_jwt
def api_logout():
    _db_run("UPDATE app_api_keys SET is_revoked = 1 WHERE token_id = %s", (g.current_user["jti"],))
    return jsonify({"message": "Sessão terminada."})


@app.route("/api/auth/me", methods=["DELETE"])
@require_jwt
def api_delete_me():
    data = request.get_json(silent=True) or {}
    if not _password_matches(data.get("password") or ""):
        return jsonify({"error": "Palavra-passe incorreta."}), 400
    uid = g.current_user["id"]
    avatar = _avatar_file(uid)
    if avatar:
        avatar.unlink(missing_ok=True)
    for job in list_jobs_for_user(uid):
        if job["status"] in ACTIVE_STATUSES:
            cancelled_jobs.add(job["id"])
        delete_job(job["id"])
    billing.forget(_db_run, _db_run("SELECT id FROM users WHERE app_id = %s", (uid,), "one")["id"])
    for table in ("user_questions", "notification_reads"):
        _db_run(f"DELETE FROM {table} WHERE user_id = %s", (uid,))
    _db_run("DELETE FROM users WHERE app_id = %s", (uid,))
    mailer.send(_db_run, g.current_user["email"], "account_deleted")
    return jsonify({"message": "Conta eliminada."})


@app.route("/api/account/export", methods=["GET"])
@require_jwt
def api_export():
    return jsonify({
        "user": _public_user(),
        "downloads": list_jobs_for_user(g.current_user["id"]),
        "exported_at": datetime.now(timezone.utc).isoformat(),
    })


@app.route("/api/contact", methods=["POST"])
@require_jwt
def api_contact():
    data = request.get_json(silent=True) or {}
    fields = {k: (data.get(k) or "").strip() for k in ("kind", "name", "email", "subject", "message")}
    if not all(fields.values()) or "@" not in fields["email"]:
        return jsonify({"error": "Preencha todos os campos com um email válido."}), 400
    conn = get_db()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "INSERT INTO contact_messages (user_id, kind, name, email, subject, message) "
                "VALUES (%s, %s, %s, %s, %s, %s)",
                (g.current_user["id"], fields["kind"][:32], fields["name"][:120],
                 fields["email"][:160], fields["subject"][:200], fields["message"][:5000]),
            )
            message_id = cur.lastrowid
    finally:
        conn.close()
    ticket = f"FLW-{message_id:05d}"
    kind = fields["kind"].lower()
    template, label = "contact_received", "Mensagem"
    if "reclam" in kind or "complaint" in kind:
        template, label = "complaint_received", "Reclamação"
    elif any(word in kind for word in ("refund", "reembols", "devol")):
        template, label = "refund_received", "Devolução"
    # A confirmação vai para o email da conta, nunca para o que foi escrito no formulário.
    mailer.send(_db_run, g.current_user["email"], template, {"id": ticket})
    for admin in filter(None, (a.strip() for a in os.getenv("ADMIN_EMAILS", "").split(","))):
        mailer.send(_db_run, admin, "admin_ticket", {"id": ticket, "kindLabel": label, **{
            k: fields[k][:5000] for k in ("name", "email", "subject", "message")}})
    return jsonify({"id": ticket}), 201


# --- Rota de compatibilidade para a app móvel ---
@app.route("/api/v1/videos", methods=["GET"])
@require_jwt
def api_v1_videos():
    items = list_jobs_for_user(g.current_user["id"])
    return jsonify({"videos": items, "count": len(items)})


@app.route("/api/videos/<job_id>", methods=["DELETE"])
@app.route("/api/v1/videos/<job_id>", methods=["DELETE"])
@require_jwt
def api_delete_video(job_id):
    """Apaga uma tarefa; se ainda estiver em curso, cancela-a."""
    job = owned_job(job_id)
    if not job:
        return jsonify({"error": "Tarefa não encontrada.", "job_id": job_id}), 404
    if job.get("status") in ACTIVE_STATUSES:
        cancelled_jobs.add(job_id)
        refund_download(job_id)
    delete_job(job_id)
    return jsonify({"message": "Ficheiro e tarefa removidos com sucesso.", "job_id": job_id})


@app.route("/api/videos/<job_id>/release", methods=["POST"])
@require_jwt
def api_release_video(job_id):
    """O telemóvel já guardou o ficheiro: apaga-o do servidor e mantém o histórico."""
    job = owned_job(job_id)
    if not job:
        return jsonify({"error": "Tarefa não encontrada.", "job_id": job_id}), 404
    if job.get("status") in ACTIVE_STATUSES:
        return jsonify({"error": "A tarefa ainda está em curso.", "job_id": job_id}), 409
    shutil.rmtree(DOWNLOAD_DIR / job_id, ignore_errors=True)
    _db_run("UPDATE download_jobs SET status = 'expired' WHERE id = %s AND status = 'done'", (job_id,))
    with jobs_lock:
        jobs.pop(job_id, None)
    return jsonify({"message": "Ficheiro removido do servidor.", "job_id": job_id})


@app.route("/api/videos/cleanup", methods=["POST"])
@require_jwt
def api_cleanup_videos():
    data = request.get_json(silent=True) or {}
    try:
        hours = max(1, int(data.get("max_age_hours", DOWNLOAD_TTL_HOURS)))
    except (TypeError, ValueError):
        return jsonify({"error": "max_age_hours deve ser um número inteiro positivo."}), 400
    removed = cleanup_old_downloads(max_age_hours=hours, user_id=g.current_user["id"])
    return jsonify({"message": "Limpeza concluída.", "removed": removed, "max_age_hours": hours})


# --- Rotas Protegidas (Mídia & QR Code) ---
@app.route("/api/info", methods=["GET", "POST"])
@require_jwt
def api_info():
    if request.method == "POST":
        data = request.get_json(silent=True) or {}
        url = (data.get("url") or "").strip()
    else:
        url = (request.args.get("url") or "").strip()

    if not url or not is_valid_http_url(url):
        return jsonify({"error": "Informe um link válido (http:// ou https://)."}), 400

    if reason := appapi.blocked_reason(_db_run, url):
        return jsonify({"error": reason, "code": "blocked"}), 403

    opts = get_base_opts()
    opts.update({
        "skip_download": True,
        "extract_flat": "in_playlist",
    })

    try:
        with yt_dlp.YoutubeDL(opts) as ydl:
            info = ydl.extract_info(url, download=False)
            if not info:
                return jsonify({"error": "Não foi possível extrair informações deste link."}), 400
            info = ydl.sanitize_info(info)

        if reason := appapi.blocked_reason(_db_run, url, info.get("title") or ""):
            return jsonify({"error": reason, "code": "blocked"}), 403

        # Playlist ou canal
        if info.get("_type") == "playlist" or "entries" in info:
            entries = [e for e in (info.get("entries") or []) if e]
            return jsonify({
                "type": "playlist",
                "title": info.get("title") or "Playlist",
                "uploader": info.get("uploader") or info.get("channel") or "N/D",
                "count": len(entries),
                "entries": entries,
            })

        # Vídeo/média única — devolve TODOS os formatos sem filtragem
        return jsonify({
            "type": info.get("_type") or "video",
            "id": info.get("id"),
            "title": info.get("title"),
            "uploader": info.get("uploader") or info.get("channel") or "N/D",
            "duration": info.get("duration"),
            "thumbnail": info.get("thumbnail"),
            "webpage_url": info.get("webpage_url") or url,
            "extractor": info.get("extractor_key"),
            "formats": info.get("formats") or [],
        })

    except DownloadError as e:
        app.logger.error(f"DownloadError em /api/info ({url}): {e}")
        return jsonify({"error": f"Falha ao obter informações: {friendly_error(e)}"}), 400


def safe_stem(title):
    """Nome de ficheiro só em ASCII: no alojamento o processo web não abre nomes com acentos ou emojis."""
    text = unicodedata.normalize("NFKD", title or "")
    text = "".join(c for c in text if c.isascii() and (c.isalnum() or c in " ._-()"))
    return " ".join(text.split())[:80].strip(" .") or "ficheiro"


def job_file(job):
    """O ficheiro pronto de um trabalho. Se o caminho guardado não existir, procura na pasta dele."""
    path = Path(job.get("file_path") or "")
    if job.get("file_path") and path.is_file():
        return path
    folder = DOWNLOAD_DIR / job["id"]
    if not _is_safe_job_id(job["id"]) or not folder.is_dir():
        return None
    files = [f for f in folder.iterdir() if f.is_file() and not f.name.startswith(("job.json", ".", "origem."))
             and f.suffix not in (".part", ".ytdl", ".tmp")]
    return max(files, key=lambda f: f.stat().st_size, default=None)


def has_sound(path: Path):
    """Se o ficheiro tem faixa de áudio; `None` quando não há ffprobe para saber."""
    probe = _tool("ffprobe")
    if not probe:
        return None
    try:
        done = subprocess.run([probe, "-v", "error", "-select_streams", "a", "-show_entries", "stream=codec_type",
                               "-of", "csv=p=0", str(path)], stdin=subprocess.DEVNULL, capture_output=True,
                              text=True, errors="replace", timeout=60)
    except (OSError, subprocess.SubprocessError):
        return None
    return "audio" in done.stdout if done.returncode == 0 else None


class JobCancelled(Exception):
    pass


def friendly_error(error):
    """Explica em português as falhas mais comuns do yt-dlp."""
    text = ANSI_RE.sub("", str(error))
    if "unable to obtain file audio codec" in text:
        return "O ficheiro que a origem enviou não tem som, por isso não há MP3. Tenta outra vez mais tarde."
    for marker, message in (
        ("DRM", "Este serviço (como o Spotify) protege os ficheiros contra cópia e não permite descarregar."),
        ("No video could be found", "Esta publicação não tem vídeo."),
        ("Unsupported URL", "Este link não é suportado."),
        ("not a bot", "O YouTube pediu confirmação ao servidor. Tenta mais tarde."),
        ("logged-in", "Este site só mostra o conteúdo a quem tem sessão iniciada."),
    ):
        if marker in text:
            return message
    return text


def build_format(mode, height, format_id, has_ffmpeg):
    """Traduz o pedido da app num selector do yt-dlp que traz sempre som."""
    if mode == "audio":
        chosen = f"{format_id}/" if format_id and not format_id.startswith("best") else ""
        # Sem faixa só de áudio, um formato que diga ter som; no Facebook são o `hd` e o `sd`.
        return f"{chosen}bestaudio[ext=m4a]/bestaudio/best[acodec!=none]/hd/sd/best"
    limit = f"[height<={height}]" if height else ""
    if not has_ffmpeg:
        return f"best{limit}[ext=mp4]/best{limit}/best"
    if not height and format_id and not format_id.startswith("best"):
        return f"{format_id}+bestaudio[ext=m4a]/{format_id}+bestaudio/{format_id}"
    return (f"bestvideo{limit}[vcodec^=avc1]+bestaudio[ext=m4a]/best{limit}[ext=mp4]/"
            f"bestvideo{limit}+bestaudio/best{limit}/best")


MAX_QUEUE = 100  # downloads/conversões por acabar de cada conta
MAX_PARALLEL = max(1, int(os.getenv("MAX_PARALLEL") or 5))  # baixar em alojamento partilhado
# Uma playlist pede muitos downloads de uma vez: fazem-se cinco de cada vez, os outros ficam na fila.
download_slots = threading.BoundedSemaphore(MAX_PARALLEL)


def queue_full(user_id):
    """Resposta de recusa quando a conta já tem a fila cheia; `None` se ainda cabe mais um."""
    active = sum(1 for job in list_jobs_for_user(user_id) if job["status"] in ACTIVE_STATUSES)
    if active < MAX_QUEUE:
        return None
    return jsonify({"error": f"A fila está cheia: no máximo {MAX_QUEUE} downloads de cada vez."}), 429


def storage_used(app_id):
    """Bytes que os ficheiros prontos desta conta ocupam no servidor."""
    total = 0
    for job in list_jobs_for_user(app_id):
        if job["status"] == "done" and _is_safe_job_id(job["id"]):
            for f in (DOWNLOAD_DIR / job["id"]).glob("*"):
                if f.is_file() and not f.name.startswith(("job.json", ".")):
                    total += f.stat().st_size
    return total


def storage_full(plan):
    limit = billing.RULES[plan]["storage_mb"]
    if storage_used(g.current_user["id"]) < limit * 1048576:
        return None
    return jsonify({"error": f"O teu espaço no servidor ({limit // 1024} GB) está cheio. "
                             "Apaga ficheiros ou espera que expirem.", "code": "storage_full"}), 413


def limit_response(e):
    return jsonify({"error": str(e), "code": e.code}), e.status


def refund_download(job_id):
    try:
        billing.refund(get_db, job_id)
    except Exception:
        app.logger.exception(f"Não foi possível devolver o crédito do job {job_id}")


def run_download(*args):
    with download_slots:
        _run_download(*args)


def _run_download(job_id, url, mode="video", height=None, format_id=None, is_playlist=False):
    job_folder = DOWNLOAD_DIR / job_id
    job_folder.mkdir(parents=True, exist_ok=True)
    state = {"parts": 1, "finished": 0, "saved_at": 0.0, "percent": 0.0}

    def check_cancel():
        if is_cancelled(job_id):
            raise JobCancelled()

    def progress_hook(d):
        check_cancel()
        status = d.get("status")
        if status == "finished":
            state["finished"] += 1
        elif status != "downloading":
            return

        total = d.get("total_bytes") or d.get("total_bytes_estimate") or 0
        downloaded = d.get("downloaded_bytes") or 0
        if status == "finished":
            fraction = 0.0
        elif total:
            fraction = min(downloaded / total, 1.0)
        elif d.get("fragment_count"):
            fraction = (d.get("fragment_index") or 0) / d["fragment_count"]
        else:
            fraction = 0.0

        parts = max(state["parts"], state["finished"] + (status == "downloading"))
        # Nunca recua e só chega a 100 quando o ficheiro final está pronto
        percent = min(99.0, round((state["finished"] + fraction) / parts * 100, 1))
        state["percent"] = max(state["percent"], percent)

        if status == "downloading" and time.monotonic() - state["saved_at"] < 0.5:
            return
        state["saved_at"] = time.monotonic()
        save_job(job_id, {
            "status": "processing" if state["finished"] >= parts else "downloading",
            "percent": state["percent"],
            "speed": (d.get("_speed_str") or "").strip(),
            "eta": (d.get("_eta_str") or "").strip(),
            "downloaded_bytes": downloaded,
            "total_bytes": total,
        })

    def postprocessor_hook(d):
        check_cancel()
        if d.get("status") == "started":
            save_job(job_id, {"status": "processing", "speed": "", "eta": ""})

    has_ffmpeg = bool(FFMPEG_LOCATION or shutil.which("ffmpeg"))
    opts = get_base_opts()
    opts.update({
        "format": build_format(mode, height, format_id, has_ffmpeg),
        "progress_hooks": [progress_hook],
        "postprocessor_hooks": [postprocessor_hook],
        "noplaylist": not is_playlist,
        "outtmpl": str(job_folder / "%(title).80s.%(ext)s"),
    })
    if has_ffmpeg and mode == "audio":
        opts["postprocessors"] = [{"key": "FFmpegExtractAudio", "preferredcodec": "mp3", "preferredquality": "192"}]
    elif has_ffmpeg:
        opts["merge_output_format"] = "mp4"

    try:
        check_cancel()

        def fetch(choice):
            with yt_dlp.YoutubeDL({**opts, "format": choice}) as ydl:
                info = ydl.extract_info(url, download=False)
                if not info:
                    raise RuntimeError("Não foi possível obter o conteúdo deste link.")
                state["parts"] = len(info.get("requested_formats") or []) or 1
                state["formats"] = (info.get("format_id"), [
                    (f.get("format_id"), f.get("ext"), f.get("vcodec"), f.get("acodec"), f.get("height"))
                    for f in info.get("formats") or []])
                title = (info.get("title") or "")[:255]
                save_job(job_id, {"title": title, "status": "downloading"})
                ydl.process_ie_result(info, download=True)
                return info

        def discard():
            for f in job_folder.iterdir():
                if f.is_file() and not f.name.startswith(("job.json", ".")):
                    f.unlink(missing_ok=True)

        def silent():
            """Há ficheiros descarregados e nenhum tem som."""
            media = [f for f in job_folder.iterdir() if f.is_file() and not f.name.startswith(("job.json", "."))]
            return bool(media) and all(has_sound(f) is False for f in media)

        # O Facebook entrega a alguns servidores versões sem som: experimentam-se as outras.
        host = (urlparse(url).hostname or "").lower()
        facebook = host.endswith(("facebook.com", "fb.watch"))
        choices = [opts["format"], *(("sd", "hd") if facebook and not is_playlist else ())]
        for number, choice in enumerate(choices):
            last = number == len(choices) - 1
            try:
                fetch(choice)
            except DownloadError as error:
                no_sound = "unable to obtain file audio codec" in str(error)
                # Uma alternativa que o link não tem não é motivo para desistir das seguintes.
                if last or not (no_sound or number):
                    raise
                app.logger.warning(f"Job {job_id}: o formato {choice} não serviu; a tentar outro")
            else:
                if last or not facebook or not silent():
                    break
                app.logger.warning(f"Job {job_id}: o formato {choice} veio sem som; a tentar outro")
            check_cancel()
            discard()
            state.update({"finished": 0, "percent": 0.0})
        check_cancel()

        files = sorted(
            (f for f in job_folder.iterdir()
             if f.is_file() and not f.name.startswith(("job.json", "."))
             and f.suffix not in (".part", ".ytdl", ".tmp")),
            key=lambda f: f.stat().st_size,
            reverse=True,
        )
        if not files:
            raise RuntimeError("Nenhum ficheiro foi gerado.")

        for i, f in enumerate(files):
            clean = f.with_name(safe_stem(f.stem) + f.suffix)
            if clean != f and clean.exists():
                clean = f.with_name(f"{safe_stem(f.stem)} ({i + 1}){f.suffix}")
            if clean != f:
                files[i] = f.rename(clean)

        save_job(job_id, {
            "status": "done",
            "percent": 100,
            "speed": "",
            "eta": "",
            "filename": files[0].name,
            "files": [f.name for f in files],
            "file_path": str(files[0]),
            "folder": str(job_folder),
            "total_bytes": files[0].stat().st_size,
            "error": None,
        })
    except Exception as e:
        refund_download(job_id)
        if is_cancelled(job_id):
            delete_job(job_id)
        else:
            app.logger.error(f"Erro no job {job_id} ({url}):\n{traceback.format_exc()}")
            if state.get("formats"):  # para perceber o que a origem ofereceu a este servidor
                app.logger.error(f"Job {job_id}: escolhido e disponíveis: {state['formats']}")
            save_job(job_id, {"status": "error", "error": friendly_error(e)})
    finally:
        if is_cancelled(job_id):
            delete_job(job_id)
            cancelled_jobs.discard(job_id)


def start_job(job_id: str, kind: str, args: list, priority: bool = False):
    """Lança um download ('download') ou uma conversão ('convert')."""
    if MULTIPROCESS:
        workers.enqueue(DOWNLOAD_DIR, job_id, kind, args, priority)
        workers.kick(DOWNLOAD_DIR, MAX_PARALLEL)
    else:
        threading.Thread(target=run_task, args=(job_id, kind, args), daemon=True).start()


def run_task(job_id: str, kind: str, args: list):
    if IN_WORKER and not load_job(job_id):
        return
    billing.load(_db_run)  # os processos de trabalho não passam pelo before_request
    if kind == "download":
        run_download(job_id, *args)
    else:
        source, title, remove_source = args
        run_convert(job_id, Path(source), title, remove_source)


@app.route("/api/download", methods=["POST"])
@require_jwt
def api_download():
    data = request.get_json(silent=True) or {}
    url = (data.get("url") or "").strip()
    format_id = (data.get("format_id") or "").strip() or None
    is_playlist = bool(data.get("is_playlist", False))
    mode = "audio" if (data.get("mode") or "").strip().lower() == "audio" else "video"
    try:
        height = int(data["height"]) if data.get("height") else None
    except (TypeError, ValueError):
        return jsonify({"error": "height deve ser um número."}), 400

    if not url or not is_valid_http_url(url):
        return jsonify({"error": "Informe um link válido (http:// ou https://)."}), 400
    if reason := appapi.blocked_reason(_db_run, url):
        return jsonify({"error": reason, "code": "blocked"}), 403
    if full := queue_full(g.current_user["id"]):
        return full
    plan = billing.plan_of(_db_run, g.current_user["id"])
    if full := storage_full(plan):
        return full
    if is_playlist and billing.RULES[plan]["daily"] is not None:
        return jsonify({"error": "No plano gratuito, escolhe os vídeos da playlist um a um.",
                        "code": "playlist_pro"}), 403

    job_id = uuid.uuid4().hex
    hq = mode != "audio" and (not height or height > billing.FREE_MAX_HEIGHT)
    try:
        billing.charge(get_db, g.current_user["id"], job_id, plan, hq)
    except billing.LimitError as e:
        return limit_response(e)
    save_job(job_id, initial={
        "id": job_id,
        "user_id": g.current_user["id"],
        "url": url,
        "format_id": format_id or ("bestaudio/best" if mode == "audio" else None),
        "status": "queued",
        "percent": 0,
        "speed": "",
        "eta": "",
        "files": [],
        "error": None,
        "created_at": datetime.now(timezone.utc).isoformat(),
    })

    start_job(job_id, "download", [url, mode, height, format_id, is_playlist], plan != "free")

    return jsonify({"job_id": job_id})


# --- Conversão para MP3 ---
# O FFmpeg incluído na app não tem codificador de MP3, por isso a conversão é feita aqui.
MAX_CONVERT_BYTES = 1024 * 1024 * 1024
# Só contentores de áudio/vídeo: uma lista (m3u8, concat) faria o FFmpeg ler outros ficheiros ou a rede.
SAFE_INPUT_FORMATS = "mov,mp4,m4a,matroska,webm,mp3,ogg,wav,flac,aac,avi,flv,mpegts"


def _tool(name):
    if not FFMPEG_LOCATION:
        return shutil.which(name)
    base = Path(FFMPEG_LOCATION)
    if base.is_dir():
        candidate = base / name
    else:
        candidate = base if name == "ffmpeg" else base.parent / name
    return str(candidate) if candidate.is_file() else None


def _duration(source, safety):
    """Segundos de duração; sem ffprobe, lê o que o próprio FFmpeg escreve sobre o ficheiro."""
    if _tool("ffprobe"):
        probe = subprocess.run(
            [_tool("ffprobe"), "-v", "error", *safety, "-show_entries", "format=duration",
             "-of", "csv=p=0", str(source)], stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60)
        try:
            return float(probe.stdout.strip())
        except ValueError:
            return 0.0
    info = subprocess.run([_tool("ffmpeg"), "-hide_banner", *safety, "-i", str(source)],
                          stdin=subprocess.DEVNULL, capture_output=True, text=True, errors="replace", timeout=60)
    found = re.search(r"Duration: (\d+):(\d\d):(\d\d(?:\.\d+)?)", info.stderr)
    return int(found[1]) * 3600 + int(found[2]) * 60 + float(found[3]) if found else 0.0


def run_convert(job_id, source: Path, title: str, remove_source: bool):
    job_folder = DOWNLOAD_DIR / job_id
    target = job_folder / (safe_stem(title) + ".mp3")
    safety = ["-protocol_whitelist", "file", "-format_whitelist", SAFE_INPUT_FORMATS]
    try:
        with download_slots:
            save_job(job_id, {"status": "processing"})
            duration = _duration(source, safety)
            proc = subprocess.Popen(
                [_tool("ffmpeg"), "-y", "-v", "error", *safety, "-i", str(source), "-vn",
                 "-c:a", "libmp3lame", "-b:a", "192k", "-progress", "pipe:1", "-nostats", str(target)],
                stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
            saved_at = 0.0
            for line in proc.stdout:
                if is_cancelled(job_id):
                    proc.kill()
                    break
                key, _, value = line.strip().partition("=")
                if key == "out_time_us" and value.isdigit() and duration and time.monotonic() - saved_at > 0.5:
                    saved_at = time.monotonic()
                    save_job(job_id, {"percent": min(99, int(value) / 10_000 / duration)})
            if proc.wait() != 0 or not target.is_file() or not target.stat().st_size:
                raise RuntimeError("Não foi possível converter: o ficheiro não tem áudio ou o formato não é suportado.")
        save_job(job_id, {
            "status": "done", "percent": 100, "filename": target.name, "files": [target.name],
            "file_path": str(target), "folder": str(job_folder), "total_bytes": target.stat().st_size,
            "error": None,
        })
    except Exception as e:
        app.logger.error(f"Erro na conversão {job_id}: {e}")
        save_job(job_id, {"status": "error", "error": str(e)})
    finally:
        if remove_source:
            source.unlink(missing_ok=True)
        if is_cancelled(job_id):
            delete_job(job_id)
            cancelled_jobs.discard(job_id)


@app.route("/api/convert/mp3", methods=["POST"])
@require_jwt
def api_convert_mp3():
    if not _tool("ffmpeg"):
        return jsonify({"error": "O servidor não tem FFmpeg instalado."}), 503
    if (request.content_length or 0) > MAX_CONVERT_BYTES:
        return jsonify({"error": "O ficheiro é demasiado grande (máximo 1 GB)."}), 413
    if full := queue_full(g.current_user["id"]):
        return full
    plan = billing.plan_of(_db_run, g.current_user["id"])
    if full := storage_full(plan):
        return full
    upload = request.files.get("file")
    data = {} if upload else (request.get_json(silent=True) or {})
    job_id = uuid.uuid4().hex
    folder = DOWNLOAD_DIR / job_id
    if upload:
        title = Path(upload.filename or "audio").stem or "audio"
        folder.mkdir(parents=True, exist_ok=True)
        source = folder / "origem.tmp"
        upload.save(source)
    else:
        original = owned_job(str(data.get("job_id") or ""))
        source = job_file(original) if original else None
        if not source:
            return jsonify({"error": "O ficheiro já não está no servidor."}), 404
        title = original.get("title") or source.stem
    save_job(job_id, initial={
        "id": job_id, "user_id": g.current_user["id"], "url": None, "title": title[:255],
        "format_id": "bestaudio/best", "status": "queued", "percent": 0, "speed": "", "eta": "",
        "files": [], "error": None, "created_at": datetime.now(timezone.utc).isoformat(),
    })
    start_job(job_id, "convert", [str(source), title, bool(upload)], plan != "free")
    return jsonify({"job_id": job_id})


@app.route("/api/progress/<job_id>", methods=["GET"])
@require_jwt
def api_progress(job_id):
    job = owned_job(job_id)
    if not job:
        return jsonify({"error": "Tarefa não encontrada.", "status": "not_found", "job_id": job_id}), 404

    # Os bytes só existem em memória; a BD guarda o resto
    with jobs_lock:
        live = dict(jobs.get(job_id) or {})
    if MULTIPROCESS:  # os bytes estão no processo que descarrega: ficam em job.json
        try:
            live = json.loads(_job_meta_path(job_id).read_text(encoding="utf-8"))
        except (OSError, ValueError):
            pass

    return jsonify({
        "id": job["id"],
        "status": job["status"],
        "percent": job["percent"],
        "speed": job.get("speed", ""),
        "eta": job.get("eta", ""),
        "title": job.get("title"),
        "filename": (job.get("files") or [None])[0],
        "files": job.get("files", []),
        "downloaded_bytes": live.get("downloaded_bytes"),
        "total_bytes": live.get("total_bytes"),
        "error": job.get("error"),
    })


@app.route("/api/file/<job_id>", methods=["GET"])
@require_jwt
def api_file(job_id):
    job = owned_job(job_id)
    if not job or job.get("status") != "done":
        return jsonify({"error": "Ficheiro não disponível no servidor."}), 404

    if found := job_file(job):
        return send_file(found, as_attachment=True, conditional=True,
                         download_name=safe_stem(found.stem) + found.suffix)
    app.logger.warning(f"Ficheiro em falta no job {job_id}: {job.get('file_path')!r}")
    refund_download(job_id)  # não chegou a ser entregue: não conta no limite
    return jsonify({"error": "O ficheiro já não existe no servidor."}), 404


@app.route("/api/qrcode", methods=["GET", "POST"])
@require_jwt
def api_qrcode():
    if request.method == "POST":
        data = request.get_json(silent=True) or {}
        url = (data.get("url") or "").strip()
        fmt = (data.get("format") or "png").strip().lower()
    else:
        url = (request.args.get("url") or "").strip()
        fmt = (request.args.get("format") or "png").strip().lower()

    if not url:
        return jsonify({"error": "Informe o texto ou link para o QR Code."}), 400
    if fmt not in ("png", "svg"):
        return jsonify({"error": "Formato inválido. Use 'png' ou 'svg'."}), 400
    try:
        billing.take_qr(get_db, g.current_user["id"], billing.plan_of(_db_run, g.current_user["id"]))
    except billing.LimitError as e:
        return limit_response(e)

    buf = io.BytesIO()

    if fmt == "svg":
        img = qrcode.make(url, image_factory=qrcode.image.svg.SvgPathImage)
        img.save(buf)
        buf.seek(0)
        return send_file(
            buf,
            mimetype="image/svg+xml",
            as_attachment=True,
            download_name="qrcode.svg",
        )

    qr = qrcode.QRCode(version=1, box_size=8, border=2)
    qr.add_data(url)
    qr.make(fit=True)
    img = qr.make_image()
    img.save(buf)  # funciona com Pillow ou com o motor PyPNG
    buf.seek(0)
    return send_file(
        buf,
        mimetype="image/png",
        as_attachment=True,
        download_name="qrcode.png",
    )


@app.cli.command("reset-password")
@click.argument("email")
@click.password_option("--password", prompt="Nova palavra-passe", confirmation_prompt="Repetir")
def reset_password_command(email, password):
    """Repõe a palavra-passe de um utilizador (não há envio de email)."""
    if not 8 <= len(password) <= 200:
        raise click.ClickException("A palavra-passe precisa de pelo menos 8 caracteres.")
    user = _db_run("SELECT app_id FROM users WHERE email = %s", (email.strip().lower(),), "one")
    if not user:
        raise click.ClickException("Utilizador não encontrado.")
    _set_password(user["app_id"], password)
    click.echo("Palavra-passe atualizada.")


billing.register(app, require_jwt, _db_run, storage_used)


def _server_health():
    try:
        free = f"{shutil.disk_usage(DOWNLOAD_DIR).free / 1024 ** 3:.1f} GB"
    except OSError:
        free = "?"
    return [("Versão do yt-dlp", yt_dlp.version.__version__), ("Espaço livre no disco", free)]


def cookie_target():
    """Onde guardar um cookies.txt novo: o que está a ser usado, ou o ficheiro por omissão."""
    return resolve_cookie_file() or BASE_DIR / "cookies.txt"


app.config["USAGE_SALT"] = hashlib.sha256(f"usage:{JWT_SECRET}".encode()).digest()
panel.register(app, _db_run, get_db, JWT_SECRET, _server_health, cookie_target)
appapi.register(app, require_jwt, _db_run, _password_matches, cookie_target)

# Inicializa tabelas + utilizador demo no arranque (não derruba o app se DB estiver offline)
if not IN_WORKER:
    init_db_and_demo_user()
_cleaned = (None, 0.0)  # (processo, quando)


def _background_scheduler():
    """Reserva para quando não há cron: corre junto com a limpeza."""
    try:
        scheduler.run(_db_run, get_db)
    except Exception:
        app.logger.exception("Falhou o agendador")


def start_cleanup():
    """Uma limpeza por processo, repetida de dez em dez minutos enquanto houver pedidos."""
    global _cleaned
    pid, at = _cleaned
    if pid != os.getpid() or time.monotonic() - at > 600:
        _cleaned = (os.getpid(), time.monotonic())
        threading.Thread(target=cleanup_old_downloads, daemon=True).start()
        threading.Thread(target=_background_scheduler, daemon=True).start()


_kicked_at = 0.0


def resume_jobs():
    """Retoma trabalhos cujo processo tenha sido encerrado."""
    global _kicked_at
    if time.monotonic() - _kicked_at > 30:
        _kicked_at = time.monotonic()
        workers.kick(DOWNLOAD_DIR, MAX_PARALLEL)


# No cPanel o servidor duplica o processo depois de carregar a aplicação: uma tarefa lançada
# aqui pode deixar a cópia bloqueada. Lá, a limpeza só arranca com o primeiro pedido.
if IN_WORKER:
    pass
elif MULTIPROCESS:
    app.before_request(start_cleanup)
    app.before_request(resume_jobs)
else:
    start_cleanup()
    app.before_request(start_cleanup)

if __name__ == "__main__":
    debug_mode = os.getenv("FLASK_DEBUG", "0") == "1"
    app.run(host="0.0.0.0", port=1066, debug=debug_mode)
