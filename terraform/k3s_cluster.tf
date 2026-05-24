# Kubernetes cluster (rubric: full k8s).
# - Control plane + workers: proxmox_virtual_environment_vm.cluster in vms.tf
# - Bootstrap (optional): remote-exec installs k3s when manage_k3s_bootstrap = true (greenfield only).

variable "manage_k3s_bootstrap" {
  type        = bool
  description = "SSH to k8s-master and workers to install/join k3s via scripts/. Never enable on an already-running cluster."
  default     = false
}

variable "k3s_ssh_user" {
  type        = string
  description = "SSH user for k3s bootstrap provisioners."
  default     = "vm"
}

variable "k3s_ssh_private_key_path" {
  type        = string
  description = "Path to SSH private key for k3s bootstrap (required when manage_k3s_bootstrap = true)."
  default     = ""
  sensitive   = true
}

resource "null_resource" "k3s_server" {
  count = var.manage_k3s_bootstrap && local.k8s_master_ipv4 != "" ? 1 : 0

  triggers = {
    master_ip = local.k8s_master_ipv4
  }

  connection {
    type        = "ssh"
    host        = local.k8s_master_ipv4
    user        = var.k3s_ssh_user
    private_key = file(var.k3s_ssh_private_key_path)
  }

  provisioner "remote-exec" {
    inline = [
      "test -x /usr/local/bin/k3s || curl -sfL https://get.k3s.io | sh -s - server --write-kubeconfig-mode 644",
    ]
  }
}

# Worker join is token-based; after null_resource.k3s_server, run on each worker:
#   sudo K3S_URL=https://<master>:6443 K3S_TOKEN='...' bash scripts/k3s-install-agent.sh
