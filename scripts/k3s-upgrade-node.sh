#!/usr/bin/env bash
# Upgrade k3s server or agent in place. Run as root on each cluster node.
# Example: INSTALL_K3S_VERSION=v1.35.5+k3s1 bash scripts/k3s-upgrade-node.sh
set -euo pipefail

TARGET_VERSION="${INSTALL_K3S_VERSION:-v1.35.5+k3s1}"

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "Run as root on the node: sudo INSTALL_K3S_VERSION=$TARGET_VERSION $0" >&2
  exit 1
fi

echo "==> Upgrading k3s to ${TARGET_VERSION} on $(hostname)"

has_unit() {
  systemctl list-unit-files --type=service --no-legend "${1}.service" 2>/dev/null | grep -q .
}

k3s_role=""
if [[ -d /var/lib/rancher/k3s/server ]] || has_unit k3s; then
  k3s_role="server"
elif [[ -d /var/lib/rancher/k3s/agent ]] || has_unit k3s-agent; then
  k3s_role="agent"
fi

if [[ -z "$k3s_role" ]]; then
  echo "Could not detect k3s server or agent on this host." >&2
  echo "Diagnostics:" >&2
  systemctl list-units --all '*k3s*' 2>/dev/null || true
  ls -la /etc/systemd/system/k3s*.service 2>/dev/null || true
  exit 1
fi

echo "Detected role: ${k3s_role}"

if [[ "$k3s_role" == "server" ]]; then
  curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="${TARGET_VERSION}" sh -s - server
  systemctl enable --now k3s
  systemctl restart k3s
  echo "Server upgraded. Verify: kubectl get nodes (from master)"
else
  curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="${TARGET_VERSION}" sh -s - agent
  systemctl enable --now k3s-agent
  systemctl restart k3s-agent
  echo "Agent upgraded on $(hostname)"
fi

k3s --version 2>/dev/null || true
