# Week 15 — Testable roles with Molecule

This three-hour practice turns the Week 14 inventory and execution work into three reusable roles, then tests them at the right layer. The tracker allocates 72 minutes to pre-read and 108 minutes to the build; that build time includes setup and cleanup. It follows the Week 15 row in `Ansible_Phase3__Resources_Tracker.xlsx` (roles and Molecule) and uses this repository's Ubuntu EC2, SSM, and ecom-platform conventions.

## Fit with ecom-platform

The app currently runs as an Nginx web host, Node.js API EC2 instance(s), and PostgreSQL RDS. The Terraform EC2 module already installs Node.js and configures the `ecom-api` systemd service. The existing `k8s-node-prep` role is a separate future-cluster preparation role; it does not install Kubernetes or turn the live ecom API host into a cluster node.

Use one **separate, disposable Ubuntu EC2** for the real-host scenario. Do not converge `k8s-node-prep` on the running ecom API or web instance: disabling swap and changing kernel modules/sysctls are host-wide changes. Prefer a temporary instance in the ecom dev VPC, with an SSM instance profile and a dedicated tag such as `Role=week15-test`. Use the Week 14 SSM connection pattern and a narrowly filtered inventory. If you cannot provision a separate instance, stop before the real-host scenario; the container scenario is safe to complete on its own.

The test instance is only a node-preparation target. Do not install kubelet or join it to a cluster in this lab. The repo does not currently define an EKS or kubeadm cluster. The final kubeadm preflight is a local readiness check after installing a pinned kubeadm minor, not an application deployment.

## What is already in this Week 15 folder

This folder starts from the Week 14 scaffolding you copied: `ansible.cfg`, `requirements.yml`, SSM group variables, the `aws_ec2` inventory source, `playbooks/site.yml`, and a partial `roles/base_os` role. The inventory and playbook have been narrowed to instances tagged `Name=week15-*` and `Role=week15-test`; the playbook also requires exactly one match. This prevents a normal run from selecting the app's `dev-ecom-*` fleet.

The existing `base_os` role has defaults and tasks for chrony, auditd, a sysctl, and PAM limits. Its service tasks can be skipped in the container scenario with `base_os_manage_services: false`; the real EC2 run keeps the default `true`. The `roles/base_os/molecule/container` directory exists but has no scenario files yet. The `container_runtime` and `k8s_node_prep` roles, their argument specs, and the EC2 Molecule scenario still need to be added. Continue from these files; do not copy the Week 14 playbook or its broad `dev-ecom-*` inventory filter over them.

## Pre-read (about 72 min)

Read these before building. The book reference in the tracker is to Jeff Geerling's *Ansible for DevOps*, Chapter 13, “Testing and CI for Ansible Content”; use it for test strategy only, since its Molecule examples predate the current driver packaging.

- [Installing kubeadm (20 min)](https://kubernetes.io/docs/setup/production-environment/tools/kubeadm/install-kubeadm/) — CRI, swap behavior, and per-minor package repositories.
- [Molecule releases (20 min)](https://github.com/ansible/molecule/releases) — check the current major and driver/verifier changes.
- [Role reuse and argument specs (17 min)](https://docs.ansible.com/projects/ansible/latest/playbook_guide/playbooks_reuse_roles.html) — defaults vs vars, dependencies, and role argument validation.
- *Ansible for DevOps*, Chapter 13, “Testing and CI for Ansible Content” (15 min) — use for test-strategy ideas only; the current driver syntax has changed. The [example repository](https://github.com/geerlingguy/ansible-for-devops) identifies the Molecule example under Chapter 13.
- [Molecule plugins releases (stretch)](https://github.com/ansible-community/molecule-plugins/releases) — driver packages and their separate dependencies.

Before starting implementation, answer the tracker’s three prompts in your notes: which kernel behaviors a container cannot test; how an unplanned containerd or kubelet upgrade can desynchronize a node and how to pin packages without blocking security fixes indefinitely; and why Docker Engine alone is not a kubeadm CRI dependency.

## Prerequisites and setup (10 min)

- WSL2 Ubuntu or another Linux Ansible control node; Python 3.12+ for the Week 14 Ansible Core 2.20 environment.
- Docker Engine for the container scenario.
- AWS credentials and the AWS CLI for the Molecule EC2 scenario. Its driver normally connects over SSH, so use a reachable subnet and restrict TCP/22 to the control node's current public IP (/32), or configure an approved SSM connection. For direct `ansible-playbook playbooks/site.yml` runs through this folder's inventory, the test instance must be SSM managed and `ANSIBLE_SSM_BUCKET` must name the dedicated transfer bucket from [Week 14](../week14/README.md).
- A deliberate cost limit: create only one `t3.small` test instance, reuse the existing dev network, and terminate the instance at the end. Do not create a NAT gateway, EIP, RDS, or a second VPC for this lab.

From this directory, prepare an isolated control-node environment:

```bash
cd /mnt/c/Project/Terraform/Complete\ DevOps/ecom-platform/phase3-ansible/week15
python3.12 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install 'ansible-core==2.20.*' boto3 botocore molecule ansible-lint
```

`requirements.yml` is already present from Week 14 and currently contains `amazon.aws` 12.0.0 plus `ansible.posix`. Review it and add `community.docker` at a version supported by the selected Molecule Docker plugin. Pin the versions you resolve; the EC2 Molecule driver may also require an AWS collection, so include the collection named by that driver's current documentation.

Install Molecule's current Docker and EC2 drivers from `molecule-plugins` (the old standalone driver packages can conflict), plus the Ansible collections used by the roles:

```bash
python -m pip install 'molecule-plugins[docker,ec2]'
ansible-galaxy collection install -r requirements.yml
ansible --version
molecule --version
docker info
```

Record the exact Molecule and `molecule-plugins` versions in `requirements.txt` after confirming they install together. Molecule and its drivers change independently; do not copy a pre-6 `molecule.yml` or a `molecule-ec2` install command from an old tutorial. Keep credentials, SSH keys, vault passwords, and generated inventories out of Git.

## Target layout

The first files below already exist. Complete the missing pieces while keeping this isolated Week 15 layout. For any new role, put its scenario in place before writing its tasks so the expected behavior guides the implementation.

```text
week15/
├── ansible.cfg
├── requirements.yml
├── requirements.txt
├── inventory/
│   ├── aws_ec2.yml                 # filtered to the single Week 15 tag
│   └── group_vars/all.yml          # SSM connection variables
├── playbooks/site.yml
├── roles/
│   ├── base_os/{defaults,meta,tasks}/
│   │   └── molecule/container/     # directory exists; add scenario files
│   ├── container_runtime/{defaults,meta,tasks}/
│   └── k8s_node_prep/{defaults,meta,tasks,molecule/ec2}/
```

Keep these roles inside `phase3-ansible/week15`. Do not edit the production playbooks or the existing roles under `ansible/` and `infra/ansible/` for this exercise.

## Build sequence (108 min, including setup and cleanup)

### 1. Write the scenarios first (18 min)

For `base_os`, create `roles/base_os/molecule/container/molecule.yml` and its converge and verify playbooks. Use the current Docker driver from `molecule-plugins`. Target one pinned Ubuntu image, run as root, and enable only the privileges needed by the test. Set `base_os_manage_services: false` in this scenario because the test container does not run systemd. This scenario checks role argument validation, rendered files, and idempotence; it must not claim to test real kernel state.

For the real-host layer, create an `ec2` scenario for `k8s_node_prep` (and converge the other two roles in that scenario's `converge.yml`). The Molecule EC2 driver provides its own one-host scenario inventory, so its `converge.yml` can use `hosts: all` within that scenario. Configure it to create **one** Ubuntu test instance, tag it `Name=week15-molecule-test` and `Role=week15-test`, use the smallest suitable instance type, and destroy it in Molecule's teardown. Set subnet and region through environment variables. The standalone `ansible.cfg` inventory uses SSM and filters on both tags; it is for direct `site.yml` runs, not the EC2 driver's generated scenario inventory. Restrict SSH ingress to the control node if using SSH; never open port 22 to `0.0.0.0/0`.

Write verification expectations before implementation:

- Container scenario: the role creates its managed configuration; the file content and permissions match the declared variables; the second converge reports `changed=0`.
- EC2 scenario: after the role run and a reboot, `swapon --show` is empty, `overlay` and `br_netfilter` are loaded, and `net.ipv4.ip_forward` plus both bridge netfilter sysctls are `1`. Containerd is active and its effective config selects `SystemdCgroup = true`.
- EC2 scenario: Molecule destroys the test instance even when a verify step fails. Keep cleanup in the sequence and confirm it in AWS after the run.

Molecule's idempotence action converges a second time and checks Ansible's change report. Do not replace that with only a syntax check or a hand-written assertion that the task file exists.

### 2. Build the role contracts (8 min)

For `base_os`, retain the existing `defaults/main.yml` and `tasks/main.yml`, and add `meta/argument_specs.yml`. Create `defaults`, `meta/argument_specs.yml`, and `tasks/main.yml` for the two missing roles. Define only supported inputs in defaults and validate them through each role's argument spec. Keep tunable values out of task bodies. Use fully qualified module names and `ansible_facts[...]` for facts.

Document each role's purpose and boundaries in `meta/main.yml` or a short role README. Keep dependencies explicit; do not rely on a task having run earlier just because the master playbook currently lists roles in a particular order.

### 3. Implement `base_os` (16 min)

Review and complete the existing convergent tasks for:

1. Require a supported Debian-family target.
2. Install and enable `chrony` and `auditd`.
3. Persist the selected kernel sysctl with `ansible.posix.sysctl`.
4. Set a PAM `nofile` limit in a clearly named file under `/etc/security/limits.d/`.

Template or copy configuration with explicit owner, group, and mode. Explain in a task comment that PAM limits affect new login sessions, not already-running systemd services such as `ecom-api`. Run the container scenario now; fix file content, argument validation, and idempotence before moving on.

### 4. Implement `container_runtime` (15 min)

Install **containerd**, not Docker Engine, as the Kubernetes CRI runtime. Generate or manage `/etc/containerd/config.toml`, configure the CRI runtime's `SystemdCgroup` option to `true`, notify a handler when configuration changes, then enable and start containerd. Make the config logic match the containerd major version installed on the test image; inspect `containerd config default` rather than assuming an old TOML plugin path.

The role must not install Docker on a Kubernetes node. Docker Engine does not implement CRI by itself; it needs the separate `cri-dockerd` adapter. Keep Docker on the control node solely as the local Molecule container driver.

### 5. Implement `k8s_node_prep` (18 min)

Implement tasks to:

1. Turn swap off for the current boot and comment active swap entries in `/etc/fstab` without damaging unrelated lines.
2. Load `overlay` and `br_netfilter` now and persist them in `/etc/modules-load.d/`.
3. Persist and apply `net.bridge.bridge-nf-call-iptables=1`, `net.bridge.bridge-nf-call-ip6tables=1`, and `net.ipv4.ip_forward=1`.
4. Install neither kubelet nor kubeadm as part of this role; this role prepares the OS only.

Use idempotent Ansible modules where available. For a command needed to inspect or disable swap, define `changed_when` and `failed_when` so a clean second run is reported accurately. Run `ansible-lint --profile production` after confirming that profile is supported by your installed version.

### 6. Wire the playbook and run the container layer (10 min)

Update the existing `playbooks/site.yml` to apply all three roles in order to the `week15_test` inventory group. Its dynamic inventory filter requires both `Name=week15-*` and `Role=week15-test`; the play also asserts there is exactly one matching instance. Do not change the play to `hosts: all` or restore the Week 14 `dev-ecom-*` filter.

```bash
cd roles/base_os
molecule test -s container
cd ../..
ansible-lint --profile production roles playbooks
ansible-playbook --syntax-check playbooks/site.yml
```

If the container scenario is green, inspect its verify output and confirm it makes no claim about swap, loaded kernel modules, or the host kernel's sysctl state.

### 7. Run and verify the single-EC2 layer (13 min plus reboot time)

Set scenario-specific AWS values in the current shell. Reuse the dev VPC and choose a subnet reachable from the control node (or reachable through SSM if you configure the driver for SSM); do not reuse the Terraform state bucket for Ansible file transfers.

```bash
export AWS_REGION=us-east-1
export MOLECULE_EC2_SUBNET_ID=<dev-subnet-id>
```

Use the actual variables required by your selected EC2 driver version. If you use the direct SSM inventory instead of the driver's SSH connection, attach an SSM instance profile and export `ANSIBLE_SSM_BUCKET` to the existing dedicated Week 14 bucket. Review the driver's creation parameters before the first run. Confirm exactly one test instance will be created and tagged before allowing the privileged converge. Then run:

```bash
cd roles/k8s_node_prep
molecule test -s ec2
cd ../..
```

The scenario must reboot the host before final verification. Express the checks below as Ansible command/assert tasks in `roles/k8s_node_prep/molecule/ec2/verify.yml`; Molecule runs that playbook before its final destroy action, so the instance is still available. These are the equivalent commands to check on the test host, not shell lines to paste directly into the YAML file:

```bash
swapon --show
lsmod | grep -E '^(overlay|br_netfilter) '
sysctl net.ipv4.ip_forward net.bridge.bridge-nf-call-iptables net.bridge.bridge-nf-call-ip6tables
systemctl is-active containerd
grep -n 'SystemdCgroup = true' /etc/containerd/config.toml
```

An empty first command and successful checks for the remaining four are the expected result. Install a pinned kubeadm minor from its matching `pkgs.k8s.io` repository only after recording the OS preparation result. Run the matching `kubeadm` preflight check as a readiness check; do not run `kubeadm init` or join a cluster. If preflight needs a runtime endpoint, pass containerd's CRI socket explicitly. The Molecule EC2 driver generally connects over SSH; the standalone Week 15 inventory remains SSM based. Keep SSH restricted to the control node, or adapt the driver to your approved SSM workflow.

## Break-it / recovery

In the container scenario, add a deliberately non-idempotent `shell` task without `creates` or `changed_when: false`. Run it from the role directory and capture the failure:

```bash
cd roles/base_os
molecule idempotence -s container
cd ../..
```

Replace it with a state-based module or correct change reporting, then rerun the scenario.

On the EC2 scenario, remove the managed modules-load file and reboot the throwaway host. Verify that the reboot check catches missing persistence. Restore the role, rerun Molecule, and confirm the file, loaded modules, and sysctls survive reboot. Never perform this break-it step on the ecom web/API hosts.

### Stretch: pin the Kubernetes node packages

Add version-pin and `apt-mark hold` tasks for containerd and, after adding it from a pinned `pkgs.k8s.io` minor repository, kubelet and kubeadm. Add an EC2 scenario check that records installed versions, simulates or attempts an available package upgrade, and proves the held versions do not move. Document the explicit maintenance step that unholds, upgrades, validates, and re-holds the packages so security updates still have a planned path.

## Cleanup

Let the `molecule test -s ec2` run (started from `roles/k8s_node_prep`) finish its destroy action. If it was interrupted, inspect the AWS console/CLI for `Role=week15-test` and terminate only the instance created for this scenario.

1. Confirm no test EC2, EIP, security group, key pair, or scratch resources remain. Do not delete the shared VPC, NAT gateway, RDS database, Terraform state bucket, or resources tagged for the ecom application.
2. Remove the local virtual environment and temporary inventory when finished:

   ```bash
   deactivate
   cd /mnt/c/Project/Terraform/Complete\ DevOps/ecom-platform/phase3-ansible/week15
   rm -rf .venv inventory/.cache
   unset MOLECULE_EC2_SUBNET_ID ANSIBLE_SSM_BUCKET
   ```

3. Keep installed Ansible collections if you will use them again. Delete the SSM scratch bucket only if you created it for this lab, verified it contains no needed objects, and it is not versioned. Keep secrets and live inventory output out of the repository.

The ecom-platform dev app remains unchanged. Destroy that stack only when you intend to remove its whole VPC, NAT, EC2, RDS, and related resources.

## Acceptance checklist

- [ ] Three roles have defaults, task files, documented boundaries, and argument specs.
- [ ] `base_os` container scenario passes verification and Molecule idempotence.
- [ ] `container_runtime` uses containerd with `SystemdCgroup = true`; it does not install Docker on the node.
- [ ] One disposable EC2 is converged and rebooted; swap remains off, required modules load, and required sysctls persist.
- [ ] The pinned kubeadm minor's preflight check passes without initializing or joining a cluster.
- [ ] `molecule test` cleans up the EC2 instance; no test cloud resources remain.
- [ ] `ansible-lint --profile production` and playbook syntax check pass; the live ecom-platform app was not a target.

## References

- [Kubernetes: Installing kubeadm](https://kubernetes.io/docs/setup/production-environment/tools/kubeadm/install-kubeadm/) — CRI, swap persistence, and per-minor package repositories.
- [Kubernetes: Container runtimes](https://kubernetes.io/docs/setup/production-environment/container-runtimes/) — CRI and matching systemd cgroup configuration.
- [Ansible: Reusing roles and argument validation](https://docs.ansible.com/projects/ansible/latest/playbook_guide/playbooks_reuse_roles.html).
- [Molecule: Test a role](https://docs.ansible.com/projects/molecule/getting-started-roles/) and [installation](https://docs.ansible.com/projects/molecule/installation/).
- [Molecule driver plugins](https://github.com/ansible-community/molecule-plugins) — Docker and EC2 plugins are packaged separately from Molecule's core.
- [Jeff Geerling's Ansible for DevOps examples](https://github.com/geerlingguy/ansible-for-devops) — Chapter 13 contains the book's Molecule example; use the testing ideas, not its older driver syntax.
