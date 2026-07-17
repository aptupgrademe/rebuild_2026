# 01_terraform

Terraform module that provisions the initial HP1 homelab VMs on Proxmox VE via
the [bpg/proxmox](https://registry.terraform.io/providers/bpg/proxmox/latest)
provider. Each VM is cloned from an Ubuntu Server cloud image and configured
with a static IP through cloud-init — no manual installer steps required.

## VMs

| Name           | Role                                | IP            | RAM  | Disk  |
|----------------|--------------------------------------|---------------|------|-------|
| HP1-dc01       | AD / DNS / Root CA                   | 192.168.10.31 | 4 GB | 60 GB |
| HP1-gitlab01   | GitLab / Container Registry          | 192.168.10.32 | 8 GB | 120 GB|
| HP1-seed01     | Dev VM (Ansible, kubectl, tooling)   | 192.168.10.33 | 4 GB | 60 GB |
| HP1-vault01    | Secrets management (phase 2)         | 192.168.10.34 | 2 GB | 40 GB |
| HP1-icinga01   | Monitoring                           | 192.168.10.35 | 4 GB | 60 GB |
| HP1-k8s-cp01   | RKE2 control plane                   | 192.168.10.36 | 8 GB | 80 GB |
| HP1-k8s-cp02   | RKE2 control plane                   | 192.168.10.37 | 8 GB | 80 GB |

VM IDs are `100 + <last IP octet>` (131-137) — Proxmox requires `vm_id >= 100`.
CPU core counts are sane defaults per role (see `vms.tf`) — adjust in the
`locals.vms` map if needed.

## Prerequisites

- A Proxmox VE API token with permission to create VMs and download files
  (`PVEVMAdmin` + `PVEDatastoreAdmin`, or equivalent).
- Network access from the Proxmox node to the Ubuntu cloud image URL
  (`cloud-images.ubuntu.com`).
- An SSH key pair to log into the provisioned VMs.

## Usage

```bash
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars: API URL, API token, node name, SSH key

terraform init
terraform plan
terraform apply
```

`terraform.tfvars` holds real credentials and must never be pushed to the
public GitHub remote — see the repository-level `.githooks/pre-push` hook,
which blocks pushes containing files matching that pattern to any
`github.com` remote. It is safe to commit to the internal remote (`origin`).

## Notes

- The Ubuntu Server ISO stored locally on HP1 is not used by this module;
  cloud-init provisioning clones a cloud image instead, which is faster and
  fully automatable. The ISO can still be used for manual installs if ever
  needed.
- `proxmox_node` defaults to `hp1` — verify the exact node name in the
  Proxmox UI (Datacenter -> node), it is not necessarily the same as the
  hostname `HP1`.
- State is kept locally and gitignored (`.gitignore`). For a homelab with a
  single operator this is fine; move to a remote backend if more than one
  person will run `terraform apply`.
