#!/usr/bin/env bash
# Install or refresh argocd-server-tls from certbot (or custom) PEM files for Option B TLS.
# Usage: bash scripts/argocd-install-server-tls-secret.sh [FQDN]
#   FQDN defaults to argocd.wp.cloud-ip.cc
#   CERT_DIR overrides cert path (default /etc/letsencrypt/live/<FQDN>)
set -euo pipefail

DOMAIN="${1:-argocd.wp.cloud-ip.cc}"
CERT_DIR="${CERT_DIR:-/etc/letsencrypt/live/${DOMAIN}}"
NS="${ARGOCD_NAMESPACE:-argocd}"

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl not found" >&2
  exit 1
fi

for f in "${CERT_DIR}/fullchain.pem" "${CERT_DIR}/privkey.pem"; do
  if [[ ! -r "$f" ]]; then
    echo "Missing or unreadable: $f" >&2
    echo "Obtain a cert first, e.g.: sudo certbot certonly --manual --preferred-challenges dns -d ${DOMAIN}" >&2
    exit 1
  fi
done

kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f -

kubectl create secret tls argocd-server-tls \
  --namespace="$NS" \
  --cert="${CERT_DIR}/fullchain.pem" \
  --key="${CERT_DIR}/privkey.pem" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "Applied secret argocd-server-tls in namespace ${NS}"

if kubectl get deployment argocd-server -n "$NS" >/dev/null 2>&1; then
  kubectl rollout restart deployment/argocd-server -n "$NS"
  kubectl rollout status deployment/argocd-server -n "$NS" --timeout=300s
fi

echo "Done. Test: curl -vk https://${DOMAIN}:8443/"
