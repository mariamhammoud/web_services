#!/usr/bin/env bash
# Idempotent: runs wp core install when WORDPRESS_AUTO_INSTALL is truthy and DB is empty.
# Requires wp-config.php, DB env vars, and WORDPRESS_ADMIN_PASSWORD when auto-install is on.
set -euo pipefail

cd /var/www/html

auto="${WORDPRESS_AUTO_INSTALL:-}"
if ! printf '%s' "$auto" | grep -qiE '^(1|true|yes)$'; then
  exit 0
fi

if ! command -v wp >/dev/null 2>&1; then
  echo "wp-cli not found; skipping auto-install." >&2
  exit 0
fi

wp_as_www() {
  su -m www-data -s /bin/sh -c "cd /var/www/html && $*"
}

db_reachable() {
  php -r '
$host = getenv("WORDPRESS_DB_HOST") ?: "localhost";
$port = 3306;
if (str_contains($host, ":")) {
    [$host, $port] = explode(":", $host, 2);
}
$user = getenv("WORDPRESS_DB_USER") ?: "wpuser";
$pass = getenv("WORDPRESS_DB_PASSWORD") ?: "";
$name = getenv("WORDPRESS_DB_NAME") ?: "wordpress";
$mysqli = @new mysqli($host, $user, $pass, $name, (int) $port);
exit($mysqli->connect_error ? 1 : 0);
'
}

echo "WORDPRESS_AUTO_INSTALL is enabled; waiting for database..."
for attempt in $(seq 1 90); do
  if db_reachable; then
    echo "Database is reachable (attempt ${attempt})."
    break
  fi
  if [ "$attempt" -eq 90 ]; then
    echo "Database not reachable after 90 attempts; giving up." >&2
    exit 1
  fi
  sleep 2
done

if wp_as_www "wp core is-installed" >/dev/null 2>&1; then
  echo "WordPress is already installed; skipping wp core install."
  exit 0
fi

url="${WORDPRESS_HOME:-${WORDPRESS_SITEURL:-}}"
title="${WORDPRESS_INSTALL_TITLE:-WordPress}"
admin_user="${WORDPRESS_ADMIN_USER:-admin}"
admin_email="${WORDPRESS_ADMIN_EMAIL:-admin@example.invalid}"
admin_pass="${WORDPRESS_ADMIN_PASSWORD:-}"

if [ -z "$url" ]; then
  echo "WORDPRESS_AUTO_INSTALL is set but WORDPRESS_HOME and WORDPRESS_SITEURL are empty." >&2
  exit 1
fi
if [ -z "$admin_pass" ]; then
  echo "WORDPRESS_AUTO_INSTALL is set but WORDPRESS_ADMIN_PASSWORD is empty." >&2
  exit 1
fi

export WP_CORE_INSTALL_URL="$url"
export WP_CORE_INSTALL_TITLE="$title"
export WP_CORE_INSTALL_ADMIN_USER="$admin_user"
export WP_CORE_INSTALL_ADMIN_EMAIL="$admin_email"

echo "Running wp core install..."
su -m www-data -s /bin/sh -c 'cd /var/www/html && wp core install \
  --url="$WP_CORE_INSTALL_URL" \
  --title="$WP_CORE_INSTALL_TITLE" \
  --admin_user="$WP_CORE_INSTALL_ADMIN_USER" \
  --admin_password="$WORDPRESS_ADMIN_PASSWORD" \
  --admin_email="$WP_CORE_INSTALL_ADMIN_EMAIL" \
  --skip-email'

echo "WordPress core install finished."
