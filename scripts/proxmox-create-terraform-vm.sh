#!/usr/bin/env bash
# Run on the Proxmox host (root). Clones template VM 100 into new VMs (e.g. terraform-runner).
# Guest IP/hostname: configure netplan + scripts/bootstrap-terraform-vm.sh after first boot.
set -euo pipefail

TEMPLATE_VM_ID="${TEMPLATE_VM_ID:-100}"
TERRAFORM_VM_ID="${TERRAFORM_VM_ID:-110}"
TERRAFORM_VM_NAME="${TERRAFORM_VM_NAME:-terraform-runner}"
STORAGE="${STORAGE:-}"
BRIDGE="${BRIDGE:-vmbr1}"
CORES="${CORES:-2}"
MEMORY_MB="${MEMORY_MB:-4096}"
DISK_GB="${DISK_GB:-32}"
CLONE_MODE="${CLONE_MODE:-full}"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

template_boot_disk_line() {
  qm config "$1" | grep -E '^(scsi0|virtio0|ide0|sata0):' | head -1 || true
}

template_disk_volid() {
  local line="$1"
  [[ -n "$line" ]] || return 1
  echo "$line" | sed -E 's/^[^:]+:[[:space:]]*//' | cut -d, -f1
}

template_disk_ok() {
  local vmid="$1"
  local line volid storage fpath
  line="$(template_boot_disk_line "$vmid")"
  volid="$(template_disk_volid "$line")" || return 1
  # Template must use its own VMID in the volume path (not e.g. :101/ on template 100).
  [[ "$volid" == *":${vmid}/"* ]] || return 1
  storage="${volid%%:*}"
  if pvesm list "$storage" --vmid "$vmid" 2>/dev/null | grep -qF "$volid"; then
    return 0
  fi
  fpath="$(pvesm path "$volid" 2>/dev/null || true)"
  [[ -n "$fpath" && -f "$fpath" ]]
}

clone_vm() {
  local template_id="$1"
  local new_id="$2"
  local name="$3"
  local args=(clone "$template_id" "$new_id" --name "$name")

  if [[ "$CLONE_MODE" == "linked" ]]; then
    echo "==> Linked clone from template $template_id" >&2
    qm "${args[@]}"
    return 0
  fi
  if [[ -n "$STORAGE" ]]; then
    echo "==> Full clone from template $template_id to storage $STORAGE" >&2
    qm "${args[@]}" --full 1 --storage "$STORAGE"
    return 0
  fi
  echo "==> Full clone from template $template_id" >&2
  qm "${args[@]}" --full 1
}

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  die "Run as root on the Proxmox host: bash $0"
fi

if [[ "$TEMPLATE_VM_ID" != "100" ]]; then
  echo "WARN: This project uses template VM 100. TEMPLATE_VM_ID=$TEMPLATE_VM_ID" >&2
fi

if qm status "$TERRAFORM_VM_ID" &>/dev/null; then
  die "VM $TERRAFORM_VM_ID already exists. To recreate from template 100: qm stop $TERRAFORM_VM_ID; qm destroy $TERRAFORM_VM_ID"
fi

if ! qm config "$TEMPLATE_VM_ID" &>/dev/null; then
  die "Template VM $TEMPLATE_VM_ID not found"
fi

line="$(template_boot_disk_line "$TEMPLATE_VM_ID")"
volid="$(template_disk_volid "$line")" || die "Template $TEMPLATE_VM_ID has no boot disk in qm config"

if ! template_disk_ok "$TEMPLATE_VM_ID"; then
  echo "Template $TEMPLATE_VM_ID boot disk missing on storage: $volid" >&2
  echo "Repair template 100 first (one-time, copies disk file from a healthy VM):" >&2
  echo "  bash scripts/proxmox-repair-template-100.sh" >&2
  echo "Then clone only from 100:" >&2
  echo "  export TEMPLATE_VM_ID=100" >&2
  echo "  bash scripts/proxmox-create-terraform-vm.sh" >&2
  exit 1
fi

echo "==> Template $TEMPLATE_VM_ID boot disk OK: $volid"

if [[ -n "$STORAGE" ]] && ! pvesm status | awk '{print $1}' | grep -qx "$STORAGE"; then
  die "Storage '$STORAGE' not found"
fi

echo "==> Cloning template $TEMPLATE_VM_ID -> VM $TERRAFORM_VM_ID ($TERRAFORM_VM_NAME)"
if ! clone_vm "$TEMPLATE_VM_ID" "$TERRAFORM_VM_ID" "$TERRAFORM_VM_NAME"; then
  die "Clone from template $TEMPLATE_VM_ID failed. See docs/terraform-runner-vm.md"
fi

echo "==> CPU / memory"
qm set "$TERRAFORM_VM_ID" --cores "$CORES" --memory "$MEMORY_MB"

echo "==> Network on $BRIDGE"
qm set "$TERRAFORM_VM_ID" --net0 "virtio,bridge=${BRIDGE}"

echo "==> Boot disk size (grow only; shrinking is not supported)"
current_bytes="$(qm disk info "$TERRAFORM_VM_ID" scsi0 2>/dev/null | awk '/disk size/ {print $3}' || true)"
if [[ -n "$current_bytes" ]]; then
  target_bytes=$((DISK_GB * 1024 * 1024 * 1024))
  if (( current_bytes < target_bytes )); then
    qm resize "$TERRAFORM_VM_ID" scsi0 "${DISK_GB}G" || echo "WARN: resize failed"
  else
    echo "    Disk already >= ${DISK_GB}G — skip resize"
  fi
else
  qm resize "$TERRAFORM_VM_ID" scsi0 "${DISK_GB}G" 2>/dev/null || echo "WARN: resize skipped"
fi

echo "==> Enable QEMU guest agent"
qm set "$TERRAFORM_VM_ID" --agent 1

echo "==> Start VM"
qm start "$TERRAFORM_VM_ID"

cat <<EOF

VM $TERRAFORM_VM_ID ($TERRAFORM_VM_NAME) started (cloned from template $TEMPLATE_VM_ID).

Next on the guest (as root):
  1. Netplan 192.168.100.40/24 — infra/netplan/terraform-runner.yaml.example
  2. hostnamectl set-hostname terraform-runner
  3. bash scripts/bootstrap-terraform-vm.sh

Docs: docs/terraform-runner-vm.md
EOF
