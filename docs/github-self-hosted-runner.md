# GitHub Actions self-hosted runner (k8s-worker-cicd)

Deploy jobs in CI need `kubectl` and `argocd` against the private LAN (`192.168.100.x`). GitHub-hosted runners cannot reach those IPs. The runner on **k8s-worker-cicd** runs only **deploy** workflows; test/build stay on `ubuntu-latest`.

Full pipeline overview (diagrams): [cicd-pipeline.md](cicd-pipeline.md).

## Install location

```text
~/actions-runner/    # not inside ~/web_services
```

## Service

```bash
cd ~/actions-runner
sudo ./svc.sh status    # should be active
```

GitHub: **Settings → Actions → Runners** — runner **Idle**.

## Workflows using this runner

- `ci-cd.yml`: jobs `deploy-dev`, `deploy-prod` → `runs-on: self-hosted`
- `deploy-dev.yml`, `deploy-prod.yml` (manual) → `runs-on: self-hosted`

## Required repository secrets

| Secret | Example |
|--------|---------|
| `KUBE_CONFIG` | kubeconfig with `server: https://192.168.100.10:6443` |
| `ARGOCD_SERVER` | Any host:port (e.g. `192.168.100.20:30443`). CI rewrites to **`127.0.0.1:30080`** with `--grpc-web --plaintext` because the chart sets `server.insecure: true` (HTTP NodePort, not HTTPS 30443). |
| `ARGOCD_PASSWORD` or `ARGOCD_AUTH_TOKEN` | Argo admin login |
| `REGISTRY_USERNAME` / `REGISTRY_TOKEN` | GHCR pull for `ghcr-credentials` |
| `WORDPRESS_DB_PASSWORD` | WordPress + MariaDB user |
| `MYSQL_ROOT_PASSWORD` | Dev MariaDB root (deploy-dev / ci-cd deploy-dev only) |

## Self-hosted notes

- Deploy workflows use Node.js 24–based actions (e.g. `actions/checkout@v6`). Keep the runner at **v2.327.1** or newer (`cd ~/actions-runner && ./run.sh` or reinstall from GitHub **Settings → Actions → Runners**).
- Deploy jobs install `argocd` to `~/.local/bin` (no `sudo`; the runner service runs as `vm`).
- Ensure `python3` is installed: `sudo apt install -y python3` (one-time on the VM).

## Verify after push

1. Push to `dev` → **Actions** → **CI/CD** → all jobs green, especially **Deploy to dev**.
2. On cicd VM: `journalctl -u actions.runner.* -f` if a job fails.
3. Cluster: `kubectl get applications -n argocd` → **Synced** / **Healthy**.

## Registration tokens

Use each GitHub token only once in `./config.sh`. Do not commit tokens. Regenerate in GitHub if leaked.
