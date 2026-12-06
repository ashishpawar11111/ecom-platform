# Week 14 — Dynamic inventory and host baseline

This is a self-contained practice for the Week 14 build in `Ansible_Phase3__Resources_Tracker.xlsx`. It discovers the existing e-commerce dev EC2 hosts by AWS tags, groups them by `Role` and `Tier`, connects through Systems Manager, then converges a small Linux baseline.

## Why this is adapted to this app

The e-commerce Terraform stack uses private API instances, SSM Session Manager, and no SSH ingress by default. Its current outputs are named `nginx_instance_id`, `app_instance_ids`, and `app_private_ips`; the tracker’s sample output name `app_server_ips` does not match this project. The `amazon.aws.aws_ec2` plugin is used here to discover the actual EC2 tags and instance IDs. Compare its inventory to the Terraform outputs so you can spot stale state or unexpected hosts.

The tracker’s SSH host-key replacement test cannot run over SSM because SSM does not use SSH host keys. This lab tests the equivalent trust-boundary question: after replacing a disposable host, does refreshed inventory target the new instance ID, without a manual inventory edit? If you need the exact SSH fingerprint exercise, use a separate SSH-enabled lab; do not open SSH or disable host-key checking on this application stack for this exercise.

Use an already-running disposable `dev` environment. The supplied dev configuration includes a NAT gateway, RDS, and an Elastic IP. Do not create another copy just for this lab. The break-it step below replaces the web instance only: replacing an API instance can leave the current Nginx upstream configuration pointing at its former private IP.

## Lab layout

```text
week14/
├── ansible.cfg
├── requirements.yml
├── inventory/
│   ├── aws_ec2.yml
│   └── group_vars/all.yml
├── playbooks/site.yml
└── roles/os_baseline/
    ├── defaults/main.yml
    └── tasks/main.yml
```

## Prerequisites

- A disposable dev stack that is already provisioned and whose cloud-init completed.
- A Linux Ansible control node (WSL2 Ubuntu is suitable), Python 3.12+, Ansible Core 2.20.x for the version studied in Week 14, AWS CLI credentials, and the AWS Session Manager plugin.
- Ansible's `amazon.aws` and `ansible.posix` collections, plus `boto3` and `botocore` on the control node. Install the collections with the included `requirements.yml`.
- An AWS identity with `ec2:DescribeInstances` for discovery, SSM session permissions for the target instances, and `s3:GetObject`, `s3:PutObject`, `s3:ListBucket`, `s3:DeleteObject`, and `s3:GetBucketLocation` for a dedicated S3 scratch bucket. Set `ANSIBLE_SSM_BUCKET` to that bucket name. Keep bucket versioning disabled/suspended and do not use the Terraform state bucket for module transfers.
- The EC2 instances need to be managed by SSM and able to reach SSM and S3. The current Terraform module attaches `AmazonSSMManagedInstanceCore` and the dev network has NAT.

The project currently uses Ubuntu 22.04, which provides Python 3.10 on the target. Confirm the AMI and Python facts before running the playbook.

## Practice sequence (about 108 minutes)

### 1. Set up the control node (15 min)

From WSL, change to this folder, create/activate a Python virtual environment, install the Ansible Core version you pinned for the tracker and the AWS Python SDK, then install the collection:

```bash
sudo git clone -b develop https://github.com/ashishpawar11111/ecom-platform.git
cd ecom-platform/phase3-ansible/week14
sudo apt update
sudo apt install -y software-properties-common
sudo add-apt-repository -y universe
sudo apt update
sudo apt install python3-venv
python3 -m venv .venv
sudo chown -R "$(id -u):$(id -g)" .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install 'ansible-core==2.20.*' boto3 botocore
ansible-galaxy collection install -r requirements.yml
#To Download AWS CLI
sudo apt update
sudo apt install -y curl unzip
curl -fsSL https://awscli.amazonaws.com/v2/install.sh -o /tmp/awscliv2-install.sh
sudo bash /tmp/awscliv2-install.sh --system
aws --version

# Configure AWS for this shell session.
# Attach role SSMroleforec2discoveryforw14practicle custom role created by me on aws. Go to actions on the EC2 using as ansible node and attach the role.
unset AWS_PROFILE
export AWS_REGION=us-east-1
aws sts get-caller-identity
```

Create a dedicated scratch bucket once, if you have not already created one. Save its printed name; the timestamp makes a new name on each run, so do not repeat the creation commands on later logins:

```bash
export ANSIBLE_SSM_BUCKET="ecom-ansible-ssm-$(aws sts get-caller-identity --query Account --output text)-$(date +%s)"
aws s3api create-bucket --bucket "$ANSIBLE_SSM_BUCKET" --region "$AWS_REGION"
aws s3api put-public-access-block \
  --bucket "$ANSIBLE_SSM_BUCKET" \
  --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
echo "$ANSIBLE_SSM_BUCKET"
```

After logging out or opening a new shell, reactivate `.venv`, set `AWS_REGION`, and export `ANSIBLE_SSM_BUCKET` to the name of that existing bucket. If you no longer have the name, find it in S3 or list buckets with the `ecom-ansible-ssm-<account-id>-` prefix. Do not create a new bucket just to restore the environment variable. If this control node is EC2 with an attached IAM role, leave `AWS_PROFILE` unset and do not configure long-lived access keys. Keep credentials out of this folder and the repository.

The Session Manager plugin is a system executable used by Ansible's SSM connection; installing Python packages in `.venv` does not install it. On an Ubuntu control node, install the package for the machine architecture (the `uname -m` output is usually `x86_64` or `aarch64`):

```bash
case "$(uname -m)" in
  x86_64) plugin_arch=ubuntu_64bit ;;
  aarch64|arm64) plugin_arch=ubuntu_arm64 ;;
  *) echo "Unsupported architecture: $(uname -m)" >&2; exit 1 ;;
esac
curl -fsSLo /tmp/session-manager-plugin.deb \
  "https://s3.amazonaws.com/session-manager-downloads/plugin/latest/${plugin_arch}/session-manager-plugin.deb"
sudo dpkg -i /tmp/session-manager-plugin.deb
command -v session-manager-plugin
session-manager-plugin
```

The last command should report that the plugin was installed successfully. It can be run while `.venv` is active because `dpkg` installs the executable system-wide. Install it on the Ansible control node, not on the managed application instances. [AWS's Ubuntu/Debian installation guide](https://docs.aws.amazon.com/systems-manager/latest/userguide/install-plugin-debian-and-ubuntu.html) has separate packages for x86_64 and ARM64.

The SSM connection variables are in `inventory/group_vars/all.yml`, next to the dynamic inventory source. Ansible loads group variables relative to the inventory source or playbook path; keeping this file under `inventory/group_vars` ensures `ansible_connection: amazon.aws.aws_ssm` is applied to the discovered hosts.

On Linux, the `awscli` apt package may not be available from the configured repositories. AWS CLI is only needed for the `aws sts get-caller-identity` convenience check; the Ansible AWS plugins use `boto3`. If you want the CLI on Ubuntu, use the official AWS CLI v2 installer:

```bash
sudo apt update
sudo apt install -y curl unzip
curl -fsSL https://awscli.amazonaws.com/v2/install.sh -o /tmp/awscliv2-install.sh
sudo bash /tmp/awscliv2-install.sh --system
aws --version
```

With an EC2 instance role and no AWS profile selected, the identity check can also use the installed Python SDK:

```bash
python -c 'import boto3; print(boto3.client("sts", region_name="us-east-1").get_caller_identity()["Arn"])'
```

### 2. Inspect Terraform outputs and discover inventory (15 min)

From the `ecom-platform` directory, inspect the values Terraform owns:

```bash
terragrunt --terragrunt-working-dir infra/terraform/envs/dev output -json
```

The sensitive output is only a Secrets Manager ARN, but do not save the full output in Git. Compare `nginx_instance_id` and `app_instance_ids` with the IDs returned by Ansible. The inventory filter is limited to running instances whose Name tag begins `dev-ecom-`; the groups are built from the real AWS `Role` and `Tier` tags.

Back in this folder:

```bash
# First to update the infra details
cd home/ubuntu/ecom-platform/phase3-ansible/week14
ansible-galaxy collection install -r requirements.yml
ansible-galaxy collection list ansible.posix
ansible-playbook playbooks/site.yml

ansible-inventory --graph
ansible-inventory --list
```

Expect groups such as `role_nginx`, `role_nodejs`, `tier_web`, and `tier_app`. Confirm only the intended dev web/API hosts appear. Inventory cache is disabled so a refresh sees replacements.

### 3. Prove connectivity (10 min)

```bash
ansible all -m ansible.builtin.ping
```

The ping module must return `pong` for each intended host. Resolve SSM/IAM/S3/network problems before changing host configuration.

### 4. Read and explain the tasks before applying (15 min)

Review `roles/os_baseline/tasks/main.yml` and `playbooks/site.yml`. Explain what each task changes and why rerunning it should converge. The playbook accesses facts with `ansible_facts['os_family']` and the `ansible.cfg` setting disables bare fact injection.

The ulimit task writes a PAM limits file for login sessions. It does not change limits on existing systemd services such as `ecom-api`; that distinction is intentional and should be part of your notes.

### 5. Apply and prove idempotence (25 min)

```bash
#!/bin/bash
ANSIBLE_INJECT_FACTS_AS_VARS=false ansible-playbook playbooks/site.yml
for run in 2 3 4 5; do
  ANSIBLE_INJECT_FACTS_AS_VARS=false ansible-playbook playbooks/site.yml
done
```

The first run may report changes. Runs 2–5 should report `changed=0` for every host. There should be no `INJECT_FACTS_AS_VARS` deprecation warning.

Inspect the resulting state as well as the Ansible recap:

```bash
ansible all -m ansible.builtin.command -a 'systemctl is-active chrony'
ansible all -m ansible.builtin.command -a 'sysctl -n net.ipv4.tcp_syncookies'
ansible all -m ansible.builtin.command -a 'cat /etc/security/limits.d/90-ecom-platform.conf'
```

Run the no-literal-IP acceptance scan from this folder:

```bash
grep -RnE '([0-9]{1,3}\.){3}[0-9]{1,3}' inventory playbooks roles
```

It should return no matches. The only source of target selection is dynamic inventory.

### 6. Break it and recover safely (20 min)

Only do this in an environment you are willing to change. First check that the active state tracks the existing fleet and database resources:

```bash
terragrunt --terragrunt-working-dir infra/terraform/envs/dev state list
```

At minimum, expect `module.compute.aws_instance.web`, `module.compute.aws_instance.app[0]`, `module.rds.aws_db_subnet_group.main`, `module.rds.aws_db_parameter_group.postgres`, and `module.rds.aws_db_instance.main`. If any are missing while the matching AWS resources exist, stop and reconcile the AWS account/backend/state before continuing.

Then inspect the plan and confirm that exactly the dev web EC2 instance is being replaced:

```bash
terragrunt --terragrunt-working-dir infra/terraform/envs/dev plan \
  -replace='module.compute.aws_instance.web'
```

Stop without applying if the plan includes any other create, replace, or destroy action. In particular, an `AlreadyExists` error for the RDS subnet or parameter group means the active Terraform state does not match the AWS resources; first verify the AWS account, Terragrunt backend key, and state entries. Do not delete those RDS groups to make the apply pass.

If the plan contains only the intended web instance replacement, apply it:

```bash
terragrunt --terragrunt-working-dir infra/terraform/envs/dev apply \
  -replace='module.compute.aws_instance.web'
```

Then rerun `ansible-inventory --graph` and `ansible all -m ansible.builtin.ping` without editing inventory. Confirm that the new EC2 instance is discovered and configured. This validates SSM identity refresh; it is not the tracker’s SSH host-key test.

The practice folder uses live EC2 inventory without cache. As an optional stretch, enable caching temporarily, demonstrate the stale result after replacement, then clear the cache and document the recovery.

### 7. Record the decision and clean up (8 min)

Write a short Week 14 decision record in your learning notes:

- Inventory source of truth: AWS EC2 tags; Terraform outputs are the cross-check.
- Why this fits the app’s private, SSM-managed nodes.
- The trust boundary: write access to tags can change which hosts receive privileged Ansible tasks.
- Why SSM replacement does not produce an SSH host-key warning, and how this lab verifies the replacement instead.

The app environment is a whole stack, not a disposable Week 14-only fleet. Only run `terragrunt --terragrunt-working-dir infra/terraform/envs/dev destroy` if you intend to remove the entire dev VPC, EC2, NAT, RDS, and related resources. Do not destroy a shared or needed environment as part of this lab.

#### Local control-node cleanup

The local control-node setup does not create EC2 or other infrastructure. To remove only the Week 14 Python virtual environment:

```bash
deactivate
cd "/mnt/c/Project/Terraform/Complete DevOps/ecom-platform/phase3-ansible/week14"
rm -r .venv
unset ANSIBLE_SSM_BUCKET
```

The `amazon.aws` collection is installed in Ansible's user collection directory and can be kept for later weeks. Remove it only if you do not plan to reuse it. Ansible normally deletes its SSM transfer objects after each run; check the dedicated scratch bucket before removing it. Delete that bucket only if it was created for this lab and has no other contents. Never remove the Terraform state bucket as part of Week 14 cleanup.

The AWS dev stack is separate from the local virtual environment and remains running after local cleanup. Destroy the dev stack only if the whole environment is disposable and you intend to remove its EC2, VPC, NAT, RDS, and related resources.

## Acceptance checklist

- [ ] Inventory contains only intended `dev-ecom-*` instances and groups them by actual `Role` and `Tier` tags.
- [ ] No literal IP appears in `inventory`, `playbooks`, or `roles`.
- [ ] `ansible all -m ansible.builtin.ping` returns `pong` for each intended host.
- [ ] Five playbook runs complete; runs 2–5 show `changed=0` on every host.
- [ ] Facts are referenced through `ansible_facts[...]`; no fact-injection deprecation warning appears.
- [ ] After the disposable web replacement, inventory discovers and pings the new EC2 instance without a manual host edit.
- [ ] The source-of-truth decision and the SSH-to-SSM adaptation are documented.
