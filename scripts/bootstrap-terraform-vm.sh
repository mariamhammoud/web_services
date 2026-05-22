#!/usr/bin/env bash
# Run on the Terraform runner VM (192.168.100.40) after netplan is applied.
set -euo pipefail

HOSTNAME="${HOSTNAME:-terraform-runner}"
TERRAFORM_VERSION="${TERRAFORM_VERSION:-1.9.8}"

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  exec sudo HOSTNAME="$HOSTNAME" TERRAFORM_VERSION="$TERRAFORM_VERSION" "$0" "$@"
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
  qemu-guest-agent \
  unzip

systemctl enable qemu-guest-agent
systemctl start qemu-guest-agent || true

if ! command -v terraform >/dev/null 2>&1; then
  echo "==> Install Terraform ${TERRAFORM_VERSION}"
  install -d /usr/share/keyrings
  curl -fsSL https://apt.releases.hashicorp.com/gpg | gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
  echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(. /etc/os-release && echo "${VERSION_CODENAME:-$UBUNTU_CODENAME}") main" \
    > /etc/apt/sources.list.d/hashicorp.list
  apt-get update -qq
  apt-get install -y -qq "terraform=${TERRAFORM_VERSION}*"
fi

echo "==> Versions"
terraform version
git --version

cat <<'EOF'

Bootstrap complete.

Suggested next steps (as your normal user, not root):
  git clone <your-repo-url> ~/web_services
  cd ~/web_services/terraform
  cp terraform.tfvars.example terraform.tfvars
  # Edit API token + template_vm_id, then:
  bash ../scripts/terraform-init.sh

Test Proxmox API from this VM:
  curl -sk https://192.168.100.1:8006/api2/json/version

See docs/terraform-runner-vm.md and docs/terraform.md
EOF
