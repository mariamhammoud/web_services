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

# Control-plane only: join token file exists. Workers may have a stray server/ dir or k3s.service
# after a mistaken install — do not treat those as server.
k3s_role=""
if [[ -f /var/lib/rancher/k3s/server/node-token ]]; then
  k3s_role="server"
elif [[ -d /var/lib/rancher/k3s/agent ]] || has_unit k3s-agent; then
  k3s_role="agent"
elif has_unit k3s; then
  echo "WARN: k3s.service present but this host is not the cluster server (no node-token)." >&2
  echo "      Treating as agent. Remove mistaken server install if upgrade fails." >&2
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

load_agent_join_env() {
  local env_file=/etc/systemd/system/k3s-agent.service.env
  if [[ -f "$env_file" ]]; then
    # shellcheck disable=SC1090
    set -a
    source "$env_file"
    set +a
  fi
  if [[ -z "${K3S_URL:-}" && -f /etc/rancher/k3s/config.yaml ]]; then
    K3S_URL="$(awk '/^server:/ {print $2; exit}' /etc/rancher/k3s/config.yaml)"
    K3S_TOKEN="$(awk '/^token:/ {sub(/^token:[[:space:]]*/, ""); gsub(/"/, ""); print; exit}' /etc/rancher/k3s/config.yaml)"
  fi
}

if [[ "$k3s_role" == "server" ]]; then
  curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="${TARGET_VERSION}" sh -s - server
  systemctl enable --now k3s
  systemctl restart k3s
  echo "Server upgraded. Verify: kubectl get nodes (from master)"
else
  load_agent_join_env
  if [[ -z "${K3S_URL:-}" || -z "${K3S_TOKEN:-}" ]]; then
    echo "Agent join config missing (K3S_URL / K3S_TOKEN)." >&2
    echo "On k8s-master: sudo bash scripts/k3s-print-join-token.sh" >&2
    echo "On this worker:" >&2
    echo "  sudo K3S_URL=https://192.168.100.10:6443 K3S_TOKEN='<token>' INSTALL_K3S_VERSION=${TARGET_VERSION} bash scripts/k3s-install-agent.sh" >&2
    exit 1
  fi
  echo "Upgrading agent (join URL ${K3S_URL})"
  curl -sfL https://get.k3s.io | \
    INSTALL_K3S_VERSION="${TARGET_VERSION}" \
    K3S_URL="${K3S_URL}" \
    K3S_TOKEN="${K3S_TOKEN}" \
    sh -s - agent
  systemctl enable --now k3s-agent
  systemctl restart k3s-agent
  echo "Agent upgraded on $(hostname)"
fi

k3s --version 2>/dev/null || true
