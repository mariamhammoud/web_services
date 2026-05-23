resource "proxmox_virtual_environment_vm" "cluster" {
  for_each = var.manage_vms ? local.managed_vms : {}

  vm_id     = each.value.vm_id
  name      = each.value.name
  node_name = var.proxmox_node_name
  tags      = each.value.tags

  clone {
    vm_id = var.template_vm_id
    full  = true
  }

  agent {
    enabled = var.enable_qemu_agent
  }

  cpu {
    cores = each.value.cores
    type  = "host"
  }

  memory {
    dedicated = each.value.memory_mb
  }

  disk {
    datastore_id = var.datastore_id
    interface    = "scsi0"
    size         = each.value.disk_gb
    discard      = "on"
    ssd          = true
  }

  network_device {
    bridge = var.lan_bridge
    model  = "virtio"
  }

  operating_system {
    type = "l26"
  }

  lifecycle {
    # Brownfield: do not rewrite disks/clones; ignore cosmetic Proxmox defaults after import.
    ignore_changes = [
      clone,
      disk,
      initialization,
      network_device,
      keyboard_layout,
      scsi_hardware,
      serial_device,
      on_boot,
      tags,
      agent,
    ]
  }
}
