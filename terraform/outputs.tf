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

output "vpc" {
  description = "Logical VPC (Proxmox LAN bridge + CIDR)."
  value       = local.vpc
}

output "subnets" {
  description = "Subnet roles for control plane and workers."
  value       = local.subnets
}

output "kubernetes_platform" {
  description = "Helm-managed ingress (LB) and optional in-cluster MariaDB when manage_kubernetes_platform = true."
  value = var.manage_kubernetes_platform ? {
    ingress_release = module.kubernetes_platform[0].ingress_nginx_release
    ingress_class   = module.kubernetes_platform[0].ingress_class
    mariadb_service = module.kubernetes_platform[0].mariadb_service
  } : null
}

output "rubric_compliance_doc" {
  description = "Maps assignment IaC bullets to .tf files in this root module."
  value       = "docs/terraform-rubric-compliance.md"
}

output "optional_lxc_ids" {
  description = "LXC CT IDs when optional_lxc_containers are enabled."
  value = {
    for key, ct in proxmox_virtual_environment_container.optional : key => ct.vm_id
  }
}
