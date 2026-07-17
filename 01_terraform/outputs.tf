output "vm_ips" {
  description = "Hostname -> static IP address"
  value = merge(
    { for name, vm in local.vms : name => vm.ip },
    { for name, vm in local.hp2_vms : name => vm.ip },
    { for name, vm in local.hp3_vms : name => vm.ip if var.hp3_enabled },
  )
}

output "vm_ids" {
  description = "Hostname -> Proxmox VM ID"
  value = merge(
    { for name, vm in local.vms : name => vm.vmid },
    { for name, vm in local.hp2_vms : name => vm.vmid },
    { for name, vm in local.hp3_vms : name => vm.vmid if var.hp3_enabled },
  )
}
