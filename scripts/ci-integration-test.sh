#!/usr/bin/env bash
# Post-deploy integration checks (self-hosted runner → dev site + cluster).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Defaults match helm/wordpress/values-dev.yaml; override in CI via env or GitHub vars.
export WORDPRESS_SITEURL="${WORDPRESS_SITEURL:-https://dev.wp.cloud-ip.cc}"
export WORDPRESS_HOME="${WORDPRESS_HOME:-${WORDPRESS_SITEURL}}"
export WORDPRESS_HTTPS_URL="${WORDPRESS_HTTPS_URL:-${WORDPRESS_SITEURL}/}"
export WORDPRESS_HTTP_URL="${WORDPRESS_HTTP_URL:-http://dev.wp.cloud-ip.cc/}"
export WORDPRESS_SITE_TITLE="${WORDPRESS_SITE_TITLE:-Dev WordPress}"
export WORDPRESS_DB_NAME="${WORDPRESS_DB_NAME:-wordpress}"
export WORDPRESS_DB_USER="${WORDPRESS_DB_USER:-wpuser}"
export WORDPRESS_DB_PASSWORD="${WORDPRESS_DB_PASSWORD:-placeholder}"
export WORDPRESS_DB_HOST="${WORDPRESS_DB_HOST:-wordpress-mariadb.dev.svc.cluster.local:3306}"
export INTEGRATION_K8S_NAMESPACE="${INTEGRATION_K8S_NAMESPACE:-dev}"
export INTEGRATION_HELM_RELEASE="${INTEGRATION_HELM_RELEASE:-wordpress}"
export INTEGRATION_TESTS_STRICT="${INTEGRATION_TESTS_STRICT:-1}"

info() {
  echo "[CI INTEGRATION TEST] $*"
}

wait_for_site() {
  local rest_url="${WORDPRESS_SITEURL%/}/index.php?rest_route=/"
  local home_url="${WORDPRESS_HTTPS_URL}"
  info "Waiting for WordPress at ${home_url}"
  for attempt in $(seq 1 30); do
    if curl -sk --max-time 15 -H "Accept: application/json" "${rest_url}" | grep -q '"namespaces"'; then
      info "WordPress site ready (attempt ${attempt})"
      return 0
    fi
    sleep 10
  done
  echo "WordPress site did not become ready within 5 minutes: ${home_url}" >&2
  return 1
}

info "Installing test dependencies"
python3 -m pip install -q -r "${ROOT}/requirements-dev.txt"

wait_for_site

info "Running integration tests"
cd "${ROOT}"
python3 -m pytest -m integration -v

info "Integration tests passed"
