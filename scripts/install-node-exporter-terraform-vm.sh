#!/usr/bin/env bash
# Install host metrics for Grafana/Prometheus on the Terraform runner (192.168.100.40).
# Run as root on terraform-runner after bootstrap.
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "Run as root on terraform-runner: sudo $0" >&2
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive

echo "==> Install prometheus-node-exporter"
apt-get update -qq
apt-get install -y -qq prometheus-node-exporter

systemctl enable prometheus-node-exporter
systemctl restart prometheus-node-exporter

echo "==> Listening on :9100 (LAN scrape from k8s-worker-monitoring)"
ss -tlnp | grep 9100 || true

echo "OK: node-exporter ready. On k8s-master: kubectl apply -k k8s/monitoring && restart prometheus."
