#!/usr/bin/env bash
# Run on the Terraform runner VM (192.168.100.40) after netplan is applied.
set -euo pipefail

HOSTNAME="${HOSTNAME:-terraform-runner}"
# Empty or "latest" = newest terraform in HashiCorp apt; set e.g. 1.9.8 to pin.
TERRAFORM_VERSION="${TERRAFORM_VERSION:-latest}"

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "Run as root on the guest (e.g. bash $0)" >&2
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive

echo "==> Hostname: $HOSTNAME"
hostnamectl set-hostname "$HOSTNAME"
if grep -q '^127.0.1.1' /etc/hosts; then
  sed -i "s/^127.0.1.1.*/127.0.1.1 ${HOSTNAME}/" /etc/hosts
else
  echo "127.0.1.1 ${HOSTNAME}" >> /etc/hosts
fi

echo "==> Base packages"
apt-get update -qq
apt-get install -y -qq \
  ca-certificates \
  curl \
  git \
  gnupg \
  openssh-client \
  python3 \
  qemu-guest-agent \
  unzip

systemctl enable qemu-guest-agent
systemctl start qemu-guest-agent || true

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=terraform-install.sh
source "${SCRIPT_DIR}/terraform-install.sh"

echo "==> Install/upgrade Terraform"
_tf_ver="$(terraform_install_resolve_version "${TERRAFORM_VERSION}")"
terraform_install_binary "${_tf_ver}"
echo "    installed ${_tf_ver} -> /usr/local/bin/terraform"
terraform_install_remove_apt_package

echo "==> Versions"
export PATH="/usr/local/bin:${PATH}"
terraform_install_verify
git --version

cat <<'EOF'

Bootstrap complete.

Suggested next steps:
  git clone <your-repo-url> ~/web_services
  cd ~/web_services/terraform
  cp terraform.tfvars.example terraform.tfvars
  # Edit API token + template_vm_id, then:
  bash ../scripts/terraform-init.sh

Test Proxmox API from this VM:
  curl -sk https://192.168.100.1:8006/api2/json/version

See docs/terraform-runner-vm.md and docs/terraform.md
EOF
