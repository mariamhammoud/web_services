# MariaDB Service

This folder contains the Dockerfile and optional initialization script for the MariaDB database used by the WordPress application.

MariaDB runs in a Docker container on a dedicated Proxmox VM, separate from the WordPress VM. WordPress connects to MariaDB through the private VLAN.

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
