#!/usr/bin/env bash
# Restore template VM 100 boot disk on bigstore (missing base-100-disk-0.qcow2).
# Run on Proxmox as root. Does NOT change clone policy — only recreates the template image.
#
# Uses an existing VM disk as the source file (default 101). This is a one-time repair,
# not the normal clone path for new VMs (those use: qm clone 100 ...).
set -euo pipefail

TEMPLATE_VM_ID="${TEMPLATE_VM_ID:-100}"
REPAIR_SOURCE_VM_ID="${REPAIR_SOURCE_VM_ID:-101}"
STORAGE="${STORAGE:-bigstore}"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

boot_volid() {
  local vmid="$1"
  local line
  line="$(qm config "$vmid" | grep -E '^(scsi0|virtio0):' | head -1 || true)"
  [[ -n "$line" ]] || return 1
  echo "$line" | sed -E 's/^[^:]+:[[:space:]]*//' | cut -d, -f1
}

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  die "Run as root on the Proxmox host"
fi

if ! qm config "$TEMPLATE_VM_ID" &>/dev/null; then
  die "Template VM $TEMPLATE_VM_ID not found"
fi

template_volid="$(boot_volid "$TEMPLATE_VM_ID")" || die "No boot disk in qm config for VM $TEMPLATE_VM_ID"
source_volid="$(boot_volid "$REPAIR_SOURCE_VM_ID")" || die "No boot disk in qm config for VM $REPAIR_SOURCE_VM_ID"

template_path="$(pvesm path "$template_volid" 2>/dev/null || true)"
if [[ -n "$template_path" && -f "$template_path" ]]; then
  echo "Template disk already exists: $template_volid ($template_path)"
  echo "Nothing to do. Clone with: TEMPLATE_VM_ID=$TEMPLATE_VM_ID bash scripts/proxmox-create-terraform-vm.sh"
  exit 0
fi

source_path="$(pvesm path "$source_volid" 2>/dev/null || true)"
[[ -n "$source_path" && -f "$source_path" ]] || die "Source disk missing: $source_volid"

echo "==> Repair template $TEMPLATE_VM_ID"
echo "    Expected: $template_volid"
echo "    Copy from VM $REPAIR_SOURCE_VM_ID: $source_volid"
echo "    Source file: $source_path"
echo ""
echo "This may take several minutes for large disks."
if [[ "${REPAIR_CONFIRM:-}" != "yes" ]]; then
  read -r -p "Continue? [y/N] " confirm
  [[ "$confirm" =~ ^[yY]$ ]] || die "Aborted (set REPAIR_CONFIRM=yes to skip prompt)"
fi

qm stop "$TEMPLATE_VM_ID" 2>/dev/null || true
qm unlock "$TEMPLATE_VM_ID" 2>/dev/null || true

dest_path="$(pvesm path "$template_volid" 2>/dev/null || true)"
if [[ -z "$dest_path" ]]; then
  # bigstore:100/base-100-disk-0.qcow2 -> /zpve/images/images/100/base-100-disk-0.qcow2
  dest_dir="$(pvesm path "$STORAGE")/images/${TEMPLATE_VM_ID}"
  mkdir -p "$dest_dir"
  dest_path="${dest_dir}/base-${TEMPLATE_VM_ID}-disk-0.qcow2"
fi
mkdir -p "$(dirname "$dest_path")"

if [[ -f "$dest_path" ]]; then
  die "Refusing to overwrite existing file: $dest_path"
fi

echo "==> qemu-img convert -> $dest_path"
qemu-img convert -p -O qcow2 "$source_path" "$dest_path"

echo "==> Refresh storage index"
pvesm scan "$STORAGE" || true

if pvesm list "$STORAGE" --vmid "$TEMPLATE_VM_ID" 2>/dev/null | grep -qF "$template_volid"; then
  echo "OK: $template_volid is visible in pvesm"
else
  echo "WARN: volid not listed yet; check: pvesm list $STORAGE --vmid $TEMPLATE_VM_ID"
fi

echo ""
echo "Template $TEMPLATE_VM_ID repaired. Clone new VMs only from 100:"
echo "  export TEMPLATE_VM_ID=100"
echo "  bash scripts/proxmox-create-terraform-vm.sh"
