locals {
  # vmid = 100 + last IP octet (Proxmox requires vm_id >= 100), so the VM ID
  # and address stay easy to correlate
  # HP1-dc01 (vmid 131, 192.168.10.31) is deliberately NOT managed here anymore:
  # AD / DNS / Root CA runs on Windows Server, not the Ubuntu cloud image this
  # module provisions. The VM was converted manually (Linux disk + cloud-init
  # removed, Windows Server ISO attached) and removed from Terraform state
  # (`terraform state rm 'proxmox_virtual_environment_vm.vm["HP1-dc01"]'`) so
  # `apply` doesn't fight the manual install or recreate the deleted disk.
  vms = {
    "HP1-gitlab01" = {
      vmid        = 132
      description = "GitLab / Container Registry"
      ip          = "192.168.10.32"
      memory_mb   = 12288 # Bumped from the original 8GB directly in Proxmox; adopted here to match reality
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
      started     = false # No application installed yet -- deliberately kept off until phase 2
    }
    "HP1-icinga01" = {
      vmid        = 135
      description = "Monitoring (Icinga2 + Graylog, Docker Compose)"
      ip          = "192.168.10.35"
      memory_mb   = 8192 # Bumped from 4096 -- OpenSearch alone wants ~2-4GB heap, plus MongoDB/Graylog/Icinga2 on top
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
    "HP1-longhorn01" = {
      vmid         = 138
      description  = "Dedicated Longhorn storage node (RKE2 worker)"
      ip           = "192.168.10.38"
      memory_mb    = 4096
      disk_gb      = 32  # OS disk only -- Longhorn data lives on the separate data_disk_gb volume below
      data_disk_gb = 800 # Mounted at /var/lib/longhorn by Ansible; leaves ~1TB free on HP1's data storage
      cores        = 2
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

  # `url` isn't readable back from the API (write-only, creation-time only),
  # so importing this resource always shows it changing from "" to the real
  # value, forcing an unwanted replace. Same fix on the HP2/HP3 counterparts.
  lifecycle {
    ignore_changes = [url]
  }
}

resource "proxmox_virtual_environment_file" "guest_agent_vendor_data" {
  content_type = "snippets"
  datastore_id = var.image_datastore_id
  node_name    = var.proxmox_node

  # Vendor-data is merged with the auto-generated user-data by cloud-init,
  # so this only adds the QEMU guest agent install/enable step without
  # touching user/SSH-key setup (which stays in the `user_account` block
  # below and would force VM replacement if handled via user_data_file_id
  # instead).
  source_raw {
    file_name = "vendor-data.yaml"
    data = "#cloud-config\n${yamlencode({
      package_update = true
      packages       = ["qemu-guest-agent"]
      runcmd         = ["systemctl enable --now qemu-guest-agent"]
    })}"
  }

  # Same reasoning as ubuntu_cloud_image above: source_raw's content isn't
  # read back from the API in a way that matches on import, forcing an
  # unwanted replace otherwise.
  lifecycle {
    ignore_changes = [source_raw]
  }
}

resource "proxmox_virtual_environment_vm" "vm" {
  for_each = local.vms

  name          = each.key
  description   = each.value.description
  tags          = ["terraform", "rebuild-2026"]
  node_name     = var.proxmox_node
  vm_id         = each.value.vmid
  started       = try(each.value.started, var.vm_started)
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
    datastore_id = var.vm_datastore_id
    file_id      = proxmox_download_file.ubuntu_cloud_image.id
    interface    = "scsi0"
    size         = each.value.disk_gb
    iothread     = true
    discard      = "on"
    ssd          = true
    queues       = each.value.cores > 1 ? each.value.cores : 0
  }

  # Optional second disk (currently only HP1-longhorn01) -- a blank data
  # volume, kept separate from the OS disk. Not cloned from the cloud image
  # (no file_id): created empty, formatted/mounted by Ansible. Same pattern
  # as HP3-smb01 in vms_hp3.tf.
  dynamic "disk" {
    for_each = (try(each.value.data_disk_gb, null) != null && each.value.data_disk_gb > 0) ? [1] : []
    content {
      datastore_id = var.vm_datastore_id
      interface    = "scsi1"
      size         = each.value.data_disk_gb
      iothread     = true
      discard      = "on"
      ssd          = true
    }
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
    datastore_id        = var.vm_datastore_id
    vendor_data_file_id = proxmox_virtual_environment_file.guest_agent_vendor_data.id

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
      password = var.vm_password
      keys     = var.ssh_public_keys
    }
  }

  lifecycle {
    ignore_changes = [
      disk[0].file_id,
      # Matches the same fix in vms_hp2.tf/vms_hp3.tf: without this,
      # re-importing/replacing guest_agent_vendor_data (its source_raw isn't
      # readable back from the API, see that resource's own ignore_changes)
      # would force-replace every already-running HP1 VM just to pick up a
      # new but content-identical vendor_data_file_id.
      initialization[0].vendor_data_file_id,
    ]
  }
}
