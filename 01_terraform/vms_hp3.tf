# HP3 currently still runs the old bare-metal GitLab and has no Proxmox VE
# installed. This file is prepared but inert (see hp3_enabled in
# variables.tf) until GitLab has been migrated to HP1-gitlab01, HP3 has been
# rebuilt with Proxmox VE, and hp3_proxmox_* holds real credentials.
locals {
  # vmid = 100 + last IP octet, same convention as HP1/HP2
  hp3_vms = {
    "HP3-pbs01" = {
      vmid        = 151
      description = "Proxmox Backup Server"
      ip          = "192.168.10.51"
      memory_mb   = 4096
      disk_gb     = 2000 # RAID5-backed datastore; sized for backups of all HP1+HP2 VMs
      cores       = 4
    }
  }
}

resource "proxmox_download_file" "ubuntu_cloud_image_hp3" {
  count = var.hp3_enabled ? 1 : 0

  provider = proxmox.hp3

  content_type = "iso"
  datastore_id = var.hp3_datastore_id
  node_name    = var.hp3_proxmox_node
  url          = var.ubuntu_cloud_image_url
  file_name    = "noble-server-cloudimg-amd64.img"
  overwrite    = false
}

resource "proxmox_virtual_environment_file" "guest_agent_vendor_data_hp3" {
  count = var.hp3_enabled ? 1 : 0

  provider = proxmox.hp3

  content_type = "snippets"
  datastore_id = var.hp3_datastore_id
  node_name    = var.hp3_proxmox_node

  source_raw {
    file_name = "vendor-data.yaml"
    data = "#cloud-config\n${yamlencode({
      package_update = true
      packages       = ["qemu-guest-agent"]
      runcmd         = ["systemctl enable --now qemu-guest-agent"]
    })}"
  }
}

resource "proxmox_virtual_environment_vm" "vm_hp3" {
  for_each = var.hp3_enabled ? local.hp3_vms : {}

  provider = proxmox.hp3

  name          = each.key
  description   = each.value.description
  tags          = ["terraform", "rebuild-2026"]
  node_name     = var.hp3_proxmox_node
  vm_id         = each.value.vmid
  started       = var.vm_started
  on_boot       = var.vm_on_boot
  scsi_hardware = "virtio-scsi-single"

  agent {
    enabled = var.qemu_agent_enabled
  }

  cpu {
    cores = each.value.cores
    type  = "host"
  }

  memory {
    dedicated = each.value.memory_mb
  }

  disk {
    datastore_id = var.hp3_datastore_id
    file_id      = proxmox_download_file.ubuntu_cloud_image_hp3[0].id
    interface    = "scsi0"
    size         = each.value.disk_gb
    iothread     = true
    discard      = "on"
    ssd          = true
    queues       = each.value.cores > 1 ? each.value.cores : 0
  }

  network_device {
    bridge  = var.network_bridge
    vlan_id = var.vlan_tag
    queues  = each.value.cores > 1 ? each.value.cores : 0
  }

  operating_system {
    type = "l26"
  }

  initialization {
    datastore_id        = var.hp3_datastore_id
    vendor_data_file_id = proxmox_virtual_environment_file.guest_agent_vendor_data_hp3[0].id

    ip_config {
      ipv4 {
        address = "${each.value.ip}/${var.network_prefix}"
        gateway = var.network_gateway
      }
    }

    dns {
      servers = var.dns_servers
    }

    user_account {
      username = var.vm_username
      keys     = var.ssh_public_keys
    }
  }

  lifecycle {
    ignore_changes = [
      disk[0].file_id,
    ]
  }
}
