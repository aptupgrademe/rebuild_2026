# apt_upgrade

Full `apt full-upgrade` + cleanup on any Debian/Ubuntu host. The same role
covers three different kinds of machine in this homelab, since all three
are apt-based underneath:

- The Linux VMs Ansible already manages (Ubuntu 24.04, cloud-init)
- The 3 Proxmox VE hosts themselves (Debian 13)
- Proxmox Backup Server (Debian 13, manual ISO install)

## What this role does

- `apt-get update` (cache always refreshed, not time-limited -- this role
  only runs on-demand via `playbooks/update-all.yml`, never as a dependency
  of another play, so there's no cost to always checking)
- `apt full-upgrade` (allows package removals/replacements a plain
  `upgrade` would refuse, e.g. kernel meta-package transitions)
- `autoremove` + `autoclean`
- Checks `/var/run/reboot-required` and prints a clear flag if set

## What this role deliberately does not do

Reboot anything, ever. See `playbooks/update-all.yml`'s header comment for
why -- in short, a Proxmox host reboot takes every VM on it down with it,
and a k8s node reboot needs draining first. Rebooting on that basis is a
human decision, not something this role automates.

## Variables

None. Nothing here needs configuring per-host or per-group.
