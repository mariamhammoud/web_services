#!/usr/bin/env bash
# Copy the edge certbot certificate into the prod ingress TLS secret (fallback if ACME via ingress is blocked).
set -euo pipefail

DOMAIN="${1:-wp.cloud-ip.cc}"
NAMESPACE="${2:-prod}"
SECRET="${3:-prod-wordpress-tls}"
LIVE="/etc/letsencrypt/live/${DOMAIN}"

if [[ ! -f "${LIVE}/fullchain.pem" || ! -f "${LIVE}/privkey.pem" ]]; then
  echo "Missing certs under ${LIVE} (run certbot on this host first)." >&2
  exit 1
fi

echo "==> Updating secret ${SECRET} in namespace ${NAMESPACE} from ${LIVE}"
docker run --rm \
  -v /etc/letsencrypt:/etc/letsencrypt:ro \
  -v "${HOME}/.kube:/root/.kube:ro" \
  bitnami/kubectl:latest \
  create secret tls "${SECRET}" \
    --cert="/etc/letsencrypt/live/${DOMAIN}/fullchain.pem" \
    --key="/etc/letsencrypt/live/${DOMAIN}/privkey.pem" \
    -n "${NAMESPACE}" \
    --dry-run=client -o yaml | \
  docker run --rm -i \
    -v "${HOME}/.kube:/root/.kube:ro" \
    bitnami/kubectl:latest apply -f -

echo "Done. Ingress HTTPS for ${DOMAIN} should use the edge Let's Encrypt cert."
