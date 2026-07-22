# HP3: GitLab migrated to HP1-gitlab01, the old bare-metal box rebuilt with
# Proxmox VE, and all three hosts (HP1/HP2/HP3) are now a single Proxmox
# cluster ("homelab") -- see the storage-naming note on hp3_datastore_id in
# variables.tf for why this file's storage IDs have a "-hp3" suffix.
locals {
  # vmid = 100 + last IP octet, same convention as HP1/HP2
  # HP3-pbs01 (vmid 151, 192.168.10.51) is deliberately NOT managed here
  # anymore: it now runs Proxmox Backup Server installed from the official
  # ISO, not the Ubuntu cloud image this module provisions. The VM was
  # converted manually (cloud-image disk + cloud-init drive destroyed, a
  # fresh blank 2000G disk attached, the PBS installer ISO mounted) and
  # should be removed from Terraform state
  # (`terraform state rm 'proxmox_virtual_environment_vm.vm_hp3["HP3-pbs01"]'`)
  # so `apply` doesn't fight the manual install or recreate the deleted disk.
  hp3_vms = {
    "HP3-pihole01" = {
      vmid        = 152
      description = "DNS filter"
      ip          = "192.168.10.52"
      memory_mb   = 1024
      disk_gb     = 20
      cores       = 1
    }
    "HP3-k8s-cp03" = {
      vmid        = 153
      description = "RKE2 control plane"
      ip          = "192.168.10.53"
      memory_mb   = 8192
      disk_gb     = 80
      cores       = 4
    }
    "HP3-k8s-w01" = {
      vmid        = 154
      description = "RKE2 worker"
      ip          = "192.168.10.54"
      memory_mb   = 8192
      disk_gb     = 150
      cores       = 4
    }
    "HP3-k8s-w02" = {
      vmid        = 155
      description = "RKE2 worker"
      ip          = "192.168.10.55"
      memory_mb   = 8192
      disk_gb     = 150
      cores       = 4
    }
    "HP3-smb01" = {
      vmid          = 156
      description   = "NAS / SMB file share"
      ip            = "192.168.10.56"
      memory_mb     = 4096
      disk_gb       = 32   # OS disk only -- NAS data lives on the separate data_disk_gb volume below
      data_disk_gb  = 1024 # Separate ~1TB data disk (scsi1) for the SMB share, kept apart from the OS disk.
                           # Sized so nominal disk reservations across all HP3 VMs (~3.45TB) stay under
                           # the pool's ~3.5TB usable capacity -- no thin-provisioning overcommit.
      cores         = 2
    }
  }
}

resource "proxmox_download_file" "ubuntu_cloud_image_hp3" {
  count = var.hp3_enabled ? 1 : 0

  provider = proxmox.hp3

  content_type = "iso"
  # HP3's hp3_datastore_id (a ZFS pool, content: images,rootdir only) can't
  # hold ISOs/snippets -- see hp3_image_datastore_id in variables.tf.
  datastore_id = var.hp3_image_datastore_id
  node_name    = var.hp3_proxmox_node
  url          = var.ubuntu_cloud_image_url
  file_name    = "noble-server-cloudimg-amd64.img"
  overwrite    = false

  # `url` isn't readable back from the API -- see the matching comment on
  # ubuntu_cloud_image in vms.tf.
  lifecycle {
    ignore_changes = [url]
  }
}

resource "proxmox_virtual_environment_file" "guest_agent_vendor_data_hp3" {
  count = var.hp3_enabled ? 1 : 0

  provider = proxmox.hp3

  content_type = "snippets"
  datastore_id = var.hp3_image_datastore_id
  node_name    = var.hp3_proxmox_node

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

  # Optional second disk (currently only HP3-smb01) -- a blank data volume,
  # kept separate from the OS disk so it can be backed up/snapshotted/resized
  # independently. Not cloned from the cloud image (no file_id): it's created
  # empty and formatted/mounted by Ansible.
  dynamic "disk" {
    for_each = (try(each.value.data_disk_gb, null) != null && each.value.data_disk_gb > 0) ? [1] : []
    content {
      datastore_id = var.hp3_datastore_id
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
      password = var.vm_password
      keys     = var.ssh_public_keys
    }
  }

  lifecycle {
    ignore_changes = [
      disk[0].file_id,
      # See the matching comment in vms_hp2.tf: the "-hp3" storage-ID rename
      # (post-clustering) recreated the vendor-data file resource with a new
      # ID; without ignoring it, Terraform would force-replace HP3-pbs01
      # just to pick up the new (but content-identical) vendor_data_file_id.
      initialization[0].vendor_data_file_id,
    ]
  }
}
