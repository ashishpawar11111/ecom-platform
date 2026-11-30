#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run this script with sudo so it can configure Nginx." >&2
  exit 1
fi

APP_ROOT="${APP_ROOT:-/opt/ecom-platform}"
API_UPSTREAM="${API_UPSTREAM:-127.0.0.1:3000}"
SERVER_NAME="${SERVER_NAME:-_}"
SITE_NAME="ecom-platform"

if ! command -v nginx >/dev/null 2>&1; then
  echo "Nginx is not installed. Install it first (for Ubuntu/Debian: apt-get install nginx)." >&2
  exit 1
fi

if [[ ! -s "${APP_ROOT}/frontend/dist/index.html" ]]; then
  echo "Built frontend not found at ${APP_ROOT}/frontend/dist/index.html." >&2
  echo "Run npm ci and npm run build in ${APP_ROOT}/frontend first." >&2
  exit 1
fi

install -d /etc/nginx/sites-available /etc/nginx/sites-enabled
cat >"/etc/nginx/sites-available/${SITE_NAME}" <<EOF
upstream ecom_api {
    server ${API_UPSTREAM} max_fails=3 fail_timeout=10s;
    keepalive 16;
}

server {
    listen 80 default_server;
    server_name ${SERVER_NAME};

    root ${APP_ROOT}/frontend/dist;
    index index.html;

    location = /health {
        proxy_pass http://ecom_api/health;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
    }

    location /api/ {
        proxy_pass http://ecom_api;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }

    location / {
        try_files \$uri \$uri/ /index.html;
    }
}
EOF

rm -f /etc/nginx/sites-enabled/default
ln -sfn "/etc/nginx/sites-available/${SITE_NAME}" "/etc/nginx/sites-enabled/${SITE_NAME}"
nginx -t

if systemctl is-active --quiet nginx; then
  systemctl reload nginx
else
  systemctl enable --now nginx
fi

echo "Nginx is serving ${APP_ROOT}/frontend/dist on port 80. API upstream: ${API_UPSTREAM}."
