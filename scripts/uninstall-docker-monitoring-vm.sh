#!/usr/bin/env bash
# Remove Docker Engine and Compose from k8s-worker-monitoring (192.168.100.30).
# k3s runs pods via containerd — Docker is not required after monitoring moved in-cluster.
#
# Run on the monitoring VM: bash scripts/uninstall-docker-monitoring-vm.sh
set -euo pipefail

EXPECTED_HOST="${EXPECTED_HOST:-k8s-worker-monitoring}"

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  exec sudo EXPECTED_HOST="$EXPECTED_HOST" "$0" "$@"
fi

HOST="$(hostname -s)"
if [[ "$HOST" != "$EXPECTED_HOST" ]]; then
  echo "WARN: hostname is '${HOST}', expected '${EXPECTED_HOST}'. Continue only if this is the monitoring worker." >&2
  read -r -p "Continue? [y/N] " ans
  [[ "${ans:-}" =~ ^[yY] ]] || exit 1
fi

echo "==> Stop any leftover Compose projects (harmless if none)"
if command -v docker >/dev/null 2>&1; then
  if [[ -d /home/vm/web_services/monitoring ]]; then
    (cd /home/vm/web_services/monitoring && docker compose down --remove-orphans 2>/dev/null) || true
  fi
  docker ps -q 2>/dev/null | xargs -r docker stop 2>/dev/null || true
fi

echo "==> Stop Docker daemon"
systemctl stop docker.socket docker.service 2>/dev/null || true
systemctl disable docker.socket docker.service 2>/dev/null || true

echo "==> Remove Docker packages (k3s keeps its own containerd)"
export DEBIAN_FRONTEND=noninteractive
apt-get remove -y --purge docker.io docker-compose-v2 docker-doc podman-docker 2>/dev/null || true
apt-get autoremove -y
apt-get clean

echo "==> k3s agent (must stay running for monitoring pods)"
if systemctl is-active --quiet k3s-agent; then
  systemctl status k3s-agent --no-pager | head -3
else
  echo "WARN: k3s-agent is not active — fix before leaving this host." >&2
fi

echo "==> Verify Docker CLI gone"
if command -v docker >/dev/null 2>&1; then
  echo "WARN: docker still on PATH — check other packages." >&2
else
  echo "OK: docker command removed"
fi

echo "Done. From k8s-master: kubectl -n monitoring get pods -o wide | grep monitoring"
