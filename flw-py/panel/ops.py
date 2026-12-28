"""Cópias de segurança, cookies do YouTube e estado do servidor."""
import os
import re
from datetime import datetime

from flask import abort, request, send_file

import appapi
import scheduler
import store


def routes(panel):
    db = panel.db

    @panel.route("/backups", "backups")
    def backups():
        files = sorted(scheduler.BACKUP_DIR.glob("flw-*.tar.gz"), reverse=True)
        rows = [{"name": f.name, "size": f"{f.stat().st_size / 1048576:.1f} MB",
                 "date": datetime.fromtimestamp(f.stat().st_mtime).strftime("%d/%m/%Y %H:%M")} for f in files]
        return panel.page("backups", "backups", rows=rows, config=store.get(db, "backup"),
                          free=scheduler.free_space_mb())

    @panel.route("/backups/config", "backups", methods=("POST",))
    def backup_config():
        config = store.get(db, "backup")
        frequency = request.form.get("frequency")
        store.put(db, "backup", {
            **config, "frequency": frequency if frequency in ("off", "daily", "weekly") else "off",
            "hour": max(0, min(23, request.form.get("hour", 3, type=int))),
            "keep": max(1, min(90, request.form.get("keep", 7, type=int))),
            "include_uploads": request.form.get("include_uploads") == "1"})
        panel.audit("cópias programadas", frequency)
        return panel.done("backups", "Programação guardada.")

    @panel.route("/backups/run", "backups", methods=("POST",))
    def backup_run():
        try:
            name = scheduler.backup(db, panel.connect, store.get(db, "backup")["include_uploads"])
        except OSError as error:
            panel.app.logger.exception("Falhou a cópia de segurança")
            return panel.done("backups", f"Não foi possível criar a cópia: {error.strerror}", "error")
        panel.audit("cópia criada", name)
        return panel.done("backups", f"Cópia {name} criada.")

    # A cópia tem os dados de todos: só o proprietário a descarrega.
    @panel.route("/backups/<name>", "owner")
    def backup_download(name):
        path = scheduler.BACKUP_DIR / name
        if not re.fullmatch(r"flw-\d{8}-\d{6}\.tar\.gz", name) or not path.is_file():
            abort(404)
        panel.audit("cópia descarregada", name)
        return send_file(path, as_attachment=True)

    @panel.route("/server", "system")
    def server():
        target = panel.cookie_target()
        age = None
        if target.is_file():
            age = (datetime.now() - datetime.fromtimestamp(target.stat().st_mtime)).days
        bot = db("SELECT COUNT(*) AS n FROM download_jobs WHERE status = 'error' AND error LIKE %s "
                 "AND updated_at > NOW() - INTERVAL 1 DAY", ("%not a bot%",), "one")["n"]
        return panel.page(
            "server", "server", health=panel.health(), age=age, bot=bot,
            script=len(os.getenv("COOKIES_UPLOAD_TOKEN", "")) >= 32,
            errors=db("SELECT url, error, updated_at FROM download_jobs WHERE status = 'error' "
                      "ORDER BY updated_at DESC LIMIT 50", (), "all"))

    @panel.route("/errors", "system")
    def errors():
        return server()

    @panel.route("/server/cookies", "owner", methods=("POST",))
    def cookies_upload():
        upload = request.files.get("file")
        data = upload.read(appapi.MAX_COOKIES_BYTES + 1) if upload else b""
        problem = "Ficheiro demasiado grande." if len(data) > appapi.MAX_COOKIES_BYTES \
            else appapi.valid_cookie_file(data)
        if problem:
            return panel.done("server", problem, "error")
        appapi.save_cookies(panel.cookie_target(), data)
        panel.audit("cookies atualizados")
        return panel.done("server", "Cookies atualizados.")

    @panel.route("/server/run", "system", methods=("POST",))
    def scheduler_run():
        result = scheduler.run(db, panel.connect)
        if result is None:
            return panel.done("server", "O agendador já está a correr.", "info")
        return panel.done("server", f"Agendador executado: {result['emails']} email(s) enviados"
                          + (f", cópia {result['backup']}." if result["backup"] else "."))
