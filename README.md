# rebuild_2026

A from-scratch rebuild of a personal homelab, aimed at learning how
enterprise IT actually works by building a small version of one — not by
piling up unrelated self-hosted apps, but by combining classic IT
(Active Directory, PKI, file services) with cloud-native operations
(Kubernetes, GitOps) under a single, deliberately designed infrastructure.

Full write-up: [Homelab Rebuild 2026 — From Homelab to a Mini
Datacenter](https://www.apt-upgrade.me/2026/07/16/homelab-rebuild-2026-from-homelab-to-a-mini-datacenter/)

## Hardware

Three HP machines form a Proxmox VE cluster:

| Host | RAM   | Storage                         |
|------|-------|----------------------------------|
| HP1  | 64 GB | 512 GB OS SSD + 2 TB SSD         |
| HP2  | 32 GB | 512 GB OS SSD + 2 TB SSD         |
| HP3  | 32 GB | 512 GB OS SSD + 3×2 TB RAID5     |

All Linux VMs run Ubuntu Server 26.04 LTS. VM naming follows
`<host>-<role>-<number>` (e.g. `HP1-gitlab01`), IPs live in
`192.168.10.0/24`, domain suffix `home.arpa`.

## Architecture — five pillars

- **Classic IT**: Active Directory, DNS, Windows Server/clients, PKI (offline
  Root CA → Issuing CA), SMB file services
- **Cloud native**: RKE2 Kubernetes, FluxCD (GitOps), Longhorn, MinIO
- **Platform**: GitLab (source, container registry, GitOps repo), dev seed VM
  (git, Terraform, Ansible, kubectl, Helm)
- **Monitoring**: Icinga2 for classic infra, Prometheus/Grafana for
  Kubernetes
- **Secrets**: Vault/OpenBao (phase 2)

Everything is tied together by Proxmox as the hypervisor and Proxmox Backup
Server for VM backups. Deliberately avoided this time: consolidating
services onto single VMs, a separate NAS appliance, NFS-backed Kubernetes
storage, redundant monitoring stacks, and a dedicated firewall VM.

## Roadmap

1. Proxmox cluster and networking
2. Active Directory, Windows Server, file services
3. GitLab and developer tooling
4. RKE2 Kubernetes
5. FluxCD GitOps
6. Application workloads (WordPress, Nextcloud, ...)
7. PKI
8. Monitoring, backup, and security hardening

## Operational approach

- **Infrastructure as Code**: all VMs are provisioned via Terraform (see
  [01_terraform/](01_terraform/))
- **GitOps-first**: Kubernetes configuration lives in Git, reconciled by
  FluxCD
- Every milestone gets its own write-up on the blog linked above

## Repository layout

- [`01_terraform/`](01_terraform/) — Terraform module provisioning the
  initial Proxmox VMs
- [`02_ansible/`](02_ansible/) — Ansible playbooks configuring those VMs:
  RKE2 Kubernetes cluster bootstrap, dev/IaC tooling on the seed VM
- [`03_fluxcd/`](03_fluxcd/) — Notes on the FluxCD GitOps setup; the actual
  manifests live in the separate `homelab/fluxcd` GitLab repo, not here
- [`04_powershell/`](04_powershell/) — PowerShell/Group Policy scripts for
  the Windows Server side (AD, GPOs), the counterpart to Terraform/Ansible

This is the public repository: code, configuration, and documentation only.
Real credentials (API tokens, passwords) are kept exclusively in a private
internal repository and are never pushed here — see
[`.githooks/pre-push`](.githooks/pre-push) for the safeguard that enforces
this.
