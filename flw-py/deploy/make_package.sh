#!/bin/sh
# Cria flw-cpanel.zip só com o que a API precisa. Não leva .env, cookies, downloads nem fotos.
set -e
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
cp app.py billing.py mailer.py email_templates.py workers.py deploy/passenger_wsgi.py deploy/admin.py deploy/requirements.txt "$tmp/"
cp -R templates static "$tmp/"
find "$tmp" -name .DS_Store -delete
rm -f flw-cpanel.zip
(cd "$tmp" && zip -qr - .) > flw-cpanel.zip
rm -rf "$tmp"
unzip -l flw-cpanel.zip
