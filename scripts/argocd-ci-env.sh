#!/usr/bin/env bash
# Normalize Argo CD connection settings for GitHub Actions on k8s-worker-cicd.
# Chart uses server.insecure=true -> API on NodePort 30080 (HTTP), not 30443 (HTTPS).
set -euo pipefail

if [[ -z "${ARGOCD_SERVER:-}" ]]; then
  echo "Missing ARGOCD_SERVER" >&2
  exit 1
fi

ARGOCD_SERVER="${ARGOCD_SERVER#https://}"
ARGOCD_SERVER="${ARGOCD_SERVER#http://}"
ARGOCD_SERVER="${ARGOCD_SERVER%/}"

# Self-hosted runner is on cicd; localhost reaches the NodePort without hairpin NAT.
if [[ "${ARGOCD_SERVER}" == 192.168.100.20:* ]] || [[ "${ARGOCD_SERVER}" == *:30443 ]]; then
  ARGOCD_SERVER="127.0.0.1:30080"
  echo "[argocd-ci] Using plaintext API at ${ARGOCD_SERVER} (server.insecure, NodePort 30080)"
fi

export ARGOCD_SERVER
export ARGOCD_CLI_FLAGS=(--grpc-web --plaintext)
