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
```
--------------------------------------------------------------------------------

## Installation using Docker

This production-style setup builds the API and frontend from this checkout and starts PostgreSQL, API, frontend, and Nginx together. The commands below install Docker Engine and the Docker Compose plugin on Ubuntu 22.04/24.04. The explicit Compose file avoids automatically loading the development override.

```bash
# Install Docker Engine from Docker's official Ubuntu repository
sudo apt-get update
sudo apt-get install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

sudo tee /etc/apt/sources.list.d/docker.sources > /dev/null <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF

sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo docker compose version
sudo docker run hello-world
```

Docker commands below run without `sudo`. Add your account to the Docker group, then sign out and reconnect so the new group membership takes effect. Membership in this group grants root-level privileges.

```bash
sudo usermod -aG docker "$USER"
```

After reconnecting, clone the app and create the Compose environment file in the repository root:

```bash
git clone https://github.com/ashishpawar11111/ecom-platform.git
cd ecom-platform
cp .env.example .env
```

Edit the root `.env` file and replace both password placeholders with the same strong value. Compose reads this file for the API and PostgreSQL containers, so run Compose commands from the repository root (the directory containing `docker-compose.yml`). Then build and start the stack:

```bash
docker compose -f docker-compose.yml up -d --build
```

The GitHub Actions deployment installs Docker Engine and the Compose plugin on an Ubuntu EC2 host if they are missing. On first deployment, it also creates a protected `.env` with a random database password if no PostgreSQL data volume already exists. It preserves this file for later deployments. If a database volume exists but `.env` is missing, restore the original credentials before deploying so the app does not lose database access.

Open `http://localhost/`. Nginx serves the built frontend on port `80` and proxies `/api/` and `/health` to the API. The API connects to the PostgreSQL container over the private Compose network. The API and PostgreSQL ports are published on the host for local diagnostics; on an EC2 host, do not allow inbound `3000` or `5432` in the security group.

Verify the services and endpoints:

```bash
docker compose -f docker-compose.yml ps
curl -f http://localhost/health
curl -f http://localhost/api/products
curl -f http://localhost/api/orders
```

View logs with `docker compose -f docker-compose.yml logs -f`. Stop the services with `docker compose -f docker-compose.yml down`; this preserves the PostgreSQL data volume. Do not add `-v` unless you intend to delete the database data.

For local API development outside Docker, use the separate API environment template from the API directory: `cd api && cp .env.example .env`. That file is not used by the Docker Compose stack above.

-------------------------------------------------------------------------

## GitHub Actions deployment steps

The `CI — ecom-api` workflow deploys to an **already-provisioned Ubuntu EC2 instance**. It builds and publishes the API image, then connects to the instance over SSH and deploys the Compose stack. It does not create the EC2 instance.

### 1. Provision the EC2 instance

- Use Ubuntu 22.04 or 24.04 and the default `ubuntu` login account.
- Assign a stable public address, preferably an Elastic IP.
- Select an EC2 key pair at launch and securely save its private `.pem` key.
- Configure network access so the GitHub Actions runner can reach TCP port `22`. GitHub-hosted runner IPs change; avoid opening SSH to `0.0.0.0/0`. For stable IP allowlisting, use a runner with a static IP or a self-hosted runner. See [GitHub's runner networking guidance](https://docs.github.com/en/actions/reference/runners/github-hosted-runners).
- The instance needs outbound internet access so it can clone the repository, install Docker when needed, and pull images.

The default Terragrunt EC2 configuration in this repository disables SSH and provisions a non-Docker app stack. This workflow expects an SSH-accessible Docker host, so use a compatible instance unless the workflow and infrastructure are intentionally changed together.

### 2. Add GitHub Actions secrets

In the repository, open **Settings → Secrets and variables → Actions → New repository secret**. Add:

| Secret name | Value |
| --- | --- |
| `EC2_HOST` | The EC2 instance's current public IPv4 address or public DNS name. |
| `EC2_SSH_KEY` | The full private PEM key matching the key pair selected at instance creation. |
| `AWS_ACCESS_KEY_ID` | AWS access key used by the workflow's final SSM parameter step. |
| `AWS_SECRET_ACCESS_KEY` | Matching AWS secret access key. |

The AWS identity needs permission to write `/ecom/image-tag` in `eu-west-2`. Keep the credentials in GitHub Secrets; never commit them or paste them into workflow logs. `GITHUB_TOKEN` is provided automatically for GHCR publishing; do not add it as a repository secret.

### 3. Run and verify the deployment

Push a change to `develop` that modifies `api/**`, `docker-compose.yml`, or this workflow file. The workflow runs API checks, publishes the API image, then deploys over SSH. The first deployment clones the repository under `/home/ubuntu/ecom-platform`, installs Docker Engine and Compose if missing, and creates a protected `.env` with a random database password when no PostgreSQL data volume exists. If a volume exists but `.env` is missing, restore the original credentials; the workflow stops to protect database access. Later deployments preserve the `.env` file and database volume.

After the workflow succeeds, open `http://<EC2 public address>/` and verify `http://<EC2 public address>/health`. Keep the EC2 address in `EC2_HOST` current if it changes.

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
sudo useradd --system --create-home --home-dir /home/ecom --shell /usr/sbin/nologin ecom
```

### 3. Clone the application and build the frontend

```bash
sudo git clone https://github.com/ashishpawar11111/ecom-platform.git /home/ecom-platform
sudo chown -R ecom:ecom /home/ecom-platform

sudo -u ecom npm ci --omit=dev --prefix /home/ecom-platform/api
sudo -u ecom npm ci --prefix /home/ecom-platform/frontend
sudo -u ecom npm run build --prefix /home/ecom-platform/frontend
```

The built site must exist at `/home/ecom-platform/frontend/dist/index.html`. The Nginx setup script checks for it before changing the active site.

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

sudo nano /etc/systemd/system/ecom-api.service

```ini
[Unit]
Description=Ecom Express API
After=network-online.target postgresql.service
Wants=network-online.target

[Service]
Type=simple
User=ecom
Group=ecom
WorkingDirectory=/home/ecom-platform/api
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

curl -f http://127.0.0.1  
curl -f http://127.0.0.1:3000/health/db
curl -f http://127.0.0.1:3000/api/products
```

If startup fails, inspect `sudo journalctl -u ecom-api -n 100 --no-pager` before configuring Nginx.

### 7. Configure Nginx for the built site

The Docker Nginx config uses Docker DNS names and is not suitable for this host install. The EC2 setup script serves the built frontend, removes Ubuntu's default welcome site, and proxies `/api/` and `/health` to the local API:

```bash
sudo APP_ROOT=/home/ecom-platform \
  API_UPSTREAM=127.0.0.1:3000 \
  SERVER_NAME=_ \
  bash /home/ecom-platform/scripts/configure-nginx-site.sh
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
cd /home/ecom-platform
sudo -u ecom git pull --ff-only
sudo -u ecom npm ci --omit=dev --prefix api
sudo -u ecom npm ci --prefix frontend
sudo -u ecom npm run build --prefix frontend
sudo systemctl restart ecom-api

curl -f http://127.0.0.1:3000/health
curl -f http://127.0.0.1/health
```

Nginx does not need a reload when only the frontend files or API code change. Before updating, record the current commit with `git rev-parse HEAD` so rollback is straightforward.

----------------------------------------------------------------------------------


## Deploy the AWS web infrastructure with Terraform

This deployment creates the VPC, public Nginx web server, private Node.js API server, and private PostgreSQL RDS database. The Terraform apply creates all AWS resources in one run. EC2 user data then installs the application and configures Nginx; the site can take several minutes to become available after Terraform reports that the apply is complete.

The commands below use Bash syntax (Git Bash, WSL, or Linux) and assume you run them from the repository root (`ecom-platform`). They use `infra/backends` to create the remote state bucket and DynamoDB lock table, then deploy the `dev` environment through Terragrunt.

### Prerequisites

- Install Terraform 1.6 or later, Terragrunt, and the AWS CLI.
- Configure AWS CLI credentials for an account that can create the listed AWS resources. If you use AWS IAM Identity Center, sign in first with `aws sso login`.
- Confirm which account the CLI will use with `aws sts get-caller-identity`. The account ID is used to name the S3 state bucket.

### 1. Create the remote state resources

Initialize and apply the backend stack. It creates an encrypted, versioned, public-access-blocked S3 bucket and a DynamoDB lock table in `us-east-1`.

```bash
account_id="$(aws sts get-caller-identity --query Account --output text)"
state_bucket="ecom-terraform-state-${account_id}"

terraform -chdir=infra/backends init
terraform -chdir=infra/backends plan -var="state_bucket_name=${state_bucket}" -var="aws_region=us-east-1"
terraform -chdir=infra/backends apply -var="state_bucket_name=${state_bucket}" -var="aws_region=us-east-1"
```

Review the plan before applying. S3 bucket names are global. If the name is already owned by someone else, choose another unique name and use it in step 2 as well. If the bucket is already yours or contains Terraform state, do not switch names or apply a duplicate create; reuse/import the existing bucket into this backend stack first. Keep `infra/backends/terraform.tfstate` safe; it tracks the bucket and lock table themselves.

### 2. Initialize the `dev` Terragrunt environment

The workload root is managed through Terragrunt. Its `remote_state` configuration generates the S3 backend block and selects the existing `dev/terraform.tfstate` key and `ecom-platform-tf-locks` table. Do not run `terraform -chdir=infra/terraform init -backend-config=backend.dev.hcl`: the Terraform source has no backend block, so Terraform ignores that option and initializes a local backend.

```bash
terragrunt --terragrunt-working-dir=infra/terraform/envs/dev init -reconfigure
terragrunt --terragrunt-working-dir=infra/terraform/envs/dev state list
```

Before continuing on an existing deployment, confirm that the state list and outputs refer to the deployed resources:

```bash
terragrunt --terragrunt-working-dir=infra/terraform/envs/dev state list
terragrunt --terragrunt-working-dir=infra/terraform/envs/dev output -json
```

`-reconfigure` selects the configured backend; it does not migrate state from a different key. Do not paste sensitive outputs into Git or public messages.

If `terragrunt state list` reports `No state file was found!` for an existing deployment, stop here and do not plan, apply, or destroy. The configured S3 key is empty; locate the previous state object or a valid backup first. Do not restore a local `.tfstate.backup` until its resource IDs match the live deployment.

### 3. Plan and deploy `dev`

```bash
terragrunt --terragrunt-working-dir=infra/terraform/envs/dev plan
terragrunt --terragrunt-working-dir=infra/terraform/envs/dev apply
```

The plan includes the VPC, NAT gateway, EC2 instances, RDS database, networking rules, and instance roles. Review it before applying. Terraform outputs the Nginx public IP and DNS name when the apply completes.

### 4. Wait for the web app and open it

EC2 user data continues after Terraform creates the instances. Wait a few minutes, then open the `nginx_public_ip` output in a browser using **HTTP**, for example `http://<nginx_public_ip>/`. The current user-data configuration serves HTTP on port 80; HTTPS requires a domain and a separate certificate/Nginx setup.

If the app is not ready after several minutes, connect to the Nginx instance with Systems Manager Session Manager and inspect `/var/log/ecom-web-bootstrap.log` and `/var/log/cloud-init-output.log`. The API instance log is `/var/log/ecom-api-bootstrap.log`; its service is `ecom-api`.

### Destroying resources

To remove the `dev` application infrastructure while retaining remote state, run `terragrunt --terragrunt-working-dir=infra/terraform/envs/dev destroy`. Keep the backend bucket and lock table as long as you need the state. Do not destroy `infra/backends` as routine cleanup: the bucket contains Terraform state, and its versioning means it must be deliberately emptied before AWS can delete it.
