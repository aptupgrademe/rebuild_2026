locals {
  # vmid = 100 + last IP octet, same convention as the HP1 VMs
  #
  # HP2-dc02 (vmid 142, 192.168.10.42) is deliberately NOT managed here
  # anymore: like HP1-dc01, it's AD/DNS (Global Catalog) on Windows Server,
  # not the Ubuntu cloud image this module provisions. Converted manually
  # (Linux disk + cloud-init removed, fresh blank disk attached) and removed
  # from Terraform state
  # (`terraform state rm 'proxmox_virtual_environment_vm.vm_hp2["HP2-dc02"]'`)
  # so `apply` doesn't fight the manual install or recreate the deleted disk.
  hp2_vms = {
    "HP2-k8s-w03" = {
      vmid        = 143
      description = "RKE2 worker"
      ip          = "192.168.10.43"
      memory_mb   = 8192
      disk_gb     = 100
      cores       = 4
    }
    "HP2-k8s-w04" = {
      vmid        = 144
      description = "RKE2 worker"
      ip          = "192.168.10.44"
      memory_mb   = 8192
      disk_gb     = 100
      cores       = 4
    }
    "HP2-rsync01" = {
      vmid        = 145
      description = "rsync target for scheduled backup jobs"
      ip          = "192.168.10.45"
      memory_mb   = 2048 # I/O-bound role, not CPU/RAM-bound -- kept modest
      disk_gb     = 500
      cores       = 2
    }
    "HP2-longhorn01" = {
      vmid         = 146
      description  = "Dedicated Longhorn storage node (RKE2 worker)"
      ip           = "192.168.10.46"
      memory_mb    = 4096
      disk_gb      = 32  # OS disk only -- Longhorn data lives on the separate data_disk_gb volume below
      data_disk_gb = 800 # Mounted at /var/lib/longhorn by Ansible, same pattern as HP1-longhorn01. Fits easily in data-hp2's ~1.7TB free.
      cores        = 2
    }
  }
}

resource "proxmox_download_file" "ubuntu_cloud_image_hp2" {
  provider = proxmox.hp2

  content_type = "iso"
  datastore_id = var.hp2_datastore_id
  node_name    = var.hp2_proxmox_node
  url          = var.ubuntu_cloud_image_url
  file_name    = "noble-server-cloudimg-amd64.img"
  overwrite    = false

  # `url` isn't readable back from the API -- see the matching comment on
  # ubuntu_cloud_image in vms.tf.
  lifecycle {
    ignore_changes = [url]
  }
}

resource "proxmox_virtual_environment_file" "guest_agent_vendor_data_hp2" {
  provider = proxmox.hp2

  content_type = "snippets"
  datastore_id = var.hp2_datastore_id
  node_name    = var.hp2_proxmox_node

  source_raw {
    file_name = "vendor-data.yaml"
    data = "#cloud-config\n${yamlencode({
      package_update = true
      packages       = ["qemu-guest-agent"]
      runcmd         = ["systemctl enable --now qemu-guest-agent"]
    })}"
  }

  # source_raw's content isn't readable back from the API -- see the
  # matching comment on guest_agent_vendor_data in vms.tf.
  lifecycle {
    ignore_changes = [source_raw]
  }
}

resource "proxmox_virtual_environment_vm" "vm_hp2" {
  provider = proxmox.hp2
  for_each = local.hp2_vms

  name          = each.key
  description   = each.value.description
  tags          = ["terraform", "rebuild-2026"]
  node_name     = var.hp2_proxmox_node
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
    datastore_id = var.hp2_datastore_id
    file_id      = proxmox_download_file.ubuntu_cloud_image_hp2.id
    interface    = "scsi0"
    size         = each.value.disk_gb
    iothread     = true
    discard      = "on"
    ssd          = true
    queues       = each.value.cores > 1 ? each.value.cores : 0
  }

  # Optional second disk (currently only HP2-longhorn01) -- same pattern as
  # HP1-longhorn01 in vms.tf: a blank data volume, formatted/mounted by
  # Ansible, not cloned from the cloud image.
  dynamic "disk" {
    for_each = (try(each.value.data_disk_gb, null) != null && each.value.data_disk_gb > 0) ? [1] : []
    content {
      datastore_id = var.hp2_datastore_id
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
    datastore_id        = var.hp2_datastore_id
    vendor_data_file_id = proxmox_virtual_environment_file.guest_agent_vendor_data_hp2.id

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
      # The "-hp2" storage-ID rename (post-clustering, see hp2_datastore_id
      # in variables.tf) recreated the vendor-data file resource with a new
      # ID; without ignoring it here, Terraform would force-replace this
      # already-running VM just to pick up the new (but content-identical)
      # vendor_data_file_id.
      initialization[0].vendor_data_file_id,
    ]
  }
}
