locals {
  # Guest IPs are applied with netplan on each VM (docs/setup.md). Terraform only documents them in outputs.
  default_cluster_vms = {
    k8s-master = {
      vm_id     = 101
      name      = "k8s-master"
      ipv4      = "192.168.100.10"
      cores     = 2
      memory_mb = 4096
      disk_gb   = 32
      tags      = ["k3s", "control-plane"]
      enabled   = true
    }
    k8s-worker-mariadb = {
      vm_id     = 102
      name      = "k8s-worker-mariadb" # Proxmox as-built (docs/setup.md also lists k8s-worker1)
      ipv4      = "192.168.100.11"
      cores     = 4
      memory_mb = 16384
      disk_gb   = 40
      tags      = ["k3s", "mariadb"]
      enabled   = true
    }
    k8s-worker-cicd = {
      vm_id     = 103
      name      = "k8s-worker-cicd"
      ipv4      = "192.168.100.20"
      cores     = 4
      memory_mb = 8192
      disk_gb   = 40
      tags      = ["k3s", "cicd", "argocd"]
      enabled   = true
    }
    k8s-worker-monitoring = {
      vm_id     = 104
      name      = "monitoring" # Proxmox display name as-built
      ipv4      = "192.168.100.30"
      cores     = 4
      memory_mb = 4092
      disk_gb   = 48
      tags      = ["k3s", "monitoring", "docker"]
      enabled   = true
    }
    k8s-worker-wordpress = {
      vm_id     = 105
      name      = "k8s-worker-wordpress"
      ipv4      = "192.168.100.12"
      cores     = 2
      memory_mb = 4096
      disk_gb   = 40
      tags      = ["k3s", "wordpress", "edge-nginx"]
      # Set enabled = true in terraform.tfvars when this VM exists in Proxmox (see k8s/README.md).
      enabled = false
    }
  }

  # Per-field overrides from tfvars (e.g. only vm_id + enabled for WordPress).
  cluster_vms = {
    for key, defaults in local.default_cluster_vms :
    key => {
      vm_id     = try(var.cluster_vms[key].vm_id, defaults.vm_id)
      name      = try(var.cluster_vms[key].name, defaults.name)
      ipv4      = try(var.cluster_vms[key].ipv4, defaults.ipv4)
      cores     = try(var.cluster_vms[key].cores, defaults.cores)
      memory_mb = try(var.cluster_vms[key].memory_mb, defaults.memory_mb)
      disk_gb   = try(var.cluster_vms[key].disk_gb, defaults.disk_gb)
      tags      = try(var.cluster_vms[key].tags, defaults.tags)
      enabled   = try(var.cluster_vms[key].enabled, defaults.enabled)
    }
  }

  managed_vms = {
    for key, vm in local.cluster_vms : key => vm if try(vm.enabled, true)
  }

  managed_lxc = {
    for key, ct in var.optional_lxc_containers : key => ct if try(ct.enabled, false)
  }
}
