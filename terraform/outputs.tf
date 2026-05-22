output "cluster_vm_ids" {
  description = "Proxmox VM IDs keyed by Terraform map key."
  value = {
    for key, vm in proxmox_virtual_environment_vm.cluster : key => vm.vm_id
  }
}

output "cluster_vm_names" {
  description = "Proxmox display names keyed by Terraform map key."
  value = {
    for key, vm in proxmox_virtual_environment_vm.cluster : key => vm.name
  }
}

output "cluster_guest_ips" {
  description = "Planned static guest IPs (configure with netplan in the guest; see docs/setup.md)."
  value = {
    for key, vm in local.managed_vms : key => vm.ipv4
  }
}

output "network_plan_doc" {
  description = "Human-readable pointer to the authoritative networking table."
  value       = "docs/setup.md#vm-networking-plan"
}

output "optional_lxc_ids" {
  description = "LXC CT IDs when optional_lxc_containers are enabled."
  value = {
    for key, ct in proxmox_virtual_environment_container.optional : key => ct.vm_id
  }
}
