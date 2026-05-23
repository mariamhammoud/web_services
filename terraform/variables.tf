variable "proxmox_endpoint" {
  type        = string
  description = "Proxmox API URL, e.g. https://192.168.100.1:8006"
}

variable "proxmox_api_token" {
  type        = string
  description = "Proxmox API token (user@realm!tokenid=secret). Prefer TF_VAR_proxmox_api_token or a .tfvars file that is gitignored."
  sensitive   = true
}

variable "proxmox_insecure_tls" {
  type        = bool
  description = "Skip TLS verification for self-signed Proxmox certificates."
  default     = true
}

variable "proxmox_node_name" {
  type        = string
  description = "Proxmox node name (qm list host), usually pve."
}

variable "proxmox_ssh_username" {
  type        = string
  description = "SSH user for provider operations that shell into the node (optional)."
  default     = "root"
}

variable "template_vm_id" {
  type        = number
  description = "VM ID of the Ubuntu (or other) cloud/template image to clone for new cluster nodes."
}

variable "datastore_id" {
  type        = string
  description = "Datastore for VM disks (pvesm status on the Proxmox node; this cluster: bigstore)."
  default     = "bigstore"
}

variable "lan_bridge" {
  type        = string
  description = "Private LAN bridge for k8s nodes (docs/setup.md uses vmbr1)."
  default     = "vmbr1"
}

variable "network_interface" {
  type        = string
  description = "Guest NIC name used in netplan examples (ens18)."
  default     = "ens18"
}

variable "gateway_ipv4" {
  type        = string
  description = "Default gateway on the cluster LAN."
  default     = "192.168.100.1"
}

variable "dns_servers" {
  type        = list(string)
  description = "DNS servers configured inside guests via netplan (not by Terraform)."
  default     = ["8.8.8.8", "1.1.1.1"]
}

variable "cluster_vms" {
  type = map(object({
    vm_id     = optional(number)
    name      = optional(string)
    ipv4      = optional(string) # guest netplan; see docs/setup.md
    cores     = optional(number)
    memory_mb = optional(number)
    disk_gb   = optional(number)
    tags      = optional(list(string))
    enabled   = optional(bool)
  }))
  default     = {}
  description = "Per-VM overrides merged into locals.tf defaults (e.g. only vm_id + enabled for WordPress)."
}

variable "enable_qemu_agent" {
  type        = bool
  description = "Enable QEMU guest agent in VM config (install qemu-guest-agent in the guest per docs/setup.md)."
  default     = true
}

variable "manage_vms" {
  type        = bool
  description = "When false, skip VM resources (useful for plan-only docs generation). Set true after configuring API access."
  default     = true
}

variable "lxc_template_file_id" {
  type        = string
  description = "Proxmox file ID for LXC template (e.g. local:vztmpl/ubuntu-24.04-standard_24.04-2_amd64.tar.zst). Required when optional_lxc_containers are enabled."
  default     = ""
}

variable "optional_lxc_containers" {
  type = map(object({
    vm_id       = number
    hostname    = string
    ipv4        = string
    cores       = number
    memory_mb   = number
    rootfs_gb   = number
    description = optional(string, "")
    enabled     = optional(bool, false)
  }))
  description = "Optional LXC workloads (e.g. a dedicated terraform-runner). Disabled by default; enable per container in tfvars."
  default     = {}
}
