#!/usr/bin/env bash
# Ping each VM IP listed in docs/setup.md (VM Networking Plan).
# Run from a host on the same L2/L3 path as 192.168.100.0/24 (e.g. Proxmox host, bastion, or VPN).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOC="$ROOT/docs/setup.md"

declare -A NAMES=(
  ["192.168.100.10"]="k8s-master"
  ["192.168.100.11"]="k8s-worker1"
  ["192.168.100.20"]="k8s-worker-cicd"
  ["192.168.100.30"]="k8s-worker-monitoring"
  ["192.168.100.40"]="terraform-runner"
)

# Set VERIFY_TERRAFORM_RUNNER=0 to skip optional terraform-runner IP
if [[ "${VERIFY_TERRAFORM_RUNNER:-1}" == "0" ]]; then
  unset 'NAMES[192.168.100.40]'
fi

ok=0
fail=0

echo "Verifying VM IPs from VM Networking Plan ($DOC)"
IPS=(192.168.100.10 192.168.100.11 192.168.100.20 192.168.100.30)
if [[ "${VERIFY_TERRAFORM_RUNNER:-1}" != "0" ]]; then
  IPS+=(192.168.100.40)
fi
for ip in "${IPS[@]}"; do
  name="${NAMES[$ip]}"
  if ping -c 1 -W 2 "$ip" >/dev/null 2>&1; then
    echo "  OK   $ip ($name)"
    ok=$((ok + 1))
  else
    echo "  FAIL $ip ($name) — no ICMP reply (host down, firewall, or wrong network)"
    fail=$((fail + 1))
  fi
done

echo "Summary: $ok ok, $fail failed"
if (( fail > 0 )); then
  exit 1
fi
