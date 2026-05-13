#!/usr/bin/env bash
# Install k3s as the first server (control plane + default kubeconfig).
# Run on the designated server VM (e.g. k8s-master) as root.
# Docs: https://docs.k3s.io/quick-start
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "Run as root, e.g.: sudo $0" >&2
  exit 1
fi

if systemctl is-active --quiet k3s 2>/dev/null; then
  echo "k3s server service is already active; nothing to do."
  exit 0
fi

if systemctl is-active --quiet k3s-agent 2>/dev/null; then
  echo "This host is running k3s-agent. Do not install the server on an agent node." >&2
  exit 1
fi

echo "Installing k3s server (official installer)..."
curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="${INSTALL_K3S_EXEC:-}" sh -s - server --write-kubeconfig-mode 644

echo "k3s server installed. kubeconfig: /etc/rancher/k3s/k3s.yaml"
echo "Next: on an agent VM run k3s-install-agent.sh with K3S_URL and K3S_TOKEN."
echo "Token (server only): sudo ${SCRIPT_DIR}/k3s-print-join-token.sh"
