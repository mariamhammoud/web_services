#!/usr/bin/env bash
# Upgrade Terraform on terraform-runner (or any Linux host). Run as root.
#
#   sudo bash scripts/terraform-upgrade.sh
#   sudo TERRAFORM_VERSION=1.14.9 bash scripts/terraform-upgrade.sh
#
set -euo pipefail

TERRAFORM_VERSION="${TERRAFORM_VERSION:-latest}"
REMOVE_APT_TERRAFORM="${REMOVE_APT_TERRAFORM:-1}"

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "Run as root: sudo bash $0" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=terraform-install.sh
source "${SCRIPT_DIR}/terraform-install.sh"

export DEBIAN_FRONTEND=noninteractive

echo "==> Ensure curl, unzip, python3"
apt-get update -qq
apt-get install -y -qq ca-certificates curl python3 unzip

echo "==> Install/upgrade Terraform (${TERRAFORM_VERSION})"
_tf_ver="$(terraform_install_resolve_version "${TERRAFORM_VERSION}")"
terraform_install_binary "${_tf_ver}"
echo "    installed ${_tf_ver} -> /usr/local/bin/terraform"

if [[ "${REMOVE_APT_TERRAFORM}" == "1" ]]; then
  terraform_install_remove_apt_package
fi

terraform_install_verify

cat <<EOF

Done. Open a new shell or run: hash -r

If 'which terraform' is still /usr/bin/terraform, your PATH may omit /usr/local/bin.
Use: export PATH="/usr/local/bin:\$PATH"
EOF
