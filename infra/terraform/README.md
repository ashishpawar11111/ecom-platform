# E-commerce AWS infrastructure

This root composes the reusable `vpc`, `ec2`, and `rds` modules into a three-tier deployment:

`Internet -> Nginx EC2 (public subnet) -> Node.js EC2 instances (private subnets) -> RDS PostgreSQL (private subnets)`.

The main stack always uses an S3 backend with DynamoDB locking. It has no local-backend configuration.

On its first boot, Terraform-created instances configure this repository's actual runtime:

- Nginx serves the React build and reverse-proxies `/api/` and `/health` to private Node.js instances on port `3000`.
- Each Node.js instance installs Node 20, runs `npm ci --omit=dev`, and runs the Express API under `systemd` as `ecom-api`.
- RDS creates the `ecom` database. Its AWS-managed master secret is not supplied as a Terraform variable or written to source control. The app instance profile is granted read access to only that secret and creates `/etc/ecom-api.env` at boot.
- Instances use SSM Session Manager by default. A key pair is optional, and private keys must never be stored in this repository.

The bootstrapping scripts assume an Ubuntu 22.04 AMI and a publicly readable repository. Set `app_repository_url` to the repository you want to deploy and use an immutable release tag or commit for `app_git_ref` outside development. For a private source repository, build an AMI or use an artifact store and replace the `git clone` portions of the scripts; do not put a Git token in Terraform variables or user data.

If you set `instance_profile_name`, Terraform does not create its managed instance profiles. That profile must include `AmazonSSMManagedInstanceCore`; the API host also needs `secretsmanager:GetSecretValue` for the RDS secret ARN.

## Bootstrap remote state once

The recommended entry point is Terragrunt. The shared `terragrunt.hcl` creates and then uses the encrypted S3 backend `ecom-terraform-state-<AWS account ID>` and the `ecom-terraform-locks` DynamoDB lock table before it runs the environment. This keeps workload state remote from the first environment run:

```powershell
terragrunt --terragrunt-working-dir=infra/terraform/envs/dev init
terragrunt --terragrunt-working-dir=infra/terraform/envs/dev plan
```

`./backends` contains the corresponding reusable state resources for organizations that bootstrap state through a dedicated, already-remote Terraform foundation. Never run the workload root before remote state is initialized.

## Deploy an environment

1. `admin_cidr_blocks` is empty by default, so no SSH rule is created. Use SSM Session Manager for administration. Add a trusted `/32` public IP only if SSH is explicitly required; the applied value is shown in the `admin_cidr_blocks` output. The default AMI is Canonical's current Ubuntu 22.04 image resolved through AWS Systems Manager; set `ami_id` only when you need an approved custom AMI.
2. Set `app_repository_url`, `app_git_ref`, and (when DNS is ready) `domain_name` in `environments/<environment>.tfvars`. The supplied repository URL matches this project's `origin`; confirm it is the intended deployment source.
3. Confirm the selected VPC CIDR does not overlap existing networks and that the selected AWS account can create an Elastic IP, NAT gateway, EC2 roles, RDS, and Secrets Manager resources.
4. Initialize, plan, and apply:
2. Copy `backend.hcl.example` outside the repository, set its bucket and an environment-specific `key`, then initialize and apply:

```powershell
terraform -chdir=infra/terraform init -backend-config=C:/secure/backend.dev.hcl
terraform -chdir=infra/terraform plan -var-file=environments/dev.tfvars -out=dev.tfplan
terraform -chdir=infra/terraform apply dev.tfplan
terraform -chdir=infra/terraform output -json | Set-Content infra/ansible/inventory/tf_outputs.json
```

The `nginx_public_ip` output is an Elastic IP. Point the DNS A record for `domain_name` to it after the apply, then configure a TLS certificate (for example, Certbot on the Nginx host or an ACM certificate behind an ALB). Terraform intentionally does not obtain a public certificate before DNS ownership is established.

## Verify a deployment

Use Session Manager instead of opening SSH:

```powershell
aws ssm start-session --target (terraform -chdir=infra/terraform output -raw nginx_instance_id)
```

On an API host, inspect bootstrap and service logs:

```bash
sudo cat /var/log/ecom-api-bootstrap.log
sudo systemctl status ecom-api
curl http://127.0.0.1:3000/health/db
```

From the Nginx host or from the public endpoint:

```bash
curl -f http://127.0.0.1/health
curl -f http://127.0.0.1/api/products
```

`user_data` runs only when an instance is created. Use a release process (SSM, Ansible, CodeDeploy, or a new immutable instance/launch template) for later application updates; changing `app_git_ref` alone does not redeploy an existing EC2 instance.

## Important migration note

This Terraform stack deploys the API against private RDS, not the PostgreSQL server installed manually on the original all-in-one EC2 host. The RDS master username is `ecom_admin` and the database is `ecom`; the API receives these generated credentials at boot. Do not run the existing `rds-config` Ansible role against this stack without updating it: it assumes a Vault password and different RDS credentials.

Never commit `backend.*.hcl`, `.terraform/`, `*.tfstate*`, plans, or exported Terraform outputs.
