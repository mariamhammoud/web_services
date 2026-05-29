# CI/CD layout

**Active workflows** live under **[`.github/workflows/`](../.github/workflows/)**. That directory is the source of truth for GitHub Actions.

This `cicd/` folder keeps **reference paths** expected by the repository layout and unit tests (`tests/test_unit_workflows.py`). Files under `cicd/github-actions/` may be empty placeholders; do not copy them into `.github/` without reviewing the real workflows.

## Primary pipeline

| Workflow | Trigger | Role |
|----------|---------|------|
| [`ci-cd.yml`](../.github/workflows/ci-cd.yml) | Push to `dev`, `main` | Test → Trivy IaC → build/scan/push images → deploy-dev → integration-test-dev → deploy-prod (main + approval) |
| [`ci.yml`](../.github/workflows/ci.yml) | Manual / reusable | Lint and unit tests |
| [`deploy-dev.yml`](../.github/workflows/deploy-dev.yml) | `workflow_dispatch` | Re-run dev secrets + Argo sync only |
| [`deploy-prod.yml`](../.github/workflows/deploy-prod.yml) | `workflow_dispatch` | Re-run prod deploy (with environment gate) |
| [`dependency-review.yml`](../.github/workflows/dependency-review.yml) | PRs | GitHub dependency review |

Full narrative: **[docs/cicd-pipeline.md](../docs/cicd-pipeline.md)** · Diagram: **[docs/images/cicd-pipeline.png](../docs/images/cicd-pipeline.png)**

## GitOps (CD)

Deployments to the cluster are applied by **Argo CD**, not by `helm upgrade` in deploy jobs:

- Applications: `wordpress-dev`, `wordpress-prod` ([`k8s/argocd/applications/`](../k8s/argocd/applications/))
- Chart path: `helm/wordpress`
- Deploy jobs: refresh Secrets, `argocd app set` image tags, `argocd app sync`

Install and ops: [k8s/argocd/README.md](../k8s/argocd/README.md)

## Self-hosted runner

Deploy jobs use a **self-hosted** runner on `k8s-worker-cicd` (`192.168.100.20`) with LAN access to the API and Argo CD. Setup: [docs/github-self-hosted-runner.md](../docs/github-self-hosted-runner.md)

## `cicd/github-actions/` (reference copies)

| File | Status | Canonical workflow |
|------|--------|-------------------|
| `test.yml` | Placeholder | `ci-cd.yml` job `test` |
| `build.yml` | Placeholder | `ci-cd.yml` job `build-scan-push` |
| `deploy-dev.yml` | Placeholder | `ci-cd.yml` job `deploy-dev` + [`deploy-dev.yml`](../.github/workflows/deploy-dev.yml) |
| `deploy-prod.yml` | Placeholder | `ci-cd.yml` job `deploy-prod` + [`deploy-prod.yml`](../.github/workflows/deploy-prod.yml) |

## Jenkins

[`jenkins/Jenkinsfile`](jenkins/Jenkinsfile) is a **placeholder** for assignment layout. This project uses **GitHub Actions + Argo CD** only.

## Required GitHub configuration

- Repository **Secrets** (see [helm/wordpress/README.md](../helm/wordpress/README.md#github-actions-secrets-deploy-workflows))
- **Environment** named `production` with required reviewers for prod deploys
