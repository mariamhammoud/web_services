# MariaDB Service

This folder contains the Dockerfile and optional initialization script for the MariaDB database used by the WordPress application.

MariaDB runs in a Docker container on a dedicated Proxmox VM, separate from the WordPress VM. WordPress connects to MariaDB through the private VLAN.

`init.sql` creates the `wordpress` database and `wpuser` account. WordPress **core tables** (posts, options, users, and so on) are created when the app container runs **`wp core install`** (see `WORDPRESS_AUTO_INSTALL` in the WordPress ConfigMap or Helm values), not by adding full SQL dumps to this file.

----------------------------------------------------------------------------------------

## Contents

- `Dockerfile` - Builds a MariaDB image based on the official `mariadb:11.4` image
- `init.sql` - Optional SQL script for additional database initialization
- `README.md` - Documentation for setup and usage

----------------------------------------------------------------------------------------

## Architecture

```text
WordPress VM
Private IP: 192.168.100.12
    |
    | connects to 192.168.100.11:3306
    v
MariaDB VM
Private IP: 192.168.100.11
