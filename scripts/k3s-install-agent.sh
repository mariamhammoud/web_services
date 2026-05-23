#!/usr/bin/env bash
# Join this host to an existing k3s cluster as an agent.
# Run on each worker VM as root.
#
# Required env:
#   K3S_URL   e.g. https://192.168.100.10:6443
#   K3S_TOKEN value from k3s-print-join-token.sh on the server
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "Run as root, e.g.: sudo $0" >&2
  exit 1
fi

if [[ -z "${K3S_URL:-}" || -z "${K3S_TOKEN:-}" ]]; then
  echo "Set K3S_URL and K3S_TOKEN, e.g.:" >&2
  echo "  sudo K3S_URL=https://192.168.100.10:6443 K3S_TOKEN='<token>' $0" >&2
  exit 1
fi

if systemctl is-active --quiet k3s 2>/dev/null; then
  echo "This host runs k3s server. Agents should use k3s-agent only." >&2
  exit 1
fi

if systemctl is-active --quiet k3s-agent 2>/dev/null && [[ -z "${INSTALL_K3S_VERSION:-}" ]]; then
  echo "k3s-agent is already active; nothing to do."
  exit 0
fi

echo "Installing k3s agent joining ${K3S_URL}..."
curl -sfL https://get.k3s.io | \
  INSTALL_K3S_VERSION="${INSTALL_K3S_VERSION:-}" \
  INSTALL_K3S_EXEC="${INSTALL_K3S_EXEC:-}" \
  K3S_URL="${K3S_URL}" \
  K3S_TOKEN="${K3S_TOKEN}" \
  sh -s - agent

systemctl enable k3s-agent
systemctl restart k3s-agent
echo "k3s agent installed and joined."
k3s --version 2>/dev/null || true
