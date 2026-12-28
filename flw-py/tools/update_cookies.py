#!/usr/bin/env python3
"""Envia para o servidor os cookies do YouTube/Google do teu navegador. Corre no TEU computador.

    pip install yt-dlp
    export FLW_COOKIES_TOKEN=...   # o mesmo que COOKIES_UPLOAD_TOKEN no .env do servidor
    python3 update_cookies.py --browser firefox --profile NOME_DO_PERFIL

Estes cookies dão acesso à conta: usa um perfil do navegador só com uma conta Google secundária.
Só seguem os cookies do YouTube e da Google; os dos outros sites nunca saem do computador.

Para repetir todas as semanas (macOS/Linux, `crontab -e`, segunda às 10h):
    0 10 * * 1  FLW_COOKIES_TOKEN=... /usr/bin/python3 /caminho/update_cookies.py --browser firefox
"""
import argparse
import http.cookiejar
import os
import sys
import tempfile
import urllib.error
import urllib.request

DOMAINS = ("youtube.com", "google.com", "googlevideo.com")


def wanted(domain: str) -> bool:
    domain = domain.lstrip(".").lower()
    return any(domain == d or domain.endswith("." + d) for d in DOMAINS)


def netscape(cookies) -> bytes:
    """Texto em formato cookies.txt, só com os domínios permitidos."""
    jar = http.cookiejar.MozillaCookieJar()
    for cookie in cookies:
        if wanted(cookie.domain):
            jar.set_cookie(cookie)
    if not len(jar):
        raise SystemExit("Não há cookies do YouTube neste perfil. Entra no youtube.com nele primeiro.")
    with tempfile.TemporaryDirectory() as folder:  # privada e apagada logo a seguir
        path = os.path.join(folder, "cookies.txt")
        jar.save(path, ignore_discard=True, ignore_expires=True)
        with open(path, "rb") as handle:
            return handle.read()


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--browser", required=True, help="firefox, chrome, edge, brave, safari…")
    parser.add_argument("--profile", help="perfil do navegador (recomendado: um só para isto)")
    parser.add_argument("--server", default="https://api.twoceansmining.ao")
    args = parser.parse_args()
    token = os.getenv("FLW_COOKIES_TOKEN", "")
    if len(token) < 32:
        sys.exit("Define FLW_COOKIES_TOKEN (pelo menos 32 caracteres).")
    if not args.server.startswith("https://") and not args.server.startswith("http://localhost"):
        sys.exit("Só envio por https.")
    from yt_dlp.cookies import extract_cookies_from_browser

    data = netscape(extract_cookies_from_browser(args.browser, args.profile))
    request = urllib.request.Request(
        args.server.rstrip("/") + "/api/tools/cookies", data=data, method="POST",
        headers={"Authorization": f"Bearer {token}", "Content-Type": "text/plain"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            print(response.read().decode())
    except urllib.error.HTTPError as error:
        sys.exit(f"O servidor recusou ({error.code}): {error.read().decode()[:200]}")


if __name__ == "__main__":
    main()
