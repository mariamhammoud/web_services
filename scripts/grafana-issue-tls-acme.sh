#!/usr/bin/env bash
# Issue Let's Encrypt for grafana.wp.cloud-ip.cc and install PEMs for edge nginx.
# Run on the WordPress VM (192.168.100.12) after edge nginx includes grafana HTTP-01 vhost.
#
#   bash scripts/grafana-issue-tls-acme.sh
#   bash scripts/grafana-issue-tls-acme.sh --reload-only
set -euo pipefail

DOMAIN="${1:-grafana.wp.cloud-ip.cc}"
if [[ "${1:-}" == "--reload-only" ]]; then
  DOMAIN="${2:-grafana.wp.cloud-ip.cc}"
  RELOAD_ONLY=1
else
  RELOAD_ONLY=0
fi

WEBROOT="${ACME_WEBROOT:-/tmp/acme-grafana}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

acme_cert_paths() {
  if [[ -d "${HOME}/.acme.sh/${DOMAIN}" ]]; then
    ACME_DIR="${HOME}/.acme.sh/${DOMAIN}"
  else
    ACME_DIR="${HOME}/.acme.sh/${DOMAIN}_ecc"
  fi
  CERT="${ACME_DIR}/fullchain.cer"
  KEY="${ACME_DIR}/${DOMAIN}.key"
}

sync_edge_tls_pem() {
  acme_cert_paths
  local dest="/tmp/grafana-tls"
  mkdir -p "${dest}"
  cp "${CERT}" "${dest}/fullchain.pem"
  cp "${KEY}" "${dest}/privkey.pem"
  chmod 644 "${dest}/fullchain.pem" "${dest}/privkey.pem"
}

reload_nginx() {
  bash "${ROOT}/scripts/wordpress-apply-edge-nginx.sh"
}

if [[ "${RELOAD_ONLY}" -eq 1 ]]; then
  acme_cert_paths
  test -r "${CERT}" && test -r "${KEY}" || { echo "Missing cert under ${ACME_DIR}" >&2; exit 1; }
  sync_edge_tls_pem
  reload_nginx
  echo "Reloaded edge TLS for ${DOMAIN}"
  exit 0
fi

mkdir -p "${WEBROOT}/.well-known/acme-challenge"
chmod -R a+rX "${WEBROOT}" 2>/dev/null || true

if [[ ! -x "${HOME}/.acme.sh/acme.sh" ]]; then
  echo "Installing acme.sh..."
  curl -fsSL https://get.acme.sh | sh
  "${HOME}/.acme.sh/acme.sh" --register-account --server letsencrypt 2>/dev/null || true
fi

export LE_WORKING_DIR="${HOME}/.acme.sh"
"${HOME}/.acme.sh/acme.sh" --set-default-ca --server letsencrypt
"${HOME}/.acme.sh/acme.sh" --issue -d "${DOMAIN}" -w "${WEBROOT}" --keylength 2048 --force

sync_edge_tls_pem
reload_nginx

"${HOME}/.acme.sh/acme.sh" --install-cert -d "${DOMAIN}" \
  --reloadcmd "bash ${ROOT}/scripts/grafana-issue-tls-acme.sh --reload-only ${DOMAIN}" \
  >/dev/null 2>&1 || true

echo "Done. Open: https://${DOMAIN}/"
