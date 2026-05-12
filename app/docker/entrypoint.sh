#!/usr/bin/env bash
set -euo pipefail

cd /var/www/html

# Same idea as docker-library/wordpress docker-entrypoint.sh: populate webroot from
# the image's /usr/src/wordpress when empty (needed because CMD is not php-fpm).
if [ ! -e index.php ] && [ ! -e wp-includes/version.php ]; then
  echo >&2 "WordPress not found in $(pwd) - copying from /usr/src/wordpress..."
  tar --create --file - --directory /usr/src/wordpress --owner www-data --group www-data . \
    | tar --extract --file -
  echo >&2 "Complete."
fi

if [ -f /usr/local/share/wordpress/wp-config.php ]; then
  cp -f /usr/local/share/wordpress/wp-config.php /var/www/html/wp-config.php
  chown www-data:www-data /var/www/html/wp-config.php || true
fi

/usr/local/bin/wordpress-auto-install.sh

exec /usr/bin/supervisord -c /etc/supervisor/conf.d/supervisord.conf
