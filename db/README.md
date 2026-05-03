# MariaDB Service

This folder contains the Dockerfile and initialization scripts for the MariaDB database used by the WordPress application.

## Contents
- **Dockerfile**: Builds a MariaDB container based on the official `mariadb:11.4` image.  
- **init.sql**: Optional SQL script to initialize the database (e.g., create the `wordpress` database and user).  
- **README.md**: Documentation for setup and usage.

## Build and Run

From inside the `db/` directory:

```bash
# Build the image
docker build -t my-mariadb .

# Run the container
docker run -d \
  --name mariadb \
  -e MYSQL_ROOT_PASSWORD=rootpass \
  -e MYSQL_DATABASE=wordpress \
  -e MYSQL_USER=wpuser \
  -e MYSQL_PASSWORD=wppass \
  -p 3306:3306 \
  my-mariadb
