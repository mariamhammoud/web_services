# MariaDB Dockerfile
FROM mariadb:11.4

# Environment variables for initial setup
ENV MYSQL_ROOT_PASSWORD=rootpass
ENV MYSQL_DATABASE=wordpress
ENV MYSQL_USER=wpuser
ENV MYSQL_PASSWORD=wppass

# Copy optional initialization SQL script
COPY init.sql /docker-entrypoint-initdb.d/

# Expose MariaDB default port
EXPOSE 3306
