#!/usr/bin/env bash
# Issue Let's Encrypt for argocd.wp.cloud-ip.cc and install argocd-server-tls (no cert-manager webhook).
# Run on the WordPress VM (192.168.100.12) after edge nginx includes argocd HTTP-01 vhost.
#
#   bash scripts/argocd-issue-tls-acme.sh              # issue (if needed) + install secret
#   bash scripts/argocd-issue-tls-acme.sh --reload-only # push existing cert to the cluster (renewal hook)
set -euo pipefail

DOMAIN="${1:-argocd.wp.cloud-ip.cc}"
if [[ "${1:-}" == "--reload-only" ]]; then
  DOMAIN="${2:-argocd.wp.cloud-ip.cc}"
  RELOAD_ONLY=1
else
  RELOAD_ONLY=0
fi

NS="${ARGOCD_NAMESPACE:-argocd}"
WEBROOT="${ACME_WEBROOT:-/tmp/acme-argocd}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl not found" >&2
  exit 1
fi

acme_cert_paths() {
  if [[ -d "${HOME}/.acme.sh/${DOMAIN}" ]]; then
    ACME_DIR="${HOME}/.acme.sh/${DOMAIN}"
  else
    ACME_DIR="${HOME}/.acme.sh/${DOMAIN}_ecc"
  fi
  CERT="${ACME_DIR}/fullchain.cer"
  KEY="${ACME_DIR}/${DOMAIN}.key"
}

# Nginx on the WordPress VM reads these (port 443 vhost in infra/nginx/wordpress-edge.conf).
sync_edge_tls_pem() {
  acme_cert_paths
  local dest="/tmp/argocd-tls"
  mkdir -p "${dest}"
  cp "${CERT}" "${dest}/fullchain.pem"
  cp "${KEY}" "${dest}/privkey.pem"
  # nginx (www-data) must read both files under /tmp/argocd-tls
  chmod 644 "${dest}/fullchain.pem" "${dest}/privkey.pem"
}

install_secret() {
  acme_cert_paths
  test -r "${CERT}" && test -r "${KEY}" || { echo "Missing cert files under ${ACME_DIR}" >&2; exit 1; }
  sync_edge_tls_pem
  kubectl create namespace "${NS}" --dry-run=client -o yaml | kubectl apply -f -
  kubectl create secret tls argocd-server-tls \
    --namespace="${NS}" \
    --cert="${CERT}" \
    --key="${KEY}" \
    --dry-run=client -o yaml | kubectl apply -f -
  if kubectl get deployment argocd-server -n "${NS}" >/dev/null 2>&1; then
    kubectl rollout restart deployment/argocd-server -n "${NS}"
    kubectl rollout status deployment/argocd-server -n "${NS}" --timeout=300s
  fi
  if kubectl get deployment argocd-edge-8443 -n "${NS}" >/dev/null 2>&1; then
    kubectl rollout restart deployment/argocd-edge-8443 -n "${NS}"
    kubectl rollout status deployment/argocd-edge-8443 -n "${NS}" --timeout=120s
  fi
}

if [[ "${RELOAD_ONLY}" -eq 1 ]]; then
  install_secret
  echo "Reloaded argocd-server-tls from ${ACME_DIR}"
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
# RSA / R13 chain — better client support than ECDSA-only E8 on some browsers.
"${HOME}/.acme.sh/acme.sh" --issue -d "${DOMAIN}" -w "${WEBROOT}" --keylength 2048 --force

install_secret

"${HOME}/.acme.sh/acme.sh" --install-cert -d "${DOMAIN}" \
  --reloadcmd "bash ${ROOT}/scripts/argocd-issue-tls-acme.sh --reload-only ${DOMAIN}" \
  >/dev/null 2>&1 || true

echo "Done. Verify: curl -vk --resolve ${DOMAIN}:30443:192.168.100.20 https://${DOMAIN}:30443/ 2>&1 | grep issuer:"
