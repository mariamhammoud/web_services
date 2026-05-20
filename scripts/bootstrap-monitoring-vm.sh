#!/usr/bin/env bash
# Run on 192.168.100.30 (monitoring VM) as a user with sudo, before or after k3s join.
# Sets hostname to k8s-worker-monitoring and optional k3s agent node-name.
set -euo pipefail

NEW_HOSTNAME="${NEW_HOSTNAME:-k8s-worker-monitoring}"

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  exec sudo NEW_HOSTNAME="$NEW_HOSTNAME" K3S_URL="${K3S_URL:-}" K3S_TOKEN="${K3S_TOKEN:-}" "$0" "$@"
fi

hostnamectl set-hostname "$NEW_HOSTNAME"
if grep -q '^127.0.1.1' /etc/hosts; then
  sed -i "s/^127.0.1.1.*/127.0.1.1 ${NEW_HOSTNAME}/" /etc/hosts
else
  echo "127.0.1.1 ${NEW_HOSTNAME}" >> /etc/hosts
fi

if [[ -n "${K3S_URL:-}" && -n "${K3S_TOKEN:-}" ]]; then
  mkdir -p /etc/rancher/k3s
  printf '%s\n' "node-name: ${NEW_HOSTNAME}" > /etc/rancher/k3s/config.yaml
  export INSTALL_K3S_EXEC="${INSTALL_K3S_EXEC:---node-name=${NEW_HOSTNAME}}"
  ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  exec env K3S_URL="$K3S_URL" K3S_TOKEN="$K3S_TOKEN" INSTALL_K3S_EXEC="$INSTALL_K3S_EXEC" \
    bash "$ROOT/scripts/k3s-install-agent.sh"
fi

hostname
echo "Done. Hostname is $(hostname)."
