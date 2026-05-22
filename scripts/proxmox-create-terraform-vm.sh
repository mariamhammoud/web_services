#!/usr/bin/env bash
# Run on the Proxmox host (root). Clones a template into the Terraform runner VM.
# Guest IP/hostname: configure netplan + scripts/bootstrap-terraform-vm.sh after first boot.
set -euo pipefail

TEMPLATE_VM_ID="${TEMPLATE_VM_ID:-}"
TERRAFORM_VM_ID="${TERRAFORM_VM_ID:-110}"
TERRAFORM_VM_NAME="${TERRAFORM_VM_NAME:-terraform-runner}"
# Optional: target storage for a full clone. Leave unset to clone on the template's pool (recommended).
STORAGE="${STORAGE:-}"
BRIDGE="${BRIDGE:-vmbr1}"
CORES="${CORES:-2}"
MEMORY_MB="${MEMORY_MB:-4096}"
DISK_GB="${DISK_GB:-32}"
# full | linked — linked clone is faster and works when template base disk paths are valid
CLONE_MODE="${CLONE_MODE:-full}"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

list_storages() {
  echo "Storages on this node:"
  pvesm status -content images,rootdir 2>/dev/null || pvesm status
}

template_boot_disk_line() {
  local template_id="$1"
  qm config "$template_id" | grep -E '^(scsi0|virtio0|ide0|sata0):' | head -1 || true
}

template_disk_volid() {
  local line="$1"
  [[ -n "$line" ]] || return 1
  echo "$line" | sed -E 's/^[^:]+:[[:space:]]*//' | cut -d, -f1
}

disk_volume_ok() {
  local vmid="$1"
  local line volid storage
  line="$(template_boot_disk_line "$vmid")"
  volid="$(template_disk_volid "$line")" || return 1
  storage="${volid%%:*}"
  if pvesm list "$storage" --vmid "$vmid" 2>/dev/null | grep -qF "$volid"; then
    return 0
  fi
  local fpath
  if fpath="$(pvesm path "$volid" 2>/dev/null)" && [[ -f "$fpath" ]]; then
    return 0
  fi
  return 1
}

# Prefer TEMPLATE_VM_ID, then cluster nodes 101-104 (template 100 often has a stale base-* path).
find_clone_source() {
  local requested="${1:-}"
  local -a candidates=()
  if [[ -n "$requested" ]]; then
    candidates+=("$requested")
  fi
  local id
  for id in 101 102 103 104 100; do
    [[ "$id" == "$requested" ]] && continue
    candidates+=("$id")
  done
  local vmid line volid
  for vmid in "${candidates[@]}"; do
    if ! qm status "$vmid" &>/dev/null; then
      continue
    fi
    if disk_volume_ok "$vmid"; then
      line="$(template_boot_disk_line "$vmid")"
      volid="$(template_disk_volid "$line")"
      echo "==> Clone source VM $vmid (boot disk exists: $volid)" >&2
      if [[ -n "$requested" && "$vmid" != "$requested" ]]; then
        echo "WARN: VM $requested disk missing; using VM $vmid instead. Set TEMPLATE_VM_ID=$vmid to silence." >&2
      fi
      echo "$vmid"
      return 0
    fi
    line="$(template_boot_disk_line "$vmid")"
    volid="$(template_disk_volid "$line" 2>/dev/null || echo "?")"
    echo "WARN: VM $vmid boot disk not on storage: ${volid:-none}" >&2
  done
  return 1
}

clone_vm() {
  local template_id="$1"
  local new_id="$2"
  local name="$3"
  local args=(clone "$template_id" "$new_id" --name "$name")

  if [[ "$CLONE_MODE" == "linked" ]]; then
    echo "==> Linked clone (CLONE_MODE=linked)" >&2
    qm "${args[@]}"
    return 0
  fi

  if [[ -n "$STORAGE" ]]; then
    echo "==> Full clone to storage: $STORAGE" >&2
    qm "${args[@]}" --full 1 --storage "$STORAGE"
    return 0
  fi

  echo "==> Full clone on template pool (no --storage; same as template disk)" >&2
  qm "${args[@]}" --full 1
}

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  die "Run as root on the Proxmox host: bash $0"
fi

if qm status "$TERRAFORM_VM_ID" &>/dev/null; then
  die "VM ID $TERRAFORM_VM_ID already exists. Destroy it first: qm stop $TERRAFORM_VM_ID; qm destroy $TERRAFORM_VM_ID"
fi

CLONE_SOURCE_VM_ID="$(find_clone_source "$TEMPLATE_VM_ID")" || {
  echo "Available VMs:" >&2
  qm list >&2
  list_storages >&2
  die "No VM with a boot disk found (tried 101-104 and 100). Fix template 100 or set TEMPLATE_VM_ID=101"
}

if [[ -n "$STORAGE" ]] && ! pvesm status | awk '{print $1}' | grep -qx "$STORAGE"; then
  list_storages
  die "Storage '$STORAGE' not found"
fi

echo "==> Cloning VM $CLONE_SOURCE_VM_ID -> VM $TERRAFORM_VM_ID ($TERRAFORM_VM_NAME)"
if ! clone_vm "$CLONE_SOURCE_VM_ID" "$TERRAFORM_VM_ID" "$TERRAFORM_VM_NAME"; then
  echo "" >&2
  echo "Clone failed. Try:" >&2
  echo "  CLONE_MODE=linked TEMPLATE_VM_ID=$CLONE_SOURCE_VM_ID bash $0" >&2
  echo "  STORAGE=vmdata TEMPLATE_VM_ID=$CLONE_SOURCE_VM_ID bash $0" >&2
  exit 1
fi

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
