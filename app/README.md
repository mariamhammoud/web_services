# WordPress application image

Custom **WordPress + nginx + PHP-FPM** container built from `app/docker/`. This is the runtime image deployed to Kubernetes via **GHCR**, **Helm**, and **Argo CD** (not a standalone Docker Compose stack on a VM).

| Topic | Document |
|-------|----------|
| Full platform overview | [README.md](../README.md) |
| Architecture | [docs/architecture.md](../docs/architecture.md) |
| Helm chart | [helm/wordpress/README.md](../helm/wordpress/README.md) |
| CI/CD (build context `app/docker`) | [docs/cicd-pipeline.md](../docs/cicd-pipeline.md) |

## Image layout

| Path | Purpose |
|------|---------|
| `docker/Dockerfile` | Based on `wordpress:php8.2-fpm`; adds nginx, Supervisor, WP-CLI |
| `docker/entrypoint.sh` | Seeds `/var/www/html` from official image when PVC is empty |
| `docker/wp-config.php` | Installed into the container; DB host/credentials from env/Secrets |
| `docker/nginx.conf` | nginx vhost for PHP-FPM |
| `docker/supervisord.conf` | Runs nginx + php-fpm |
| `docker/wordpress-auto-install.sh` | Optional `wp core install` when DB is empty |

Build context for CI and local builds: **`app/docker`** (see `.github/workflows/ci-cd.yml` env `WORDPRESS_BUILD_CONTEXT`).

## How it runs in production

```text
Git push (dev / main)
    → GitHub Actions builds & pushes ghcr.io/<owner>/wordpress-nginx:<tag>
    → Argo CD syncs helm/wordpress
    → Deployment in namespace dev or prod (node role=wordpress)
    → Ingress TLS (cert-manager) → https://dev.wp.cloud-ip.cc / https://wp.cloud-ip.cc
    → MariaDB StatefulSet in dev (role=mariadb) or shared DB for prod schema
```

**Edge nginx** on `k8s-worker-wordpress` (`192.168.100.12`) terminates public HTTPS and proxies to cluster Ingress; configs live in [`infra/nginx/`](../infra/nginx/). Apply with `bash scripts/wordpress-apply-edge-nginx.sh`.

## Optional auto-install

When `WORDPRESS_AUTO_INSTALL` is `true`, `1`, or `yes` (Helm `wordpress.autoInstall` / dev ConfigMap), the entrypoint waits for MariaDB and runs `wp core install` once if no WordPress tables exist.

| Variable | Role |
|----------|------|
| `WORDPRESS_DB_*` | From Kubernetes Secret `wordpress-helm-credentials` |
| `WORDPRESS_ADMIN_PASSWORD` | Admin password for install/E2E |
| `WORDPRESS_INSTALL_TITLE`, `WORDPRESS_ADMIN_USER`, `WORDPRESS_ADMIN_EMAIL` | Install metadata |

Set `WORDPRESS_AUTO_INSTALL` to `false` when you manage install manually.

## Local build (development)

```bash
docker build -t wordpress-nginx:local -f app/docker/Dockerfile app/docker
```

For a full local stack, use Helm against a cluster or follow [helm/wordpress/README.md](../helm/wordpress/README.md). Pushing to GHCR:

```bash
docker login ghcr.io -u GITHUB_USERNAME -p YOUR_GITHUB_PAT
docker tag wordpress-nginx:local ghcr.io/<owner>/wordpress-nginx:dev
docker push ghcr.io/<owner>/wordpress-nginx:dev
```

## Rebuild after upstream WordPress updates

The base image ships WordPress under `/usr/src/wordpress`. Rebuild with **`docker build --pull`** so the base tag picks up security fixes from Docker Hub.
