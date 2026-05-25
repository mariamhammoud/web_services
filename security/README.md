# Security tooling

Security controls for this project are implemented in **CI workflows**, **Dependabot**, and **cluster/network** practices—not in executable scripts under this directory.

| Control | Location | What it does |
|---------|----------|----------------|
| **Trivy IaC** | `.github/workflows/ci-cd.yml`, `ci.yml` | Scans Dockerfiles, Helm, `k8s/` manifests; gates on CRITICAL/HIGH for Dockerfiles |
| **Trivy images** | `.github/workflows/ci-cd.yml` | Scans WordPress and MariaDB images before push; blocks fixable CRITICAL/HIGH |
| **SARIF artifacts** | Same workflows | Uploads IaC scan reports (no Code Security upload on private repos) |
| **Trivy config** | [`trivy.yaml`](../trivy.yaml), [`.trivyignore.yaml`](../.trivyignore.yaml) | Severity and ignore rules |
| **Dependabot** | [`.github/dependabot.yml`](../.github/dependabot.yml) | Weekly updates for GitHub Actions, pip, Docker |
| **Dependency review** | `.github/workflows/dependency-review.yml` | PR dependency policy |
| **Prod deploy gate** | GitHub **production** environment | Required reviewers before `deploy-prod` |
| **Secrets** | GitHub Actions secrets → K8s Secrets | [docs/secrets-management.md](../docs/secrets-management.md) |

## Files in this directory

| File | Status |
|------|--------|
| `README.md` | This guide |
| `dependabot.yml` | **Placeholder** (empty). Live config: `.github/dependabot.yml` |
| `snyk-policy.json` | **Placeholder** (optional Snyk policy; not wired in CI) |
| `trivy-scan.sh` | **Placeholder** (local scans use `trivy` CLI or CI; see below) |

Unit tests allow empty YAML under `security/` and `cicd/github-actions/` ([`tests/_helpers.py`](../tests/_helpers.py) `YAML_ALLOW_EMPTY`).

## Run Trivy locally

```bash
# Dockerfile (app)
trivy config --severity CRITICAL,HIGH app/docker

# Helm chart
trivy config --severity CRITICAL,HIGH helm/wordpress

# Built image
docker build -t wordpress:test -f app/docker/Dockerfile app/docker
trivy image --severity CRITICAL,HIGH wordpress:test
```

Same thresholds as CI where `exit-code: "1"` is set in workflows.

## Platform security (summary)

- TLS: cert-manager + Let's Encrypt; force SSL on Ingress.
- Registry: private GHCR + `ghcr-credentials` pull secrets.
- Monitoring: Prometheus **not** exposed on public DNAT by default ([docs/proxmox-nat.md](../docs/proxmox-nat.md)).
- Backups: off-site rsync to terraform-runner; SSH setup via `scripts/backup-setup-offsite.sh`.

Full checklist in [README.md § Security considerations](../README.md#security-considerations).
