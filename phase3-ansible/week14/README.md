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
├── inventory/aws_ec2.yml
├── group_vars/all.yml
├── playbooks/site.yml
└── roles/os_baseline/
    ├── defaults/main.yml
    └── tasks/main.yml
```

## Prerequisites

- A disposable dev stack that is already provisioned and whose cloud-init completed.
- A Linux Ansible control node (WSL2 Ubuntu is suitable), Python 3.12+, Ansible Core 2.20.x for the version studied in Week 14, AWS CLI credentials, and the AWS Session Manager plugin.
- Ansible's `amazon.aws` collection, plus `boto3` and `botocore` on the control node. Install the collection with the included `requirements.yml`.
- An AWS identity with `ec2:DescribeInstances` for discovery, SSM session permissions for the target instances, and `s3:GetObject`, `s3:PutObject`, `s3:ListBucket`, `s3:DeleteObject`, and `s3:GetBucketLocation` for a dedicated S3 scratch bucket. Set `ANSIBLE_SSM_BUCKET` to that bucket name. Keep bucket versioning disabled/suspended and do not use the Terraform state bucket for module transfers.
- The EC2 instances need to be managed by SSM and able to reach SSM and S3. The current Terraform module attaches `AmazonSSMManagedInstanceCore` and the dev network has NAT.

The project currently uses Ubuntu 22.04, which provides Python 3.10 on the target. Confirm the AMI and Python facts before running the playbook.

## Practice sequence (about 108 minutes)

### 1. Set up the control node (15 min)

From WSL, change to this folder, create/activate a Python virtual environment, install the Ansible Core version you pinned for the tracker and the AWS Python SDK, then install the collection:

```bash
cd "/mnt/c/Project/Terraform/Complete DevOps/ecom-platform/phase3-ansible/week14"
python3 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install 'ansible-core==2.20.*' boto3 botocore
ansible-galaxy collection install -r requirements.yml
export AWS_PROFILE=default
export AWS_REGION=us-east-1
export ANSIBLE_SSM_BUCKET=your-dedicated-scratch-bucket
aws sts get-caller-identity
```

Use your real AWS profile name and scratch bucket name in your shell session. Keep credentials out of this folder and the repository.

### 2. Inspect Terraform outputs and discover inventory (15 min)

From the `ecom-platform` directory, inspect the values Terraform owns:

```bash
terragrunt -chdir=infra/terraform/envs/dev output -json
```

The sensitive output is only a Secrets Manager ARN, but do not save the full output in Git. Compare `nginx_instance_id` and `app_instance_ids` with the IDs returned by Ansible. The inventory filter is limited to running instances whose Name tag begins `dev-ecom-`; the groups are built from the real AWS `Role` and `Tier` tags.

Back in this folder:

```bash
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

Only do this in an environment you are willing to change. First inspect the plan and confirm that exactly the dev web EC2 instance is being replaced:

```bash
terragrunt -chdir=infra/terraform/envs/dev plan \
  -replace='module.compute.aws_instance.web'
```

If the plan contains only the intended replacement, apply the replacement:

```bash
terragrunt -chdir=infra/terraform/envs/dev apply \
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

The app environment is a whole stack, not a disposable Week 14-only fleet. Only run `terragrunt -chdir=infra/terraform/envs/dev destroy` if you intend to remove the entire dev VPC, EC2, NAT, RDS, and related resources. Do not destroy a shared or needed environment as part of this lab.

## Acceptance checklist

- [ ] Inventory contains only intended `dev-ecom-*` instances and groups them by actual `Role` and `Tier` tags.
- [ ] No literal IP appears in `inventory`, `playbooks`, or `roles`.
- [ ] `ansible all -m ansible.builtin.ping` returns `pong` for each intended host.
- [ ] Five playbook runs complete; runs 2–5 show `changed=0` on every host.
- [ ] Facts are referenced through `ansible_facts[...]`; no fact-injection deprecation warning appears.
- [ ] After the disposable web replacement, inventory discovers and pings the new EC2 instance without a manual host edit.
- [ ] The source-of-truth decision and the SSH-to-SSM adaptation are documented.
