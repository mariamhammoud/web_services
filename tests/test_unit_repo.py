"""Unit tests for repository layout and cross-cutting project files."""
from __future__ import annotations

import pytest

pytestmark = pytest.mark.unit

# Anchors that must exist for the project to be coherent (not every tracked file).
REQUIRED_PATHS = (
    "README.md",
    "LICENSE",
    "pytest.ini",
    "requirements-dev.txt",
    "scripts/ci-test.sh",
    "scripts/ci-lint.sh",
    "scripts/generate-helm-secrets-yaml.py",
    "app/docker/Dockerfile",
    "db/Dockerfile",
    "helm/wordpress/Chart.yaml",
    "helm/wordpress/values.yaml",
    "helm/wordpress/values-dev.yaml",
    "helm/wordpress/values-prod.yaml",
    "k8s/namespaces.yaml",
    "k8s/cert-manager/cluster-issuer.yaml",
    "terraform/versions.tf",
    "terraform/main.tf",
    "terraform/terraform.tfvars.example",
    "docs/setup.md",
    "docs/terraform.md",
    "trivy.yaml",
    ".yamllint",
)


@pytest.mark.parametrize("relative_path", REQUIRED_PATHS)
def test_required_repo_files_exist(repo_root, relative_path):
    path = repo_root / relative_path
    assert path.is_file(), f"Expected file missing: {relative_path}"


def test_helm_chart_metadata(repo_root):
    chart = repo_root / "helm/wordpress/Chart.yaml"
    text = chart.read_text(encoding="utf-8")
    assert "name: wordpress" in text
    assert "apiVersion: v2" in text


def test_helm_values_define_wordpress_image(repo_root):
    values = (repo_root / "helm/wordpress/values.yaml").read_text(encoding="utf-8")
    assert "wordpress:" in values
    assert "image:" in values


def test_git_tracks_core_project_directories(git_files):
    prefixes = {p.split("/")[0] for p in git_files}
    for directory in ("app", "db", "helm", "k8s", "scripts", "terraform", "tests", ".github"):
        assert directory in prefixes, f"Expected git to track files under {directory}/"
