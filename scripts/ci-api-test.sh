#!/usr/bin/env bash
# Post-deploy WordPress REST API checks (self-hosted runner → dev site).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Defaults match helm/wordpress/values-dev.yaml; override in CI via env or GitHub vars.
export WORDPRESS_SITEURL="${WORDPRESS_SITEURL:-https://dev.wp.cloud-ip.cc}"
export WORDPRESS_HOME="${WORDPRESS_HOME:-${WORDPRESS_SITEURL}}"
export WORDPRESS_HTTPS_URL="${WORDPRESS_HTTPS_URL:-${WORDPRESS_SITEURL}/}"
export WORDPRESS_HTTP_URL="${WORDPRESS_HTTP_URL:-http://dev.wp.cloud-ip.cc/}"

info() {
  echo "[CI API TEST] $*"
}

wait_for_rest_api() {
  local url="${WORDPRESS_SITEURL%/}/index.php?rest_route=/"
  info "Waiting for REST API at ${url}"
  for attempt in $(seq 1 30); do
    if curl -sfk --max-time 15 -H "Accept: application/json" "${url}" | grep -q '"namespaces"'; then
      info "REST API ready (attempt ${attempt})"
      return 0
    fi
    sleep 10
  done
  echo "REST API did not become ready within 5 minutes: ${url}" >&2
  return 1
}

info "Installing test dependencies"
python3 -m pip install -q -r "${ROOT}/requirements-dev.txt"

wait_for_rest_api

info "Running WordPress REST API tests"
cd "${ROOT}"
python3 -m pytest -m api -v

info "API tests passed"
