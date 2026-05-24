FROM mariadb:11.4

RUN set -eux; \
  apt-get update; \
  apt-get upgrade -y --no-install-recommends; \
  rm -rf /var/lib/apt/lists/*

COPY init.sql /docker-entrypoint-initdb.d/

EXPOSE 3306
