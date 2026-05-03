# WordPress 6.9 with Nginx + PHP-FPM
FROM wordpress:6.9-php8.2-fpm

# Environment variables for DB connection
ENV WORDPRESS_DB_HOST=192.168.100.11:3306
ENV WORDPRESS_DB_USER=wpuser
ENV WORDPRESS_DB_PASSWORD=wppass
ENV WORDPRESS_DB_NAME=wordpress

# Install Nginx and Supervisor to run both services
RUN apt-get update && apt-get install -y nginx supervisor && rm -rf /var/lib/apt/lists/*

# Copy custom wp-config.php
COPY wp-config.php /var/www/html/wp-config.php

# Copy Nginx config
COPY nginx.conf /etc/nginx/sites-available/default

# Copy Supervisor config to manage Nginx + PHP-FPM
COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf

# Expose Nginx port
EXPOSE 80

# Start Supervisor (which runs both php-fpm and nginx)
CMD ["/usr/bin/supervisord", "-n"]
