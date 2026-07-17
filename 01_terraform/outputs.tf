output "vm_ips" {
  description = "Hostname -> static IP address"
  value = {
    for name, vm in local.vms : name => vm.ip
  }
}

output "vm_ids" {
  description = "Hostname -> Proxmox VM ID"
  value = {
    for name, vm in local.vms : name => vm.vmid
  }
}
