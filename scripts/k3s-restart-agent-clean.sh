#!/usr/bin/env bash
# Stop k3s-agent and kill leftover k3s/containerd processes, then start the agent.
# Use when k3s-agent is in auto-restart / exit-code 1 after upgrade or reboot.
# Run as root on a worker (not the control-plane server).
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "Run as root: sudo $0" >&2
  exit 1
fi

if systemctl list-unit-files k3s.service 2>/dev/null | grep -q '^k3s\.service'; then
  if [[ -d /var/lib/rancher/k3s/server ]]; then
    echo "This host looks like a k3s server. Use: systemctl restart k3s" >&2
    exit 1
  fi
fi

if ! systemctl list-unit-files k3s-agent.service 2>/dev/null | grep -q '^k3s-agent\.service'; then
  echo "k3s-agent.service not found on this host." >&2
  exit 1
fi

echo "==> Stopping k3s-agent on $(hostname)"
systemctl stop k3s-agent || true

if [[ -x /usr/local/bin/k3s-killall.sh ]]; then
  echo "==> Running k3s-killall.sh"
  /usr/local/bin/k3s-killall.sh || true
else
  echo "WARN: /usr/local/bin/k3s-killall.sh missing; stopping stray processes manually"
  pkill -9 -f '/usr/local/bin/k3s agent' 2>/dev/null || true
fi

sleep 3
if pgrep -af 'k3s (agent|server)|containerd.*k3s' >/dev/null 2>&1; then
  echo "WARN: k3s/containerd processes still running:" >&2
  pgrep -af 'k3s|containerd' || true
fi

echo "==> Starting k3s-agent"
systemctl start k3s-agent
sleep 5
systemctl status k3s-agent --no-pager || true

if systemctl is-active --quiet k3s-agent; then
  echo "OK: k3s-agent is active"
  k3s --version 2>/dev/null || true
else
  echo "k3s-agent failed to stay up. Recent logs:" >&2
  journalctl -u k3s-agent -n 30 --no-pager >&2
  exit 1
fi
