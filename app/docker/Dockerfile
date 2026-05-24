FROM wordpress:php8.2-fpm

RUN set -eux; \
  apt-get update; \
  apt-get install -y --no-install-recommends nginx supervisor default-mysql-client; \
  apt-get upgrade -y --no-install-recommends; \
  rm -rf /var/lib/apt/lists/*

RUN rm -f /etc/nginx/sites-enabled/default \
    && rm -f /etc/nginx/sites-available/default \
    && rm -f /etc/nginx/conf.d/default.conf

RUN mkdir -p /usr/local/share/wordpress

COPY ./wp-config.php /usr/local/share/wordpress/wp-config.php
COPY ./nginx.conf /etc/nginx/conf.d/wordpress.conf
COPY ./supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY ./entrypoint.sh /usr/local/bin/wordpress-nginx-entrypoint.sh
COPY ./wordpress-auto-install.sh /usr/local/bin/wordpress-auto-install.sh
RUN chmod +x /usr/local/bin/wordpress-nginx-entrypoint.sh \
    && chmod +x /usr/local/bin/wordpress-auto-install.sh

RUN set -eux; \
  curl -fsSL -o /usr/local/bin/wp https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar; \
  chmod +x /usr/local/bin/wp; \
  wp --allow-root --version

WORKDIR /var/www/html

EXPOSE 80

ENTRYPOINT ["/usr/local/bin/wordpress-nginx-entrypoint.sh"]
