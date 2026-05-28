# Web Services

This repository deploys WordPress with Helm. The `k8s/` directory only contains optional cluster support resources such as namespaces and cert-manager configuration.

## Documentation

| Topic | Document |
|-------|----------|
| Cluster networking (VM IPs, netplan) | [docs/setup.md](docs/setup.md) |
| **Terraform** (Proxmox VMs / optional LXC) | [docs/terraform.md](docs/terraform.md) |
| **Terraform runner VM** (create first on Proxmox) | [docs/terraform-runner-vm.md](docs/terraform-runner-vm.md) |
| Proxmox API token for Terraform | [docs/proxmox-api-token.md](docs/proxmox-api-token.md) |
| Terraform backup / import / daily plan | [docs/terraform-operations.md](docs/terraform-operations.md) |
| Cluster health (k3s versions, TLS, apps) | [docs/cluster-health.md](docs/cluster-health.md) |
| **CI/CD pipeline** (GitHub Actions → Argo CD → K8s) | [docs/cicd-pipeline.md](docs/cicd-pipeline.md) |
| **Disaster recovery** (backups, rollback, IaC rebuild) | [docs/disaster-recovery.md](docs/disaster-recovery.md) |
| **Secrets management** (GitHub → CI → K8s → pods) | [docs/secrets-management.md](docs/secrets-management.md) |
| **Security** (CI scans, network edge, operations) | [docs/security.md](docs/security.md) |
| Self-hosted GitHub Actions runner | [docs/github-self-hosted-runner.md](docs/github-self-hosted-runner.md) |
| Monitoring (Prometheus + Grafana) | [docs/monitoring-integration.md](docs/monitoring-integration.md), [k8s/monitoring/README.md](k8s/monitoring/README.md) |
| **Email alerting** (Prometheus + Alertmanager) | [docs/alerting.md](docs/alerting.md) |
| k3s cluster and Argo CD | [k8s/README.md](k8s/README.md), [k8s/argocd/README.md](k8s/argocd/README.md) |
| WordPress Helm chart | [helm/wordpress/README.md](helm/wordpress/README.md) |

## Kubernetes (k3s)

Install scripts live under `scripts/` (`k3s-install-server.sh`, `k3s-install-agent.sh`, `k3s-print-join-token.sh`, `k3s-label-nodes.sh`). See [k8s/README.md](k8s/README.md) for the full cluster setup flow.

## Helm

The Helm chart is available at `helm/wordpress`.

Install or upgrade dev with the dev values file plus a **local** secrets file (never committed). Dev includes an in-cluster MariaDB StatefulSet when `mariadb.enabled=true`:

```bash
cp helm/wordpress/values-dev.secrets.example.yaml helm/wordpress/values-dev.secrets.yaml
# Edit values-dev.secrets.yaml with real DB password and WordPress salts, then:
helm upgrade --install wordpress ./helm/wordpress --namespace dev --create-namespace \
  -f helm/wordpress/values-dev.yaml \
  -f helm/wordpress/values-dev.secrets.yaml
```

Install or upgrade prod with the prod values file:

```bash
cp helm/wordpress/values-prod.secrets.example.yaml helm/wordpress/values-prod.secrets.yaml
# Edit values-prod.secrets.yaml, then:
helm upgrade --install wordpress ./helm/wordpress --namespace prod --create-namespace \
  -f helm/wordpress/values-prod.yaml \
  -f helm/wordpress/values-prod.secrets.yaml
```

Validate the chart and run unit tests (same as CI):

```bash
bash scripts/ci-test.sh
```

Lint only (no pytest):

```bash
bash scripts/ci-lint.sh
```

### Testing

| Command | What it runs |
|---------|----------------|
| `bash scripts/ci-test.sh` | Lint + Helm validation + **unit tests** (CI default) |
| `bash scripts/ci-integration-test.sh` | Post-deploy suite: integration + E2E (HTTP/TLS, RSS, cluster, REST API, admin publish) |
| `bash scripts/ci-api-test.sh` | Alias for `ci-integration-test.sh` |
| `pytest` | Unit tests only (`pytest.ini` selects `-m unit`) |
| `pytest -m integration` | Live deployment tests (site + cluster + REST API) |
| `pytest -m e2e` | Admin login, publish post, logout (needs `WORDPRESS_ADMIN_PASSWORD`) |
| `pytest -m api` | WordPress REST API checks only |
| `bash tests/run_smoke_tests.sh` | Bash smoke tests against a running site (HTTP + REST API) |

Unit tests cover the whole repo without a live cluster: every tracked `.py` / `.sh` file, parseable YAML, Helm lint + template shape (dev/prod), `k8s/` manifests, Terraform fmt/validate, Docker build contexts, GitHub/cicd workflows, and `scripts/generate-helm-secrets-yaml.py`. Optional: install `kubeconform` locally to also validate `k8s/` schemas in unit tests.

Integration tests need a configured environment:

```bash
source tests/set_test_env.sh
pytest -m integration
```
