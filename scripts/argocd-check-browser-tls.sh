#!/usr/bin/env bash
# Run on your PC (not the server) to see why the browser may show "Not secure".
set -euo pipefail

HOST="${1:-argocd.wp.cloud-ip.cc}"
URL="https://${HOST}/"

echo "==> DNS: ${HOST}"
dig +short "${HOST}" || true

echo "==> HTTPS (must show subject=${HOST}, issuer=Let's Encrypt)"
if command -v openssl >/dev/null 2>&1; then
  echo | openssl s_client -connect "${HOST}:443" -servername "${HOST}" 2>/dev/null \
    | openssl x509 -noout -subject -issuer 2>/dev/null || echo "openssl connect failed"
fi

echo "==> curl (expect HTTP/2 200, verify ok)"
curl -sSI "${URL}" 2>&1 | head -8 || echo "curl failed — try hosts: 192.168.100.12 ${HOST}"

echo ""
echo "Use exactly: ${URL}"
echo "Do not use: http://, raw IP, or :30443/:8443 unless you know DNAT is set."
