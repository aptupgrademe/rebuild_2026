locals {
  # vmid = 100 + last IP octet (Proxmox requires vm_id >= 100), so the VM ID
  # and address stay easy to correlate
  vms = {
    "HP1-dc01" = {
      vmid        = 131
      description = "AD / DNS / Root CA"
      ip          = "192.168.10.31"
      memory_mb   = 4096
      disk_gb     = 60
      cores       = 2
    }
    "HP1-gitlab01" = {
      vmid        = 132
      description = "GitLab / Container Registry"
      ip          = "192.168.10.32"
      memory_mb   = 8192
      disk_gb     = 120
      cores       = 4
    }
    "HP1-seed01" = {
      vmid        = 133
      description = "Dev VM (Ansible, kubectl, tooling)"
      ip          = "192.168.10.33"
      memory_mb   = 4096
      disk_gb     = 60
      cores       = 2
    }
    "HP1-vault01" = {
      vmid        = 134
      description = "Secrets management (phase 2)"
      ip          = "192.168.10.34"
      memory_mb   = 2048
      disk_gb     = 40
      cores       = 1
    }
    "HP1-icinga01" = {
      vmid        = 135
      description = "Monitoring"
      ip          = "192.168.10.35"
      memory_mb   = 4096
      disk_gb     = 60
      cores       = 2
    }
    "HP1-k8s-cp01" = {
      vmid        = 136
      description = "RKE2 control plane"
      ip          = "192.168.10.36"
      memory_mb   = 8192
      disk_gb     = 80
      cores       = 4
    }
    "HP1-k8s-cp02" = {
      vmid        = 137
      description = "RKE2 control plane"
      ip          = "192.168.10.37"
      memory_mb   = 8192
      disk_gb     = 80
      cores       = 4
    }
  }
}

resource "proxmox_download_file" "ubuntu_cloud_image" {
  content_type = "iso"
  datastore_id = var.image_datastore_id
  node_name    = var.proxmox_node
  url          = var.ubuntu_cloud_image_url
  file_name    = "noble-server-cloudimg-amd64.img"
  overwrite    = false
}

resource "proxmox_virtual_environment_vm" "vm" {
  for_each = local.vms

  name        = each.key
  description = each.value.description
  tags        = ["terraform", "rebuild-2026"]
  node_name   = var.proxmox_node
  vm_id       = each.value.vmid
  started     = var.vm_started
  on_boot     = var.vm_on_boot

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
    datastore_id = var.vm_datastore_id
    file_id      = proxmox_download_file.ubuntu_cloud_image.id
    interface    = "scsi0"
    size         = each.value.disk_gb
  }

  network_device {
    bridge  = var.network_bridge
    vlan_id = var.vlan_tag
  }

  operating_system {
    type = "l26"
  }

  initialization {
    datastore_id = var.vm_datastore_id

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
