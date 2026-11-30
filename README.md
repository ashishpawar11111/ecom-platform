# ecom-platform

A 3-tier e-commerce application built as a DevOps learning project across 6 phases.

## Architecture

```
┌──────────┐    ┌──────────┐    ┌──────────┐
│  React   │───▶│  Express │───▶│ Postgres │
│ Frontend │    │   API    │    │    DB    │
└──────────┘    └──────────┘    └──────────┘
```

## Quick Start

```bash
# Clone and start the full stack
git clone https://github.com/ashishpawar11111/ecom-platform.git
cd ecom-platform
cp .env.example .env
# Replace both password placeholders in .env with the same strong value.
docker compose -f docker-compose.yml up -d --build

# Verify
curl http://localhost/health
curl http://localhost/api/products
```
----------------------------------------------------------------------------

## Installation using Docker

This production-style setup builds the API and frontend from this checkout and starts PostgreSQL, API, frontend, and Nginx together. Docker Engine and the Docker Compose plugin are required. The explicit Compose file avoids automatically loading the development override.

```bash
git clone https://github.com/ashishpawar11111/ecom-platform.git
cd ecom-platform
sudo cp .env.example .env
```

Edit `.env` and replace both password placeholders with the same strong value. Then build and start the stack:

```bash
docker compose -f docker-compose.yml up -d --build
```

Open `http://localhost/`. Nginx serves the built frontend on port `80` and proxies `/api/` and `/health` to the API. The API connects to the PostgreSQL container over the private Compose network. The API and PostgreSQL ports are published on the host for local diagnostics; on an EC2 host, do not allow inbound `3000` or `5432` in the security group.

Verify the services and endpoints:

```bash
docker compose -f docker-compose.yml ps
curl -f http://localhost/health
curl -f http://localhost/api/products
curl -f http://localhost/api/orders
```

View logs with `docker compose -f docker-compose.yml logs -f`. Stop the services with `docker compose -f docker-compose.yml down`; this preserves the PostgreSQL data volume. Do not add `-v` unless you intend to delete the database data.

-------------------------------------------------------------------------

## Manual EC2 installation

These steps install the frontend, API, and PostgreSQL on one Ubuntu EC2 host. They use the host's Nginx service, not the Docker-specific `frontend/nginx.conf`. For the Terraform deployment with a separate private API and RDS, use [the Terraform guide](infra/terraform/README.md) instead.

### 1. Create the EC2 instance

Use Ubuntu 22.04 or 24.04 LTS, preferably `t3.small` or larger, with a 20–30 GB encrypted gp3 root volume. Allow inbound SSH (`22`) only from your IP, or administer the host with AWS Systems Manager Session Manager. Allow HTTP (`80`) and HTTPS (`443`) from the internet. Do not expose PostgreSQL (`5432`) or the API (`3000`) publicly.

For a long-lived deployment, allocate and associate an Elastic IP. Point your domain's DNS A record at it before enabling HTTPS.

### 2. Connect and install packages

Connect using your SSH key or Session Manager, then install the host packages:

```bash
sudo apt update
sudo apt upgrade -y
sudo apt install -y git nginx postgresql postgresql-contrib curl ca-certificates openssl

curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt install -y nodejs

node --version
npm --version
```

Create the service account:

```bash
sudo useradd --system --create-home --shell /usr/sbin/nologin ecom
```

### 3. Clone the application and build the frontend

```bash
sudo git clone https://github.com/ashishpawar11111/ecom-platform.git /opt/ecom-platform
sudo chown -R ecom:ecom /opt/ecom-platform

sudo -u ecom npm ci --omit=dev --prefix /opt/ecom-platform/api
sudo -u ecom npm ci --prefix /opt/ecom-platform/frontend
sudo -u ecom npm run build --prefix /opt/ecom-platform/frontend
```

The built site must exist at `/opt/ecom-platform/frontend/dist/index.html`. The Nginx setup script checks for it before changing the active site.

### 4. Create the local PostgreSQL database

Generate a strong password containing only hexadecimal characters; use the same value in the SQL command and API environment file below:

```bash
openssl rand -hex 32
sudo -u postgres psql
```

At the `psql` prompt, replace `<generated-password>` with the generated value:

```sql
CREATE USER ecom_user WITH PASSWORD '<generated-password>';
CREATE DATABASE ecom OWNER ecom_user;
\q
```

The API creates its tables and initial products at startup; no separate migration command is needed.

### 5. Configure the API environment

Create `/etc/ecom-api.env` and use the same generated password:

```bash
sudo nano /etc/ecom-api.env
```

```ini
NODE_ENV=production
PORT=3000
DB_HOST=127.0.0.1
DB_PORT=5432
DB_NAME=ecom
DB_USER=ecom_user
DB_PASSWORD=<generated-password>
```

Secure the file so only root and the API service group can read it:

```bash
sudo chown root:ecom /etc/ecom-api.env
sudo chmod 640 /etc/ecom-api.env
```

Do not copy a Docker `.env` file as-is: Docker uses `DB_HOST=postgres`, while this single-host setup uses `127.0.0.1`.

### 6. Run the API with systemd

Create `/etc/systemd/system/ecom-api.service`:

```ini
[Unit]
Description=Ecom Express API
After=network-online.target postgresql.service
Wants=network-online.target

[Service]
Type=simple
User=ecom
Group=ecom
WorkingDirectory=/opt/ecom-platform/api
EnvironmentFile=/etc/ecom-api.env
ExecStart=/usr/bin/node src/index.js
Restart=always
RestartSec=5
NoNewPrivileges=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
```

Start the service and verify the API and database locally:

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now ecom-api
sudo systemctl status ecom-api --no-pager

curl -f http://127.0.0.1:3000/health
curl -f http://127.0.0.1:3000/health/db
curl -f http://127.0.0.1:3000/api/products
```

If startup fails, inspect `sudo journalctl -u ecom-api -n 100 --no-pager` before configuring Nginx.

### 7. Configure Nginx for the built site

The Docker Nginx config uses Docker DNS names and is not suitable for this host install. The EC2 setup script serves the built frontend, removes Ubuntu's default welcome site, and proxies `/api/` and `/health` to the local API:

```bash
sudo APP_ROOT=/opt/ecom-platform \
  API_UPSTREAM=127.0.0.1:3000 \
  SERVER_NAME=_ \
  bash /opt/ecom-platform/scripts/configure-nginx-site.sh
```

For a domain, replace `_` with the domain and any `www` name, separated by spaces, for example `SERVER_NAME="shop.example.com www.shop.example.com"`. The script runs `nginx -t` and reloads Nginx only after the config passes.

Verify the site and API through Nginx:

```bash
curl -f http://127.0.0.1/
curl -f http://127.0.0.1/health
curl -f http://127.0.0.1/api/products
curl -f http://127.0.0.1/api/orders
```

Then open `http://EC2_PUBLIC_IP/` in a browser. If the Welcome page remains, check that the default site is gone and the app site is enabled:

```bash
ls -l /etc/nginx/sites-enabled
sudo nginx -t
sudo systemctl status nginx --no-pager
```

### 8. Enable HTTPS

After DNS resolves to the Elastic IP, install Certbot and request a certificate for your domain:

```bash
sudo apt install -y certbot python3-certbot-nginx
sudo certbot --nginx -d shop.example.com -d www.shop.example.com
sudo certbot renew --dry-run
```

### 9. Deploy future application updates

```bash
cd /opt/ecom-platform
sudo -u ecom git pull --ff-only
sudo -u ecom npm ci --omit=dev --prefix api
sudo -u ecom npm ci --prefix frontend
sudo -u ecom npm run build --prefix frontend
sudo systemctl restart ecom-api

curl -f http://127.0.0.1:3000/health
curl -f http://127.0.0.1/health
```

Nginx does not need a reload when only the frontend files or API code change. Before updating, record the current commit with `git rev-parse HEAD` so rollback is straightforward.

## Phase Map

| Phase | Weeks  | Focus                           |
|-------|--------|---------------------------------|
| 1     | 1–7    | Containerised App + CI          |
| 2     | 8–13   | Terraform IaC                   |
| 3     | 14–16  | Ansible Configuration Mgmt      |
| 4     | 17–24  | Kubernetes + GitOps + SRE       |
| 5     | 25–28  | Splunk Observability            |
| 6     | 29–32  | Security, Vault, Backstage IDP  |

## Development

```bash
docker compose up          # uses override for dev mode
npm test --prefix api      # run API tests
```
