resource "proxmox_virtual_environment_container" "optional" {
  for_each = var.lxc_template_file_id != "" ? local.managed_lxc : {}

  vm_id       = each.value.vm_id
  node_name   = var.proxmox_node_name
  description = try(each.value.description, "Managed by web_services terraform")

  operating_system {
    template_file_id = var.lxc_template_file_id
    type             = "ubuntu"
  }

  cpu {
    cores = each.value.cores
  }

  memory {
    dedicated = each.value.memory_mb
  }

  disk {
    datastore_id = var.datastore_id
    size         = each.value.rootfs_gb
  }

  network_interface {
    name   = "eth0"
    bridge = var.lan_bridge
  }

  initialization {
    hostname = each.value.hostname

    ip_config {
      ipv4 {
        address = "${each.value.ipv4}/24"
        gateway = var.gateway_ipv4
      }
    }
  }
}
