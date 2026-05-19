#!/usr/bin/env bash
# Validate KUBE_CONFIG (raw YAML or base64) and set KUBECONFIG for GitHub Actions.
# Usage: KUBE_CONFIG=... scripts/gha-write-kubeconfig.sh [output-path]
set -euo pipefail

if [[ -z "${KUBE_CONFIG:-}" ]]; then
  echo "Missing KUBE_CONFIG" >&2
  exit 1
fi

KCFG="${1:-${RUNNER_TEMP:-/tmp}/kubeconfig}"
TMP="$(mktemp)"

trimmed="${KUBE_CONFIG#"${KUBE_CONFIG%%[![:space:]]*}"}"
trimmed="${trimmed%"${trimmed##*[![:space:]]}"}"

kubectl_valid() {
  kubectl --kubeconfig="$1" config view >/dev/null 2>&1
}

try_base64() {
  local input="$1"
  printf '%s' "$input" | tr -d '\n\r' | base64 -d >"$TMP" 2>/dev/null && kubectl_valid "$TMP"
}

if try_base64 "$trimmed"; then
  mv "$TMP" "$KCFG"
elif printf '%s' "$trimmed" | base64 -d >"$TMP" 2>/dev/null && kubectl_valid "$TMP"; then
  mv "$TMP" "$KCFG"
else
  rm -f "$TMP"
  printf '%s' "$trimmed" >"$KCFG"
  if ! kubectl_valid "$KCFG"; then
    echo "KUBE_CONFIG is not valid kubeconfig YAML or base64 of it (kubectl cannot parse file)." >&2
    echo "Fix: on k8s-master run: base64 -w0 /tmp/kubeconfig-ci.yaml" >&2
    echo "     paste ONE line into GitHub secret KUBE_CONFIG (no quotes)." >&2
    echo "     OR paste raw file: cat /tmp/kubeconfig-ci.yaml (entire YAML, multiline OK)." >&2
    exit 1
  fi
fi

chmod 600 "$KCFG"
if [[ -n "${GITHUB_ENV:-}" ]]; then
  echo "KUBECONFIG=${KCFG}" >>"$GITHUB_ENV"
fi
