#!/bin/bash
# Instala ou actualiza a API num VPS Ubuntu 24.04. Pode ser corrido várias vezes.
#   sudo DOMAIN=api.exemplo.com bash install.sh [/caminho/base.sql]
set -euo pipefail

[ "$(id -u)" = 0 ] || { echo "Corra com sudo."; exit 1; }
: "${DOMAIN:?Indique o domínio: sudo DOMAIN=api.exemplo.com bash install.sh}"
SRC="$(cd "$(dirname "$0")" && pwd)"
SQL="${1:-}"
APP=/opt/flw
[ -z "$SQL" ] || [ -f "$SQL" ] || { echo "Ficheiro SQL não encontrado: $SQL"; exit 1; }

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y python3-venv ffmpeg mariadb-server nginx certbot python3-certbot-nginx openssl curl
systemctl enable --now mariadb nginx

id flw >/dev/null 2>&1 || useradd --system --home-dir "$APP" --shell /usr/sbin/nologin flw
mkdir -p "$APP"
cp "$SRC"/{app.py,billing.py,mailer.py,email_templates.py,workers.py,admin.py,wsgi.py,requirements.txt} "$APP/"
cp -R "$SRC"/templates "$SRC"/static "$APP/"

[ -x "$APP/.venv/bin/python" ] || python3 -m venv "$APP/.venv"
"$APP/.venv/bin/pip" install --upgrade pip
"$APP/.venv/bin/pip" install --upgrade -r "$APP/requirements.txt" "gunicorn>=23"

# Segredos gerados aqui no servidor; uma instalação já feita mantém os seus.
if [ ! -f "$APP/.env" ]; then
  DB_PASS="$(openssl rand -hex 24)"
  (umask 077; cat > "$APP/.env" <<EOF
FLASK_DEBUG=0
JWT_SECRET_KEY=$(openssl rand -hex 32)
IP_SECRET=$(openssl rand -hex 32)
DB_HOST=127.0.0.1
DB_PORT=3306
DB_NAME=flw
DB_USER=flw
DB_PASSWORD=$DB_PASS
DOWNLOAD_TTL_HOURS=6
MAX_PARALLEL=5
YTDLP_JS_RUNTIME=deno
# Email (reposição de palavra-passe): smtps://utilizador:palavra-passe@servidor:465
SMTP_URL=
MAIL_FROM=
# Pagamentos
PAYMENT_ENTITY=
PAYMENT_REFERENCE=
PAYMENT_IBAN=
PAYMENT_BANK_NAME=
PAYMENT_MULTICAIXA=
EOF
  )
fi
DB_PASS="$(sed -n 's/^DB_PASSWORD=//p' "$APP/.env")"
# Por stdin, para a palavra-passe não aparecer na lista de processos.
mariadb <<EOF
CREATE DATABASE IF NOT EXISTS flw CHARACTER SET utf8mb4;
CREATE USER IF NOT EXISTS 'flw'@'localhost' IDENTIFIED BY '$DB_PASS';
CREATE USER IF NOT EXISTS 'flw'@'127.0.0.1' IDENTIFIED BY '$DB_PASS';
GRANT ALL PRIVILEGES ON flw.* TO 'flw'@'localhost';
GRANT ALL PRIVILEGES ON flw.* TO 'flw'@'127.0.0.1';
EOF

if [ -n "$SQL" ]; then
  TABLES="$(mariadb -N -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='flw'")"
  if [ "$TABLES" = 0 ]; then
    mariadb flw < "$SQL"
  else
    echo "A base 'flw' já tem $TABLES tabelas: o SQL NÃO foi importado."
  fi
fi

chown -R flw:flw "$APP"

# Um só processo com várias threads: a fila de downloads vive na memória do processo.
cat > /etc/systemd/system/flw-api.service <<EOF
[Unit]
Description=API FLW Downloader
After=network-online.target mariadb.service
Wants=network-online.target

[Service]
User=flw
WorkingDirectory=$APP
ExecStart=$APP/.venv/bin/gunicorn --bind 127.0.0.1:1066 --workers 1 --threads 16 --timeout 600 wsgi:application
Restart=on-failure
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=full
ProtectHome=true

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable flw-api
systemctl restart flw-api

# Só na primeira vez: o certbot altera este ficheiro para pôr o HTTPS.
if [ ! -f /etc/nginx/sites-available/flw-api ]; then
  cat > /etc/nginx/sites-available/flw-api <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name $DOMAIN;
    client_max_body_size 1g;

    location / {
        proxy_pass http://127.0.0.1:1066;
        proxy_set_header Host \$host;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header X-Forwarded-Host \$host;
        proxy_read_timeout 600s;
        proxy_send_timeout 600s;
    }
}
EOF
  ln -sf /etc/nginx/sites-available/flw-api /etc/nginx/sites-enabled/flw-api
fi
nginx -t
systemctl reload nginx

sleep 5
curl -fsS http://127.0.0.1:1066/api/health; echo
echo
echo "API instalada. Quando o DNS de $DOMAIN apontar para este servidor, ligue o HTTPS:"
echo "  sudo certbot --nginx -d $DOMAIN --redirect"
