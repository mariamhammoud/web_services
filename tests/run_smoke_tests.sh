#!/usr/bin/env bash
set -euo pipefail

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

info() {
  echo "[TEST] $*"
}

info "Checking that Dockerfile exists"
if [[ ! -f "$BASE_DIR/app/docker/Dockerfile" ]]; then
  fail "Missing Dockerfile: $BASE_DIR/app/docker/Dockerfile"
fi

info "Validating Helm chart"
if command -v helm >/dev/null 2>&1; then
  helm lint "$BASE_DIR/helm/wordpress" \
    -f "$BASE_DIR/helm/wordpress/values-dev.yaml" \
    -f "$BASE_DIR/helm/wordpress/values-dev.secrets.example.yaml" >/dev/null || fail "Helm lint failed for dev values"
  helm lint "$BASE_DIR/helm/wordpress" \
    -f "$BASE_DIR/helm/wordpress/values-prod.yaml" \
    -f "$BASE_DIR/helm/wordpress/values-prod.secrets.example.yaml" >/dev/null || fail "Helm lint failed for prod values"
else
  fail "helm is required for chart validation but was not found in PATH"
fi

info "Checking required environment variables"
required_env=(
  WORDPRESS_DB_NAME
  WORDPRESS_DB_USER
  WORDPRESS_DB_PASSWORD
  WORDPRESS_DB_HOST
  WORDPRESS_HOME
  WORDPRESS_SITEURL
)
missing_env=()
for env_var in "${required_env[@]}"; do
  if [[ -z "${!env_var:-}" ]]; then
    missing_env+=("$env_var")
  fi
done
if [[ ${#missing_env[@]} -gt 0 ]]; then
  fail "Missing required environment variables: ${missing_env[*]}"
fi

curl_check() {
  local url="$1"
  local label="$2"
  info "Checking $label: $url"
  if ! command -v curl >/dev/null 2>&1; then
    fail "curl is required for endpoint checks but was not found in PATH"
  fi
  local status
  status=$(curl --silent --show-error --insecure --max-time 15 --output /dev/null --write-out '%{http_code}' "$url" || true)
  if [[ "$status" != "200" ]]; then
    fail "$label returned HTTP status $status (expected 200): $url"
  fi
}

WORDPRESS_HTTP_URL="${WORDPRESS_HTTP_URL:-http://localhost/}"
WORDPRESS_HTTPS_URL="${WORDPRESS_HTTPS_URL:-https://localhost/}"

curl_check "$WORDPRESS_HTTP_URL" "WordPress HTTP endpoint"
curl_check "$WORDPRESS_HTTPS_URL" "WordPress SSL endpoint"

json_check() {
  local url="$1"
  local label="$2"
  info "Checking $label: $url"
  if ! command -v curl >/dev/null 2>&1; then
    fail "curl is required for API checks but was not found in PATH"
  fi
  local body
  body=$(curl --silent --show-error --insecure --max-time 15 \
    -H "Accept: application/json" "$url" || true)
  if [[ -z "$body" ]]; then
    fail "$label returned an empty response: $url"
  fi
  if [[ "$body" != \{* && "$body" != \[* ]]; then
    fail "$label did not return JSON (first bytes: ${body:0:80}): $url"
  fi
}

WORDPRESS_SITEURL="${WORDPRESS_SITEURL:-${WORDPRESS_HTTPS_URL%/}/}"
WORDPRESS_SITEURL="${WORDPRESS_SITEURL%/}"
REST_ROOT_URL="${WORDPRESS_SITEURL}/index.php?rest_route=/"
REST_POSTS_URL="${WORDPRESS_SITEURL}/index.php?rest_route=/wp/v2/posts"

json_check "$REST_ROOT_URL" "WordPress REST API root"
json_check "$REST_POSTS_URL" "WordPress REST API posts"

info "All minimum useful tests passed"
