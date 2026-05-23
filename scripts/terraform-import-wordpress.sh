#!/usr/bin/env bash
# Import k8s-worker-wordpress (192.168.100.12) into Terraform state.
# Prerequisite: VM exists in Proxmox; cluster_vms.k8s-worker-wordpress enabled in terraform.tfvars.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TF_DIR="$ROOT/terraform"
WORDPRESS_VM_ID="${WORDPRESS_VM_ID:-105}"
IMPORT_ADDR='proxmox_virtual_environment_vm.cluster["k8s-worker-wordpress"]'

cd "$TF_DIR"

if [[ ! -f terraform.tfvars ]]; then
  echo "Missing terraform.tfvars — enable k8s-worker-wordpress in cluster_vms first." >&2
  exit 1
fi

NODE="$(grep -E '^[[:space:]]*proxmox_node_name[[:space:]]*=' terraform.tfvars | head -1 | sed -E 's/.*=[[:space:]]*"?([^"]+)"?.*/\1/')"
[[ -n "$NODE" ]] || die "Set proxmox_node_name in terraform.tfvars"

if ! grep -q 'k8s-worker-wordpress' terraform.tfvars; then
  echo "Add to terraform.tfvars (adjust vm_id if qm list differs):" >&2
  cat >&2 <<'EOF'
# In terraform/terraform.tfvars (partial override is OK):
cluster_vms = {
  k8s-worker-wordpress = {
    vm_id   = 105
    enabled = true
  }
}
EOF
  exit 1
fi

if terraform state show "$IMPORT_ADDR" >/dev/null 2>&1; then
  echo "Already in state: $IMPORT_ADDR"
  exit 0
fi

import_id="${NODE}/${WORDPRESS_VM_ID}"
echo "IMPORT k8s-worker-wordpress -> $import_id"
echo "Confirm on Proxmox: qm config $WORDPRESS_VM_ID | grep -E 'name|scsi0'"
terraform import "$IMPORT_ADDR" "$import_id"
echo ""
echo "Next: cd $TF_DIR && terraform plan"
echo "      (align tfvars if CPU/RAM/name drift appears)"
