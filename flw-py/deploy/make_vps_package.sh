#!/bin/sh
# Cria flw-vps.zip (sem .env, base de dados, cookies nem ficheiros de utilizadores).
set -e
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
mkdir "$tmp/flw-vps"
cp app.py billing.py mailer.py email_templates.py workers.py deploy/admin.py deploy/requirements.txt deploy/vps/wsgi.py deploy/vps/install.sh "$tmp/flw-vps/"
cp -R templates static "$tmp/flw-vps/"
find "$tmp" -name .DS_Store -delete
rm -f flw-vps.zip
(cd "$tmp" && zip -qr - flw-vps) > flw-vps.zip
rm -rf "$tmp"
unzip -l flw-vps.zip
