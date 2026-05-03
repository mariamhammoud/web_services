# WordPress 6.9 Dockerfile
FROM wordpress:6.9-php8.2-apache

# Environment variables for DB connection
ENV WORDPRESS_DB_HOST=192.168.100.11:3306
ENV WORDPRESS_DB_USER=wpuser
ENV WORDPRESS_DB_PASSWORD=wppass
ENV WORDPRESS_DB_NAME=wordpress

# Copy custom wp-config.php if you want to override defaults
COPY wp-config.php /var/www/html/wp-config.php

# Expose Apache port
EXPOSE 80

