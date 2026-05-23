#!/usr/bin/env bash
# Import existing Proxmox VMs into Terraform state (brownfield).
# Requires terraform.tfvars and a prior: bash scripts/terraform-init.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TF_DIR="$ROOT/terraform"

if ! command -v terraform >/dev/null 2>&1; then
  echo "terraform CLI not found." >&2
  exit 1
fi

if [[ ! -f "$TF_DIR/terraform.tfvars" ]]; then
  echo "Missing $TF_DIR/terraform.tfvars — copy from terraform.tfvars.example and configure API access." >&2
  exit 1
fi

cd "$TF_DIR"

# Read proxmox_node_name from tfvars (simple grep; no HCL parser required).
NODE="$(grep -E '^[[:space:]]*proxmox_node_name[[:space:]]*=' terraform.tfvars | head -1 | sed -E 's/.*=[[:space:]]*"?([^"]+)"?.*/\1/')"
if [[ -z "$NODE" ]]; then
  echo "Set proxmox_node_name in terraform.tfvars" >&2
  exit 1
fi

# VM keys and IDs aligned with terraform/locals.tf defaults (enabled only).
declare -A VM_IDS=(
  [k8s-master]=101
  [k8s-worker-mariadb]=102
  [k8s-worker-cicd]=103
  [k8s-worker-monitoring]=104
)

IMPORT_ADDR='proxmox_virtual_environment_vm.cluster'
# bpg/proxmox import format: <node_name>/<vm_id> (not proxmox-ve/node/qemu/id)
IMPORT_PREFIX="${NODE}"

for key in "${!VM_IDS[@]}"; do
  vm_id="${VM_IDS[$key]}"
  addr="${IMPORT_ADDR}[\"${key}\"]"
  import_id="${IMPORT_PREFIX}/${vm_id}"

  if terraform state show "$addr" >/dev/null 2>&1; then
    echo "SKIP  already in state: $key ($vm_id)"
    continue
  fi

  echo "IMPORT $key -> $import_id"
  terraform import "$addr" "$import_id"
done

echo "Done. Run: cd terraform && terraform plan"
