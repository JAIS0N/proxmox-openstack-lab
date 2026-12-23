output "vm_ips" {
  description = "Management IP of each VM"
  value       = { for name, vm in var.vms : name => vm.ip }
}

output "vm_ids" {
  description = "Proxmox VM ID of each VM"
  value       = { for name, vm in proxmox_virtual_environment_vm.vm : name => vm.vm_id }
}
