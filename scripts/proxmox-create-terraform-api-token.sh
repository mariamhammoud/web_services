#!/usr/bin/env bash
# Create terraform@pve user, PVEVMAdmin ACL, and API token for Terraform. Run on Proxmox as root.
set -euo pipefail

TF_USER="${TF_USER:-terraform@pve}"
TOKEN_ID="${TOKEN_ID:-terraform}"
ROLE="${ROLE:-PVEVMAdmin}"
ACL_PATH="${ACL_PATH:-/}"
OUT_FILE="${OUT_FILE:-/root/terraform-proxmox-api-token.env}"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  die "Run as root on the Proxmox host: bash $0"
fi

command -v pveum >/dev/null 2>&1 || die "pveum not found — run on the Proxmox node"

realm="${TF_USER#*@}"
username="${TF_USER%@*}"

if ! pveum user list 2>/dev/null | awk '{print $1}' | grep -qx "$TF_USER"; then
  echo "==> Create user $TF_USER"
  pveum user add "$TF_USER" --comment "Terraform automation" || die "pveum user add failed"
else
  echo "==> User $TF_USER already exists"
fi

echo "==> ACL: $ROLE on $ACL_PATH for $TF_USER"
pveum aclmod "$ACL_PATH" --users "$TF_USER" --roles "$ROLE" 2>/dev/null || \
  pveum aclmod "$ACL_PATH" -user "$TF_USER" -role "$ROLE"

if pveum user token list "$TF_USER" 2>/dev/null | grep -qw "$TOKEN_ID"; then
  echo "WARN: Token $TF_USER!$TOKEN_ID already exists." >&2
  echo "      Revoke first: pveum user token remove $TF_USER $TOKEN_ID" >&2
  read -r -p "Remove and recreate? [y/N] " confirm
  [[ "$confirm" =~ ^[yY]$ ]] || die "Aborted"
  pveum user token remove "$TF_USER" "$TOKEN_ID"
fi

echo "==> Create API token $TF_USER!$TOKEN_ID (privilege separation)"
token_output="$(pveum user token add "$TF_USER" "$TOKEN_ID" --privsep=1 2>&1)"
echo "$token_output"

secret="$(echo "$token_output" | awk -F= '/secret/ {print $2}' | tr -d " \t'\"")
if [[ -z "$secret" ]]; then
  secret="$(pveum user token generate-secret "$TF_USER" "$TOKEN_ID" 2>/dev/null || true)"
fi
[[ -n "$secret" ]] || die "Could not parse token secret from pveum output"

full_token="${TF_USER}!${TOKEN_ID}=${secret}"

echo "==> ACL for token on $ACL_PATH"
pveum aclmod "$ACL_PATH" --tokens "${TF_USER}!${TOKEN_ID}" --roles "$ROLE" 2>/dev/null || \
  pveum aclmod "$ACL_PATH" -token "${TF_USER}!${TOKEN_ID}" -role "$ROLE"

cat >"$OUT_FILE" <<EOF
# Proxmox API token for Terraform — keep secret, mode 600
# Source on terraform-runner: export TF_VAR_proxmox_api_token='...'
TF_USER=$TF_USER
TOKEN_ID=$TOKEN_ID
PROXMOX_API_TOKEN=$full_token
PROXMOX_ENDPOINT=https://192.168.100.1:8006
PROXMOX_NODE_NAME=sd-178529
EOF
chmod 600 "$OUT_FILE"

echo ""
echo "Token saved to $OUT_FILE"
echo ""
echo "Add to terraform/terraform.tfvars on terraform-runner (192.168.100.40):"
echo ""
echo "  proxmox_endpoint     = \"https://192.168.100.1:8006\""
echo "  proxmox_node_name    = \"sd-178529\""
echo "  proxmox_insecure_tls = true"
echo "  proxmox_api_token    = \"$full_token\""
echo "  template_vm_id       = 100"
echo "  datastore_id         = \"bigstore\""
echo ""
echo "Test:"
echo "  curl -sk -H \"Authorization: PVEAPIToken=$full_token\" \\"
echo "    https://192.168.100.1:8006/api2/json/version"
