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

if systemctl is-active --quiet k3s 2>/dev/null; then
  curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="${TARGET_VERSION}" sh -s - server
  systemctl restart k3s
  echo "Server upgraded. Verify: kubectl get nodes (from master)"
elif systemctl is-active --quiet k3s-agent 2>/dev/null; then
  curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="${TARGET_VERSION}" sh -s - agent
  systemctl restart k3s-agent
  echo "Agent upgraded on $(hostname)"
else
  echo "Neither k3s nor k3s-agent is active on this host." >&2
  exit 1
fi

k3s --version 2>/dev/null || true
