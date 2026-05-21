#!/usr/bin/env bash
# Install Docker on k8s-worker-monitoring (192.168.100.30) for Prometheus + Grafana Compose.
# Run as a user with sudo: bash scripts/bootstrap-monitoring-docker.sh
set -euo pipefail

DOCKER_USER="${SUDO_USER:-${USER:-vm}}"

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  exec sudo DOCKER_USER="$DOCKER_USER" "$0" "$@"
fi

export DEBIAN_FRONTEND=noninteractive

echo "==> Fixing interrupted dpkg state (if any)"
dpkg --configure -a

echo "==> Installing Docker"
apt-get update -qq
apt-get install -y docker.io docker-compose-v2

echo "==> Enabling Docker"
systemctl enable --now docker

if id -nG "$DOCKER_USER" | grep -qw docker; then
  echo "User ${DOCKER_USER} is already in group docker"
else
  usermod -aG docker "$DOCKER_USER"
  echo "Added ${DOCKER_USER} to group docker (log out and back in, or run: newgrp docker)"
fi

docker --version
docker compose version
echo "Done. Next (as ${DOCKER_USER}, after re-login or newgrp docker):"
echo "  cd ~/web_services/monitoring && cp .env.example .env && docker compose up -d"
