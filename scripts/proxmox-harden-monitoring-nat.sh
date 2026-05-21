#!/usr/bin/env bash
# Run on the Proxmox host as root.
# - Removes duplicate LAN MASQUERADE in POSTROUTING (keep one)
# - Removes public Prometheus DNAT (19090) unless ALLOW_PUBLIC_PROMETHEUS=1
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  exec sudo "$0" "$@"
fi

echo "==> POSTROUTING: dedupe LAN MASQUERADE (192.168.100.0/24 -> vmbr0)"
while iptables -t nat -C POSTROUTING -s 192.168.100.0/24 -o vmbr0 -j MASQUERADE 2>/dev/null; do
  count=$(iptables -t nat -L POSTROUTING -n | grep -c 'MASQUERADE.*192.168.100.0/24' || true)
  if [[ "${count:-0}" -le 1 ]]; then
    break
  fi
  iptables -t nat -D POSTROUTING -s 192.168.100.0/24 -o vmbr0 -j MASQUERADE
  echo "    removed duplicate (${count} -> $((count - 1)))"
done

# Some hosts omit -o vmbr0 in the rule; clean those duplicates too
while true; do
  count=$(iptables -t nat -L POSTROUTING -n | grep -c 'MASQUERADE.*192.168.100.0/24' || true)
  [[ "${count:-0}" -le 1 ]] && break
  iptables -t nat -D POSTROUTING -s 192.168.100.0/24 -j MASQUERADE 2>/dev/null || break
  echo "    removed duplicate (no -o vmbr0)"
done

if [[ "${ALLOW_PUBLIC_PROMETHEUS:-0}" == "1" ]]; then
  echo "==> ALLOW_PUBLIC_PROMETHEUS=1: keeping 19090 DNAT"
else
  echo "==> Removing public Prometheus (19090 -> 192.168.100.30:9090)"
  iptables -t nat -D PREROUTING -i vmbr0 -p tcp --dport 19090 \
    -j DNAT --to-destination 192.168.100.30:9090 2>/dev/null || true
  iptables -t nat -D POSTROUTING -o vmbr1 -p tcp -d 192.168.100.30 --dport 9090 \
    -j MASQUERADE 2>/dev/null || true
  iptables -D FORWARD -p tcp -d 192.168.100.30 --dport 9090 -j ACCEPT 2>/dev/null || true
  # multiport rule may include 9090 — replace with Grafana-only if present
  if iptables -C FORWARD -p tcp -d 192.168.100.30 -m multiport --dports 3000,9090 -j ACCEPT 2>/dev/null; then
    iptables -D FORWARD -p tcp -d 192.168.100.30 -m multiport --dports 3000,9090 -j ACCEPT
    iptables -A FORWARD -p tcp -d 192.168.100.30 --dport 3000 -j ACCEPT
    echo "    FORWARD: multiport -> dport 3000 only"
  fi
fi

echo "==> Current NAT/FORWARD (monitoring-related)"
iptables -t nat -L PREROUTING -n --line-numbers | grep -E '13000|19090|8443' || true
iptables -t nat -L POSTROUTING -n --line-numbers
iptables -L FORWARD -n --line-numbers | grep 192.168.100.30 || true
echo "Done. Prometheus LAN: http://192.168.100.30:9090 (not public unless ALLOW_PUBLIC_PROMETHEUS=1)"
