#!/usr/bin/env bash
# Run on the Proxmox host (root). Clones a template into the Terraform runner VM.
# Guest IP/hostname: configure netplan + scripts/bootstrap-terraform-vm.sh after first boot.
set -euo pipefail

TEMPLATE_VM_ID="${TEMPLATE_VM_ID:-}"
TERRAFORM_VM_ID="${TERRAFORM_VM_ID:-110}"
TERRAFORM_VM_NAME="${TERRAFORM_VM_NAME:-terraform-runner}"
STORAGE="${STORAGE:-}"
BRIDGE="${BRIDGE:-vmbr1}"
CORES="${CORES:-2}"
MEMORY_MB="${MEMORY_MB:-4096}"
DISK_GB="${DISK_GB:-32}"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

list_storages() {
  echo "Storages on this node (use one with VM disks):"
  pvesm status -content images,rootdir 2>/dev/null || pvesm status
}

# Parse datastore from template disk line, e.g. scsi0: local:100/vm-100-disk-0.qcow2
detect_storage_from_template() {
  local template_id="$1"
  local line
  line="$(qm config "$template_id" | grep -E '^(scsi0|virtio0|ide0|sata0):' | head -1 || true)"
  if [[ -z "$line" ]]; then
    return 1
  fi
  # scsi0: STORAGE:vol,...  -> STORAGE
  echo "$line" | awk -F: '{print $2}' | tr -d ' '
}

resolve_storage() {
  local template_id="$1"
  if [[ -n "$STORAGE" ]]; then
    echo "$STORAGE"
    return 0
  fi
  if detected="$(detect_storage_from_template "$template_id")" && [[ -n "$detected" ]]; then
    echo "==> Using storage from template $template_id: $detected" >&2
    echo "$detected"
    return 0
  fi
  return 1
}

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  die "Run as root on the Proxmox host: bash $0"
fi

if [[ -z "$TEMPLATE_VM_ID" ]]; then
  echo "Available VMs (pick template ID for TEMPLATE_VM_ID):"
  qm list
  die "Set TEMPLATE_VM_ID to your Ubuntu template VM ID (this cluster: export TEMPLATE_VM_ID=100)"
fi

if qm status "$TERRAFORM_VM_ID" &>/dev/null; then
  die "VM ID $TERRAFORM_VM_ID already exists ($(qm config "$TERRAFORM_VM_ID" | head -1)). Use another TERRAFORM_VM_ID or destroy the VM first."
fi

if ! qm status "$TEMPLATE_VM_ID" &>/dev/null; then
  die "Template VM $TEMPLATE_VM_ID not found"
fi

if ! STORAGE="$(resolve_storage "$TEMPLATE_VM_ID")"; then
  list_storages
  die "Set STORAGE to a datastore name (export STORAGE=local). Or fix template $TEMPLATE_VM_ID disk config."
fi

if ! pvesm status | awk '{print $1}' | grep -qx "$STORAGE"; then
  list_storages
  die "Storage '$STORAGE' not found on this node"
fi

echo "==> Cloning template $TEMPLATE_VM_ID -> VM $TERRAFORM_VM_ID ($TERRAFORM_VM_NAME) on storage $STORAGE"
qm clone "$TEMPLATE_VM_ID" "$TERRAFORM_VM_ID" \
  --name "$TERRAFORM_VM_NAME" \
  --full 1 \
  --storage "$STORAGE"

echo "==> CPU / memory"
qm set "$TERRAFORM_VM_ID" --cores "$CORES" --memory "$MEMORY_MB"

echo "==> Network on $BRIDGE"
qm set "$TERRAFORM_VM_ID" --net0 "virtio,bridge=${BRIDGE}"

echo "==> Resize boot disk to ${DISK_GB}G (if scsi0 exists)"
if qm config "$TERRAFORM_VM_ID" | grep -q '^scsi0:'; then
  qm resize "$TERRAFORM_VM_ID" scsi0 "${DISK_GB}G" || echo "WARN: qm resize failed — set disk size manually in the UI"
elif qm config "$TERRAFORM_VM_ID" | grep -q '^virtio0:'; then
  qm resize "$TERRAFORM_VM_ID" virtio0 "${DISK_GB}G" || echo "WARN: qm resize failed — set disk size manually in the UI"
else
  echo "WARN: no scsi0/virtio0 disk found; set disk size in Proxmox UI"
fi

echo "==> Enable QEMU guest agent in VM config"
qm set "$TERRAFORM_VM_ID" --agent 1

echo "==> Start VM"
qm start "$TERRAFORM_VM_ID"

cat <<EOF

VM $TERRAFORM_VM_ID ($TERRAFORM_VM_NAME) is starting.

Next on the guest (console or SSH after netplan):
  1. Static IP 192.168.100.40/24 on $BRIDGE — see infra/netplan/terraform-runner.yaml.example
  2. hostnamectl set-hostname terraform-runner
  3. bash scripts/bootstrap-terraform-vm.sh  (from this repo on the guest, as root)

Docs: docs/terraform-runner-vm.md
EOF
