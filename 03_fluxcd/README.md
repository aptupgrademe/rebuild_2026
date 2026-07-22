# 03_fluxcd

This directory documents the FluxCD GitOps setup (roadmap item 5) — it does
**not** contain the Flux manifests themselves. Those live in a separate
GitLab repo, `homelab/fluxcd`, because that's what Flux actually watches and
reconciles from; keeping a second copy here would just create two sources
of truth for the same YAML.

## Where things live

| What | Where |
|---|---|
| Flux manifests (`HelmRelease`, `HelmRepository`, `Kustomization`) | [`homelab/fluxcd`](http://192.168.10.32/homelab/fluxcd) (internal GitLab) |
| VMs the RKE2 cluster runs on | [`../01_terraform/`](../01_terraform/) |
| RKE2 cluster bootstrap itself | [`../02_ansible/`](../02_ansible/) (`playbooks/k8s-cluster.yml`) |

## Status

Flux is **not bootstrapped into the cluster yet**. The `fluxcd` repo already
has a first scaffold (Longhorn as the initial `HelmRelease`, under
`infrastructure/`), ready for `flux bootstrap` to pick up once run — see
that repo's README for the exact command.

## Why a separate repo instead of a subfolder here

FluxCD's whole model is "point it at a git repo, it reconciles that repo
into the cluster." Pointing it at a subfolder of this repo would work
mechanically, but would mix GitOps-reconciled cluster state with
Terraform/Ansible source code in the same repo and the same commit history
— a change to `01_terraform/` would show up in Flux's view of the repo too
(even if on an unrelated path), and this repo's own `.githooks/pre-push`
secret-scanning would now also gate every cluster-state commit. A dedicated
repo keeps the two concerns (provisioning vs. running-state reconciliation)
on separate histories, separate access control, and separate blast radius.
