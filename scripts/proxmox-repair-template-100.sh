#!/usr/bin/env bash
# Restore template VM 100 boot disk on bigstore (base-100-disk-0.qcow2).
# Run on Proxmox as root. Recreates the template image; normal clones use: qm clone 100 ...
set -euo pipefail

TEMPLATE_VM_ID="${TEMPLATE_VM_ID:-100}"
REPAIR_SOURCE_VM_ID="${REPAIR_SOURCE_VM_ID:-101}"
STORAGE="${STORAGE:-bigstore}"
EXPECTED_VOLID="${STORAGE}:${TEMPLATE_VM_ID}/base-${TEMPLATE_VM_ID}-disk-0.qcow2"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

boot_volid_from_config() {
  local vmid="$1"
  local line
  line="$(qm config "$vmid" | grep -E '^(scsi0|virtio0):' | head -1 || true)"
  [[ -n "$line" ]] || return 1
  echo "$line" | sed -E 's/^[^:]+:[[:space:]]*//' | cut -d, -f1
}

volid_belongs_to_vmid() {
  local volid="$1"
  local vmid="$2"
  [[ "$volid" == *":${vmid}/"* ]]
}

disk_file_exists() {
  local volid="$1"
  local fpath
  fpath="$(pvesm path "$volid" 2>/dev/null || true)"
  [[ -n "$fpath" && -f "$fpath" ]]
}

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  die "Run as root on the Proxmox host"
fi

if ! qm config "$TEMPLATE_VM_ID" &>/dev/null; then
  die "Template VM $TEMPLATE_VM_ID not found"
fi

config_volid="$(boot_volid_from_config "$TEMPLATE_VM_ID")" || die "No boot disk in qm config for VM $TEMPLATE_VM_ID"
source_volid="$(boot_volid_from_config "$REPAIR_SOURCE_VM_ID")" || die "No boot disk in qm config for VM $REPAIR_SOURCE_VM_ID"

echo "==> Template $TEMPLATE_VM_ID scsi0 in config: $config_volid"
echo "==> Expected template volid: $EXPECTED_VOLID"

if volid_belongs_to_vmid "$config_volid" "$TEMPLATE_VM_ID" && disk_file_exists "$config_volid"; then
  echo "Template $TEMPLATE_VM_ID disk OK: $config_volid"
  echo "Clone with: TEMPLATE_VM_ID=100 bash scripts/proxmox-create-terraform-vm.sh"
  exit 0
fi

if ! volid_belongs_to_vmid "$config_volid" "$TEMPLATE_VM_ID"; then
  echo "WARN: Template $TEMPLATE_VM_ID points at another VM's disk ($config_volid). Will fix after repair." >&2
fi

if disk_file_exists "$EXPECTED_VOLID"; then
  echo "==> Disk file exists at $EXPECTED_VOLID; fixing qm config only"
  qm set "$TEMPLATE_VM_ID" --scsi0 "${EXPECTED_VOLID},iothread=1"
  echo "Done. Clone with: TEMPLATE_VM_ID=100 bash scripts/proxmox-create-terraform-vm.sh"
  exit 0
fi

source_path="$(pvesm path "$source_volid" 2>/dev/null || true)"
[[ -n "$source_path" && -f "$source_path" ]] || die "Source disk missing: $source_volid"

# pvesm path may return a path even when the file/dir does not exist yet.
dest_path="$(pvesm path "$EXPECTED_VOLID" 2>/dev/null || true)"
if [[ -z "$dest_path" ]]; then
  store_root="$(pvesm path "$STORAGE" 2>/dev/null || true)"
  [[ -n "$store_root" ]] || die "Cannot resolve storage path for $STORAGE"
  # Match layout used by VM 101: /zpve/images/images/<vmid>/...
  if [[ -d "${store_root}/images/${REPAIR_SOURCE_VM_ID}" ]]; then
    dest_dir="${store_root}/images/${TEMPLATE_VM_ID}"
  else
    dest_dir="${store_root}/${TEMPLATE_VM_ID}"
  fi
  mkdir -p "$dest_dir"
  dest_path="${dest_dir}/base-${TEMPLATE_VM_ID}-disk-0.qcow2"
fi
mkdir -p "$(dirname "$dest_path")"

if [[ -f "$dest_path" ]]; then
  die "Refusing to overwrite: $dest_path"
fi

echo "==> Copy source VM $REPAIR_SOURCE_VM_ID disk -> template $TEMPLATE_VM_ID"
echo "    From: $source_path"
echo "    To:   $dest_path"
echo "    (may take several minutes)"
if [[ "${REPAIR_CONFIRM:-}" != "yes" ]]; then
  read -r -p "Continue? [y/N] " confirm
  [[ "$confirm" =~ ^[yY]$ ]] || die "Aborted (set REPAIR_CONFIRM=yes to skip prompt)"
fi

qm stop "$TEMPLATE_VM_ID" 2>/dev/null || true
qm unlock "$TEMPLATE_VM_ID" 2>/dev/null || true

echo "==> mkdir -p $(dirname "$dest_path")"
mkdir -p "$(dirname "$dest_path")"

echo "==> qemu-img convert -> $dest_path"
qemu-img convert -p -O qcow2 "$source_path" "$dest_path"

pvesm scan "$STORAGE" 2>/dev/null || true

echo "==> Point template $TEMPLATE_VM_ID scsi0 at $EXPECTED_VOLID"
qm set "$TEMPLATE_VM_ID" --scsi0 "${EXPECTED_VOLID},iothread=1"

pvesm list "$STORAGE" --vmid "$TEMPLATE_VM_ID" || true

echo ""
echo "Template $TEMPLATE_VM_ID repaired."
echo "  export TEMPLATE_VM_ID=100"
echo "  bash scripts/proxmox-create-terraform-vm.sh"
