"""Shared helpers for unit tests (no live cluster or deployment required)."""
from __future__ import annotations

import ast
import json
import subprocess
from pathlib import Path

import yaml

# Helm chart templates use Go directives; validate via helm template instead.
YAML_SKIP_PREFIXES = (
    "helm/wordpress/templates/",
)

YAML_SKIP_EXACT = frozenset(
    {
        # Kustomize-only file; not a standalone Kubernetes object.
        "k8s/monitoring/kustomization.yaml",
        # Helm/Argo values snippets, not Kubernetes API objects.
        "k8s/argocd/values.yaml",
        "k8s/argocd/values-edge-url.example.yaml",
        # Grafana/Prometheus app config mounted into pods — not Kubernetes API objects.
        "k8s/monitoring/config/grafana-dashboards.yaml",
        "k8s/monitoring/config/grafana-datasources.yaml",
        "k8s/monitoring/config/prometheus.yml",
        "k8s/monitoring/config/alerts.yml",
        "k8s/monitoring/config/alertmanager.yml",
    }
)

# Placeholder workflow copies; may be intentionally empty until wired up.
YAML_ALLOW_EMPTY = frozenset(
    {
        "cicd/github-actions/build.yml",
        "cicd/github-actions/test.yml",
        "cicd/github-actions/deploy-dev.yml",
        "cicd/github-actions/deploy-prod.yml",
        "k8s/monitoring/examples/grafana-dev-user.secret.example.yaml",
        "k8s/monitoring/examples/grafana-admin.secret.example.yaml",
        "k8s/monitoring/examples/alertmanager-smtp.secret.example.yaml",
        "k8s/examples/wordpress-helm-credentials.secret.example.yaml",
        "security/dependabot.yml",
    }
)


def git_ls_files(repo_root: Path) -> list[str]:
    completed = subprocess.run(
        ["git", "-C", str(repo_root), "ls-files"],
        capture_output=True,
        text=True,
        check=True,
    )
    return [line for line in completed.stdout.splitlines() if line]


def should_parse_yaml(relative_path: str) -> bool:
    if not (relative_path.endswith(".yaml") or relative_path.endswith(".yml")):
        return False
    if relative_path in YAML_SKIP_EXACT:
        return False
    return not any(relative_path.startswith(prefix) for prefix in YAML_SKIP_PREFIXES)


def parse_yaml_documents(path: Path) -> list[dict]:
    documents: list[dict] = []
    for doc in yaml.safe_load_all(path.read_text(encoding="utf-8")):
        if doc is not None:
            if not isinstance(doc, dict):
                raise AssertionError(f"{path}: expected mapping documents, got {type(doc).__name__}")
            documents.append(doc)
    return documents


def parse_python_file(path: Path) -> None:
    ast.parse(path.read_text(encoding="utf-8"), filename=str(path))


def check_shell_syntax(path: Path) -> None:
    subprocess.run(
        ["bash", "-n", str(path)],
        capture_output=True,
        text=True,
        check=True,
    )


def helm_template(repo_root: Path, environment: str, namespace: str) -> str:
    chart_dir = repo_root / "helm/wordpress"
    values = chart_dir / f"values-{environment}.yaml"
    secrets = chart_dir / f"values-{environment}.secrets.example.yaml"
    completed = subprocess.run(
        [
            "helm",
            "template",
            "wordpress",
            str(chart_dir),
            "--namespace",
            namespace,
            "-f",
            str(values),
            "-f",
            str(secrets),
        ],
        cwd=repo_root,
        capture_output=True,
        text=True,
        check=True,
    )
    return completed.stdout


def helm_lint(repo_root: Path, environment: str) -> None:
    chart_dir = repo_root / "helm/wordpress"
    values = chart_dir / f"values-{environment}.yaml"
    secrets = chart_dir / f"values-{environment}.secrets.example.yaml"
    subprocess.run(
        ["helm", "lint", str(chart_dir), "-f", str(values), "-f", str(secrets)],
        cwd=repo_root,
        capture_output=True,
        text=True,
        check=True,
    )


def parse_helm_rendered_manifest(rendered: str) -> list[dict]:
    return [
        doc
        for doc in yaml.safe_load_all(rendered)
        if doc is not None and isinstance(doc, dict)
    ]


def kinds_in_manifest(rendered: str) -> set[str]:
    return {doc.get("kind") for doc in parse_helm_rendered_manifest(rendered) if doc.get("kind")}


def load_json_file(path: Path) -> object:
    return json.loads(path.read_text(encoding="utf-8"))
