# Ansible – rebuild_2026

Ansible projects that configure the Linux VMs provisioned by
[`../01_terraform/`](../01_terraform/). One shared `ansible.cfg` and
inventory, one playbook per VM/VM-group under `playbooks/`.

| Playbook | Target | What it does |
|---|---|---|
| [`playbooks/common.yml`](playbooks/common.yml) | `all` (every Linux VM in the inventory) | Baseline setup, currently the `raphael` personal sudo account (`roles/raphael_user`) – run this first on any newly-added host |
| [`playbooks/k8s-cluster.yml`](playbooks/k8s-cluster.yml) | `HP1-k8s-cp01`/`cp02`/`HP3-k8s-cp03`, `HP2-k8s-w03`/`w04`/`HP3-k8s-w01`/`w02`/`HP1-longhorn01` | Formats+mounts the Longhorn data disk (`longhorn_nodes`), then bootstraps a 3-server/5-agent HA RKE2 cluster (roadmap item 4) |
| [`playbooks/seed01.yml`](playbooks/seed01.yml) | `HP1-seed01` (.33) | Installs the IaC/dev tooling used to operate this homelab: git, Terraform, Ansible, kubectl (+ `k` alias/completion), Helm, kubeconfig – for both `ubuntu` and `raphael` (`seed_kube_users`) |
| [`playbooks/update-all.yml`](playbooks/update-all.yml) | Every Linux VM + `proxmox_hosts` + `pbs_hosts` | `apt full-upgrade` + autoremove/autoclean everywhere, one host at a time; flags (never auto-reboots) hosts needing a reboot afterward |

Windows Server VMs (`HP1-dc01`, `HP2-dc02`) are configured manually, not via
Ansible – see their entries in `../01_terraform/vms.tf` /
`vms_hp2.tf` for why they're excluded from Terraform management too.
`HP3-pbs01` is the same story now (`vms_hp3.tf`), installed from the PBS ISO.

---

## Requirements

### Control node (your machine)
- Ansible 2.15+
- Python 3.8+
- SSH key-based access to the target hosts as `ubuntu`, with passwordless sudo

### Target VMs
- Ubuntu Server 24.04, provisioned via `../01_terraform/`
- Reachable on `192.168.10.0/24`

No `requirements.yml` is needed – every task here uses modules bundled with
the `ansible` package installed by `roles/seed_tools` (`apt`, `shell`,
`template`, `copy`, `systemd`, `command`, `slurp`, plus
`community.general.filesystem` and `ansible.posix.mount` for
`roles/longhorn_disk` – both ship in the full `ansible` metapackage, not
just `ansible-core`).

---

## Quick Start

```bash
cd 02_ansible

cp inventory/hosts.yml.example inventory/hosts.yml
# Fill in each host's ansible_host (real IPs – not secret on this internal
# network, but the file stays gitignored for consistency with the rest of
# this homelab's Ansible projects).

# 1. Baseline on every host first – creates the raphael user everywhere,
#    including hosts seed01.yml's kubectl setup will configure for it.
ansible-playbook playbooks/common.yml -i inventory/hosts.yml

# 2. Kubernetes cluster next – seed01.yml's kubeconfig step reads from it live.
ansible-playbook playbooks/k8s-cluster.yml -i inventory/hosts.yml

# 3. Dev tooling on the seed VM
ansible-playbook playbooks/seed01.yml -i inventory/hosts.yml
```

Re-running either playbook is safe – every install step is idempotent.

### Verify

```bash
# Kubernetes cluster
ssh ubuntu@192.168.10.36 \
  sudo /var/lib/rancher/rke2/bin/kubectl \
  --kubeconfig /etc/rancher/rke2/rke2.yaml get nodes -o wide

# Seed VM tooling (kubectl/helm already point at the cluster above)
ssh ubuntu@192.168.10.33 "git --version; terraform version; ansible --version; kubectl get nodes; helm version"

# raphael user + "k" alias, on any host
ssh raphael@192.168.10.33 "sudo -n true && echo sudo OK; k get nodes"
```

---

## Project Structure

```
02_ansible/
├── ansible.cfg                # remote_user=ubuntu, become=sudo, pipelining, fact caching
│
├── inventory/
│   ├── hosts.yml               # Real inventory (gitignored)
│   ├── hosts.yml.example       # Template – groups k8s_cp / k8s_workers / seed
│   ├── group_vars/all.yml      # rke2_version, cluster/service CIDRs, seed tool versions, raphael_ssh_public_key
│   └── host_vars/<host>/
│       └── vars.yml.example    # Per-node overrides (currently none needed)
│
├── playbooks/
│   ├── common.yml               # Baseline (raphael user) on every host -- run first
│   ├── k8s-cluster.yml          # RKE2 HA bootstrap (see header comment for ordering)
│   ├── seed01.yml               # Dev/IaC tooling on HP1-seed01
│   └── update-all.yml           # apt full-upgrade everywhere, incl. Proxmox/PBS hosts
│
└── roles/
    ├── raphael_user/             # Personal sudo account, every Linux VM
    │   └── tasks/main.yml
    ├── longhorn_disk/           # Format/mount the dedicated data disk (HP1-longhorn01 only)
    │   └── tasks/main.yml
    ├── rke2_server/             # Install/join RKE2 server; kubeconfig + kubectl on the node
    │   ├── tasks/{main,install_rke2}.yml
    │   ├── templates/config.yaml.j2
    │   └── handlers/main.yml
    ├── rke2_agent/              # Install RKE2 agent, join via cp01's token + URL
    │   ├── tasks/{main,install_rke2}.yml
    │   ├── templates/config.yaml.j2
    │   └── handlers/main.yml
    ├── seed_tools/              # git, Terraform, Ansible, kubectl (+ k alias), Helm + cluster kubeconfig
    │   ├── defaults/main.yml    # seed_kube_users: [ubuntu, raphael]
    │   └── tasks/{main,git,terraform,ansible,kubectl,helm,kubeconfig}.yml
    └── apt_upgrade/             # Full apt upgrade + cleanup, never reboots
        ├── defaults/main.yml
        ├── meta/main.yml
        ├── readme.md
        └── tasks/main.yml
```

---

## How the RKE2 HA bootstrap works

The `k8s_cp` play in `playbooks/k8s-cluster.yml` runs with `serial: 1`, so
control-plane hosts are handled one at a time, in inventory order:

1. **HP1-k8s-cp01** (`groups['k8s_cp'][0]`) installs standalone – its
   `config.yaml` has no `server:` line.
2. **HP1-k8s-cp02** fetches cp01's node-token live
   (`cat /var/lib/rancher/rke2/server/node-token`, delegated to cp01) and
   joins it via `https://<cp01_ip>:9345`.
3. Both **k8s_workers** hosts do the same token fetch + join as RKE2 agents.

The join token is never hardcoded or vaulted: RKE2 generates it fresh on
first install, and every joining node re-reads it live from cp01 each run.

`playbooks/seed01.yml` follows the same live-fetch principle for its
kubeconfig step: no cluster credentials are ever hand-copied or vaulted.

---

## Updating pinned versions

All in [`inventory/group_vars/all.yml`](inventory/group_vars/all.yml):

```yaml
rke2_version:         "v1.36.2+rke2r1"  # https://github.com/rancher/rke2/releases (ignore -rcN)
terraform_version:    "1.15.8"          # https://releases.hashicorp.com/terraform/
kubectl_minor_version: "v1.36"          # keep in step with rke2_version's minor
helm_version:         "v4.2.3"          # https://github.com/helm/helm/releases
```

Bump the pin and re-run the relevant playbook – every role compares the
installed version and upgrades in place.
