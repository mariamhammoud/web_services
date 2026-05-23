#!/usr/bin/env bash
# Apply edge nginx config on the WordPress VM (192.168.100.12) and reload nginx.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${ROOT}/infra/nginx/wordpress-edge.conf"
DST="/etc/nginx/sites-available/wordpress"

if [[ ! -f "${SRC}" ]]; then
  echo "Missing ${SRC}" >&2
  exit 1
fi

echo "==> Installing ${SRC} -> ${DST}"
docker run --rm \
  -v "${ROOT}/infra/nginx:/src:ro" \
  -v /etc/nginx/sites-available:/dst \
  -v /etc/nginx/snippets:/snippets \
  alpine sh -c "cp /src/wordpress-edge.conf /dst/wordpress && cp /src/argocd-edge.inc /snippets/argocd-edge.inc && cp /src/grafana-edge.inc /snippets/grafana-edge.inc"

echo "==> Reloading host nginx"
MASTER_PID="$(pgrep -o -f 'nginx: master process /usr/sbin/nginx -g daemon on' || true)"
if [[ -z "${MASTER_PID}" ]]; then
  echo "Host nginx master not found; try: sudo systemctl reload nginx" >&2
  exit 1
fi
if docker run --rm --privileged --pid host --user 0 alpine kill -HUP "${MASTER_PID}" 2>/dev/null; then
  echo "Reloaded nginx (pid ${MASTER_PID})"
elif systemctl reload nginx 2>/dev/null; then
  echo "Reloaded nginx via systemctl"
else
  echo "Could not reload nginx. Run: sudo systemctl reload nginx" >&2
  exit 1
fi
