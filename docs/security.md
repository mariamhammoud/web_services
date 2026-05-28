# Security

Overview of how this project reduces risk across CI, secrets, the cluster edge, and operations. For scan tooling and workflow detail, see [security/README.md](../security/README.md).

## Supply chain and CI

| Control | Where |
|---------|--------|
| **Trivy** (Dockerfiles, Helm, `k8s/`, images) | `.github/workflows/ci.yml`, `ci-cd.yml`; config in [`trivy.yaml`](../trivy.yaml), [`.trivyignore.yaml`](../.trivyignore.yaml) |
| **Dependabot** | [`.github/dependabot.yml`](../.github/dependabot.yml) |
| **Dependency review** | `.github/workflows/dependency-review.yml` |
| **Production deploy gate** | GitHub **production** environment (required reviewers before `deploy-prod`) |
| **SARIF artifacts** | CI uploads scan reports; private repos do not use GitHub Code Security upload |

Image builds fail on fixable **CRITICAL/HIGH** findings where workflows set `exit-code: "1"`. Run the same checks locally — commands in [security/README.md](../security/README.md#run-trivy-locally).

Rebuild the WordPress image with `docker build --pull` periodically so the base image picks up upstream fixes ([app/README.md](../app/README.md)).

## Secrets

Passwords, tokens, and kubeconfig live in **GitHub Actions secrets** and are applied to the cluster at deploy time — never committed to Git.

Canonical flow: [secrets-management.md](secrets-management.md).

**Do not commit:** filled `values-*-secrets.yaml`, real `*.secret.yaml`, SMTP or Grafana admin secrets, kubeconfig, or registry credentials with production access.

## Network and edge

| Layer | Practice |
|-------|----------|
| **Public DNAT** | Only **80**, **443**, **8443**, **13000** on the WordPress/monitoring path; **Prometheus is not on the public internet** by default ([proxmox-nat.md](proxmox-nat.md)) |
| **TLS** | cert-manager + Let's Encrypt on Ingress; force SSL in chart values |
| **Proxmox firewall** | Optional Terraform rules in `terraform/security_groups.tf` (`manage_firewall_rules`, off by default on brownfield) — [terraform-rubric-compliance.md](terraform-rubric-compliance.md) |
| **Argo CD UI** | HTTPS on **8443**; CSP note in [argocd-tls.md](argocd-tls.md) |

Alertmanager and Prometheus are **ClusterIP** only; see [alerting.md § Security](alerting.md#security) and [monitoring-integration.md](monitoring-integration.md).

## Cluster runtime

| Topic | Practice |
|-------|----------|
| **Images** | Private **GHCR**; cluster pull secret `ghcr-credentials` |
| **GitOps** | Argo CD syncs Helm from Git; deploy workflows refresh Secrets and sync — passwords stay out of committed Helm values |
| **Monitoring pods** | Non-root `securityContext` on Prometheus, Grafana, Alertmanager, exporters under `k8s/monitoring/` |
| **Grafana** | Admin credentials via Kubernetes Secret before first deploy (`k8s/monitoring/examples/`) |

## Backups

Off-site backup uses **rsync over SSH** to the terraform-runner VM (`scripts/backup-setup-offsite.sh`, `scripts/backup-sync-offsite.sh`). Restrict SSH keys and destination paths to the backup user only.

## Operational checklist

| Item | Action |
|------|--------|
| Rotate compromised credentials | Update GitHub Actions secrets, re-run deploy workflow or `generate-helm-secrets-yaml.py` + `kubectl apply` |
| Review Dependabot / Trivy PRs | Merge or document ignores in `.trivyignore.yaml` with justification |
| Confirm public port map | Match [proxmox-nat.md](proxmox-nat.md); avoid exposing Prometheus without auth |
| Prod changes | Use **production** environment approval; verify Argo sync after Secret updates |
| Local scans before push | `trivy config` / `trivy image` — see [security/README.md](../security/README.md) |

## Related documentation

| Topic | Document |
|-------|----------|
| CI scans and Dependabot | [security/README.md](../security/README.md) |
| Secrets flow | [secrets-management.md](secrets-management.md) |
| CI/CD and environments | [cicd-pipeline.md](cicd-pipeline.md) |
| NAT / public ports | [proxmox-nat.md](proxmox-nat.md) |
| Alerting credentials | [alerting.md](alerting.md) |
| Disaster recovery | [disaster-recovery.md](disaster-recovery.md) |
| Architecture map | [architecture.md](architecture.md) |
