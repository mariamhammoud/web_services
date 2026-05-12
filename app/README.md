# WordPress Docker Setup

This project runs WordPress inside a Docker container using **Nginx**, **PHP-FPM**, and **Supervisor**.

The image is based on **`wordpress:php8.2-fpm`**: WordPress core comes from the official image (`/usr/src/wordpress`). A small **entrypoint** copies it into `/var/www/html` when that directory is empty (for example on a fresh volume), then installs your `wp-config.php` and starts nginx + php-fpm via Supervisor. To pick up a newer WordPress after Docker Hub publishes an updated tag, rebuild with **`docker build --pull`**.

The WordPress container runs on a dedicated Proxmox VM and connects to a MariaDB container running on a separate Proxmox VM through the private VLAN.

TLS/HTTPS can be handled outside the container using Kubernetes Ingress, a reverse proxy, or host-level Certbot.

**Optional automated install:** If `WORDPRESS_AUTO_INSTALL` is set to `true`, `1`, or `yes` (for example from the dev ConfigMap), the container waits for MariaDB, then runs `wp core install` once when the database has no WordPress tables. Set `WORDPRESS_ADMIN_PASSWORD` in the Secret (with DB password and salts). Other knobs: `WORDPRESS_INSTALL_TITLE`, `WORDPRESS_ADMIN_USER`, `WORDPRESS_ADMIN_EMAIL`. Set `WORDPRESS_AUTO_INSTALL` to `false` when you do not want this behavior.

----------------------------------------------------------------------------------------

## Requirements

- Docker installed on the WordPress VM
- Public IP: `51.158.200.91`
- Domain pointing to the WordPress server, for example `wp.cloud-ip.cc`
- MariaDB running on the database VM
- Private VLAN connectivity between both VMs

----------------------------------------------------------------------------------------

## Architecture

```text
Public internet
    |
    | 51.158.200.91
    v
WordPress VM / k8s-worker-wordpress
Private IP: 192.168.100.12
    |
    | connects to MariaDB on 192.168.100.11:3306
    v
MariaDB VM
Private IP: 192.168.100.11
