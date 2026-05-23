#!/usr/bin/env bash
# Create terraform@pve user, PVEVMAdmin ACL, and API token for Terraform. Run on Proxmox as root.
set -euo pipefail
set +H  # avoid history expansion on token ids containing !

TF_USER="${TF_USER:-terraform@pve}"
TOKEN_ID="${TOKEN_ID:-terraform}"
ROLE="${ROLE:-PVEVMAdmin}"
ACL_PATH="${ACL_PATH:-/}"
OUT_FILE="${OUT_FILE:-/root/terraform-proxmox-api-token.env}"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

parse_token_secret() {
  local output="$1"
  local secret
  # pveum table output: │ value │ uuid │
  secret="$(echo "$output" | sed -n 's/.*│ value[[:space:]]*│[[:space:]]*\([^│]*\).*/\1/p' | tr -d ' \t')"
  if [[ -n "$secret" ]]; then
    echo "$secret"
    return 0
  fi
  echo "$output" | awk -F= '/secret|value/ {gsub(/ /, "", $2); print $2}' | head -1
}

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  die "Run as root on the Proxmox host: bash $0"
fi

command -v pveum >/dev/null 2>&1 || die "pveum not found — run on the Proxmox node"

if ! pveum user list 2>/dev/null | awk '{print $1}' | grep -qx "$TF_USER"; then
  echo "==> Create user $TF_USER"
  pveum user add "$TF_USER" --comment "Terraform automation" || die "pveum user add failed"
else
  echo "==> User $TF_USER already exists"
fi

echo "==> ACL: $ROLE on $ACL_PATH for $TF_USER"
pveum aclmod "$ACL_PATH" --users "$TF_USER" --roles "$ROLE" 2>/dev/null || \
  pveum aclmod "$ACL_PATH" -user "$TF_USER" -role "$ROLE"

token_output=""
if pveum user token list "$TF_USER" 2>/dev/null | grep -qw "$TOKEN_ID"; then
  echo "==> Token ${TF_USER}!${TOKEN_ID} already exists"
  if [[ -f "$OUT_FILE" ]] && grep -q '^PROXMOX_API_TOKEN=' "$OUT_FILE"; then
    echo "    Using existing $OUT_FILE"
    # shellcheck disable=SC1090
    source "$OUT_FILE"
    full_token="$PROXMOX_API_TOKEN"
  else
    die "Token exists but secret unknown. Remove it: pveum user token remove $TF_USER $TOKEN_ID — then re-run this script."
  fi
else
  echo "==> Create API token ${TF_USER}!${TOKEN_ID} (privilege separation)"
  token_output="$(pveum user token add "$TF_USER" "$TOKEN_ID" --privsep=1 2>&1)"
  echo "$token_output"
  secret="$(parse_token_secret "$token_output")"
  [[ -n "$secret" ]] || die "Could not parse token secret from pveum output"
  full_token="${TF_USER}!${TOKEN_ID}=${secret}"
fi

echo "==> ACL for token on $ACL_PATH"
pveum aclmod "$ACL_PATH" --tokens "${TF_USER}!${TOKEN_ID}" --roles "$ROLE" 2>/dev/null || \
  pveum aclmod "$ACL_PATH" -token "${TF_USER}!${TOKEN_ID}" -role "$ROLE"

cat >"$OUT_FILE" <<EOF
# Proxmox API token for Terraform — keep secret, mode 600
TF_USER=$TF_USER
TOKEN_ID=$TOKEN_ID
PROXMOX_API_TOKEN=$full_token
PROXMOX_ENDPOINT=https://192.168.100.1:8006
PROXMOX_NODE_NAME=sd-178529
EOF
chmod 600 "$OUT_FILE"

printf '\nToken saved to %s\n\n' "$OUT_FILE"
printf '%s\n' 'Add to terraform/terraform.tfvars on terraform-runner at 192.168.100.40:'
printf '\n'
printf '  proxmox_endpoint     = "https://192.168.100.1:8006"\n'
printf '  proxmox_node_name    = "sd-178529"\n'
printf '  proxmox_insecure_tls = true\n'
printf '  proxmox_api_token    = "%s"\n' "$full_token"
printf '  template_vm_id       = 100\n'
printf '  datastore_id         = "bigstore"\n'
printf '\nTest:\n'
printf '  curl -sk -H "Authorization: PVEAPIToken=%s" \\\n' "$full_token"
printf '    https://192.168.100.1:8006/api2/json/version\n'
