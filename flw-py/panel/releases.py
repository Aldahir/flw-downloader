"""Versões da app: envio do APK, notas de cada versão e verificação de atualizações."""
import hashlib
import re
import zipfile
from datetime import datetime
from pathlib import Path

from flask import abort, jsonify, render_template, request, send_from_directory

import store

from .site import context, markdown

RELEASES_DIR = Path(__file__).resolve().parent.parent / "releases"
MAX_UPLOAD = 250 * 1024 * 1024
# Processador -> (colunas na tabela, pasta das bibliotecas dentro do APK)
ABIS = {"arm64-v8a": ("arm64", "lib/arm64-v8a/"), "armeabi-v7a": ("arm32", "lib/armeabi-v7a/")}
FILE_NAME = re.compile(r"flw-downloader-[0-9.]+-(arm64-v8a|armeabi-v7a)\.apk")


def _published(db):
    return db("SELECT * FROM app_releases WHERE published = 1 ORDER BY build DESC", (), "all")


def _files(release):
    """Os APK de uma versão, por processador."""
    return {abi: {"file": release[f"{p}_file"], "sha256": release[f"{p}_sha256"], "size": release[f"{p}_size"]}
            for abi, (p, _) in ABIS.items() if release[f"{p}_file"]}


def _store_apk(upload, abi, version):
    """Guarda o APK com o nome da versão; devolve (nome, sha256, tamanho) ou levanta ValueError."""
    name = f"flw-downloader-{version}-{abi}.apk"
    RELEASES_DIR.mkdir(exist_ok=True)
    partial = RELEASES_DIR / (name + ".part")
    try:
        upload.save(partial)
        try:
            with zipfile.ZipFile(partial) as apk:
                names = apk.namelist()
        except zipfile.BadZipFile:
            raise ValueError("Esse ficheiro não é um APK.") from None
        if "AndroidManifest.xml" not in names or not any(n.startswith(ABIS[abi][1]) for n in names):
            raise ValueError(f"Esse ficheiro não é o APK para {abi}.")
        digest = hashlib.sha256()
        with open(partial, "rb") as handle:
            for chunk in iter(lambda: handle.read(1 << 20), b""):
                digest.update(chunk)
        size = partial.stat().st_size
        partial.replace(RELEASES_DIR / name)
        return name, digest.hexdigest(), size
    finally:
        partial.unlink(missing_ok=True)


def public_routes(app, db):
    @app.route("/api/app/version", methods=["GET"])
    def api_app_version():
        """A versão mais recente para o processador pedido. Sem sessão: serve antes de entrar."""
        store.ensure(db)
        abi = request.args.get("abi", "arm64-v8a")
        owner = store.get(db, "about")["owner"]
        for release in _published(db):
            if apk := _files(release).get(abi):
                return jsonify({
                    "version": release["version"], "build": release["build"], "owner": owner,
                    "released": release["released_at"].date().isoformat(),
                    "url": f"/download/{apk['file']}", "sha256": apk["sha256"], "size": apk["size"],
                    "notes_url": f"/versoes/{release['version']}"})
        return jsonify({"version": None, "build": 0, "owner": owner})

    def page(version=None):
        data = context(db)
        releases = _published(db)
        if version:
            releases = [r for r in releases if r["version"] == version]
            if not releases:
                abort(404)
        about = store.get(db, "about")
        return render_template(
            "versions.html", about=about, description=markdown(about["description"]), single=version,
            releases=[{**r, "html": markdown(r["notes"]), "files": _files(r),
                       "date": store.to_local(r["released_at"])} for r in releases], **data)

    @app.route("/versoes", methods=["GET"])
    def versions():
        return page()

    @app.route("/versoes/<version>", methods=["GET"])
    def version_notes(version):
        return page(version)

    @app.route("/download/<name>", methods=["GET"])
    def download_apk(name):
        store.ensure(db)
        # Só o que pertence a uma versão publicada pode ser descarregado.
        if not FILE_NAME.fullmatch(name) or not any(
                name in (r["arm64_file"], r["arm32_file"]) for r in _published(db)):
            abort(404)
        return send_from_directory(RELEASES_DIR, name, as_attachment=True,
                                   mimetype="application/vnd.android.package-archive")


def routes(panel):
    db = panel.db

    # Quem publica um APK escolhe o que os utilizadores instalam: só o proprietário.
    @panel.route("/releases", "owner")
    def releases():
        rows = db("SELECT * FROM app_releases ORDER BY build DESC", (), "all")
        edit = request.args.get("edit", type=int)
        return panel.page("releases", "releases", rows=[{**r, "files": _files(r)} for r in rows],
                          editing=next((r for r in rows if r["id"] == edit), None),
                          about=store.get(db, "about"), year=datetime.now().year)

    @panel.route("/releases/about", "owner", methods=("POST",))
    def release_about():
        owner = request.form.get("owner", "").strip()[:120]
        if not owner:
            return panel.done("releases", "Indica o proprietário.", "error")
        store.put(db, "about", {"owner": owner, "description": request.form.get("description", "")[:20_000]})
        panel.audit("sobre a app alterado", owner)
        return panel.done("releases", "Informação guardada.")

    @panel.route("/releases/upload", "owner", methods=("POST",))
    def release_save():
        version = request.form.get("version", "").strip()
        build = request.form.get("build", type=int)
        if not re.fullmatch(r"\d{1,3}\.\d{1,3}\.\d{1,3}", version) or not build or build < 1:
            return panel.done("releases", "A versão é como 1.2.0 e o número de compilação é positivo.", "error")
        current = db("SELECT * FROM app_releases WHERE version = %s", (version,), "one")
        clash = db("SELECT version FROM app_releases WHERE build = %s", (build,), "one")
        if clash and clash["version"] != version:
            return panel.done("releases", f"A compilação {build} já é da versão {clash['version']}.", "error")
        values = dict(current or {})
        try:
            for abi, (prefix, _) in ABIS.items():
                upload = request.files.get(prefix)
                if upload and upload.filename:
                    name, sha, size = _store_apk(upload, abi, version)
                    values.update({f"{prefix}_file": name, f"{prefix}_sha256": sha, f"{prefix}_size": size})
        except ValueError as error:
            return panel.done("releases", str(error), "error")
        except OSError as error:
            panel.app.logger.exception("Falhou o envio do APK")
            return panel.done("releases", f"Não foi possível guardar o ficheiro: {error.strerror}", "error")
        published = int(request.form.get("published") == "1")
        if published and not (values.get("arm64_file") or values.get("arm32_file")):
            return panel.done("releases", "Para publicar, a versão precisa de um APK.", "error")
        row = (build, request.form.get("notes", "")[:50_000], published,
               *[values.get(k) for k in ("arm64_file", "arm64_sha256", "arm64_size",
                                         "arm32_file", "arm32_sha256", "arm32_size")])
        if current:
            db("UPDATE app_releases SET build=%s, notes=%s, published=%s, arm64_file=%s, arm64_sha256=%s, "
               "arm64_size=%s, arm32_file=%s, arm32_sha256=%s, arm32_size=%s WHERE id=%s", (*row, current["id"]))
        else:
            db("INSERT INTO app_releases (build, notes, published, arm64_file, arm64_sha256, arm64_size, "
               "arm32_file, arm32_sha256, arm32_size, version, released_at) "
               "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)", (*row, version, store.now()))
        panel.audit("versão guardada", f"{version} ({build}){' publicada' if published else ''}")
        return panel.done("releases", f"Versão {version} guardada{' e publicada' if published else ''}.")

    @panel.route("/releases/delete", "owner", methods=("POST",))
    def release_delete():
        row = db("SELECT * FROM app_releases WHERE id = %s", (request.form.get("id", type=int),), "one")
        if row:
            for apk in _files(row).values():
                (RELEASES_DIR / apk["file"]).unlink(missing_ok=True)
            db("DELETE FROM app_releases WHERE id = %s", (row["id"],))
            panel.audit("versão apagada", row["version"])
        return panel.done("releases", "Versão apagada.")
