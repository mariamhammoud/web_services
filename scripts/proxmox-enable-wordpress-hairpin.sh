#!/usr/bin/env bash
# Enable NAT hairpin on the Proxmox host so LAN clients can use https://wp.cloud-ip.cc
# (DNS -> public IP) and reach 192.168.100.12:80/443.
# Run on the Proxmox host as root: sudo bash scripts/proxmox-enable-wordpress-hairpin.sh
set -euo pipefail

PUBLIC_IP="${PUBLIC_IP:-51.158.200.91}"
WP_HOST="${WP_HOST:-192.168.100.12}"
LAN_IF="${LAN_IF:-vmbr1}"

add_rule() {
  local table=$1 chain=$2; shift 2
  if ! iptables -t "$table" -C "$chain" "$@" 2>/dev/null; then
    iptables -t "$table" -A "$chain" "$@"
    echo "ADD: -t $table $chain $*"
  else
    echo "OK:  -t $table $chain $*"
  fi
}

echo "==> Hairpin DNAT (LAN -> public IP -> WordPress VM)"
add_rule nat PREROUTING -i "$LAN_IF" -d "$PUBLIC_IP" -p tcp --dport 80 -j DNAT --to-destination "${WP_HOST}:80"
add_rule nat PREROUTING -i "$LAN_IF" -d "$PUBLIC_IP" -p tcp --dport 443 -j DNAT --to-destination "${WP_HOST}:443"

echo "==> MASQUERADE return traffic for hairpin"
add_rule nat POSTROUTING -o "$LAN_IF" -p tcp -d "$WP_HOST" --dport 80 -j MASQUERADE
add_rule nat POSTROUTING -o "$LAN_IF" -p tcp -d "$WP_HOST" --dport 443 -j MASQUERADE

echo "==> Done. From a LAN machine test:"
echo "    curl -sI https://wp.cloud-ip.cc/ | head -3"
echo "Persist rules in /etc/network/interfaces (vmbr1 post-up) — see docs/proxmox-nat.md"
