# Security groups (rubric) → Proxmox firewall rules on the hypervisor node.
# Disabled by default on brownfield clusters; import existing rules before enabling.
# See docs/terraform-rubric-compliance.md.

resource "proxmox_virtual_environment_firewall_rules" "cluster_node" {
  count = var.manage_firewall_rules ? 1 : 0

  node_name = var.proxmox_node_name

  rule {
    type    = "in"
    action  = "ACCEPT"
    comment = "k8s API from cluster LAN"
    proto   = "tcp"
    dport   = "6443"
    source  = var.cluster_lan_cidr
  }

  rule {
    type    = "in"
    action  = "ACCEPT"
    comment = "HTTP/HTTPS ingress nodes from LAN"
    proto   = "tcp"
    dport   = "80,443"
    source  = var.cluster_lan_cidr
  }

  rule {
    type    = "in"
    action  = "ACCEPT"
    comment = "SSH administration from LAN"
    proto   = "tcp"
    dport   = "22"
    source  = var.cluster_lan_cidr
  }

  lifecycle {
    prevent_destroy = true
  }
}

variable "manage_firewall_rules" {
  type        = bool
  description = "Manage Proxmox node firewall rules (security groups). Import existing rules first on brownfield."
  default     = false
}

variable "manage_linux_bridge" {
  type        = bool
  description = "Create/manage the cluster LAN bridge in Terraform. Leave false if vmbr1 already exists."
  default     = false
}
