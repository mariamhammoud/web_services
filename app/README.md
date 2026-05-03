# WordPress Service (Nginx + PHP-FPM)

This folder contains the Dockerfile and configuration files for the WordPress application.

## Contents
- **Dockerfile**: Builds a WordPress 6.9 container based on the official `wordpress:6.9-php8.2-fpm` image, with Nginx and Supervisor added.
- **wp-config.php**: Custom configuration file that uses environment variables for database connection.
- **nginx.conf**: Nginx site configuration for WordPress.
- **supervisord.conf**: Supervisor configuration to run both Nginx and PHP-FPM.
- **README.md**: Documentation for setup and usage.

## Build and Run

From inside the `app/docker/` directory:

```bash
# Build the image
docker build -t my-wordpress-nginx .

# Run the container
docker run -d \
  --name wordpress \
  -e WORDPRESS_DB_HOST=192.168.100.11:3306 \
  -e WORDPRESS_DB_USER=wpuser \
  -e WORDPRESS_DB_PASSWORD=wppass \
  -e WORDPRESS_DB_NAME=wordpress \
  -p 8080:80 \
  my-wordpress-nginx
