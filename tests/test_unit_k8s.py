"""Unit tests for static Kubernetes manifests under k8s/."""
from __future__ import annotations

import json
import shutil
import subprocess

import pytest
import yaml

from tests._helpers import parse_yaml_documents

pytestmark = pytest.mark.unit

K8S_PREFIX = "k8s/"
from tests._helpers import YAML_ALLOW_EMPTY, YAML_SKIP_EXACT


def _k8s_yaml_skip() -> frozenset[str]:
    return frozenset(p for p in YAML_SKIP_EXACT if p.startswith("k8s/"))


def _k8s_yaml_paths(git_files: list[str]) -> list[str]:
    paths = []
    for path in git_files:
        if not path.startswith(K8S_PREFIX):
            continue
        if path in _k8s_yaml_skip() or path in YAML_ALLOW_EMPTY:
            continue
        if path.endswith((".yaml", ".yml")):
            paths.append(path)
    return sorted(paths)


def test_k8s_has_manifest_yaml_files(git_files):
    paths = _k8s_yaml_paths(git_files)
    assert len(paths) >= 10, "Expected a substantial set of k8s YAML manifests"


def test_k8s_yaml_documents_have_api_version_and_kind(repo_root, git_files):
    for relative_path in _k8s_yaml_paths(git_files):
        docs = parse_yaml_documents(repo_root / relative_path)
        if not docs:
            continue
        for doc in docs:
            assert doc.get("apiVersion"), f"{relative_path}: document missing apiVersion"
            assert doc.get("kind"), f"{relative_path}: document missing kind"


def test_namespaces_define_dev_and_prod(repo_root):
    docs = parse_yaml_documents(repo_root / "k8s/namespaces.yaml")
    names = {doc["metadata"]["name"] for doc in docs if doc.get("kind") == "Namespace"}
    assert names == {"dev", "prod"}


def test_wordpress_argocd_applications_reference_helm_chart(repo_root, git_files):
    app_paths = sorted(
        p
        for p in git_files
        if p.startswith("k8s/argocd/applications/wordpress-") and p.endswith(".yaml")
    )
    assert len(app_paths) >= 2
    for relative in app_paths:
        docs = parse_yaml_documents(repo_root / relative)
        app = docs[0]
        assert app["kind"] == "Application"
        assert app["spec"]["source"]["path"] == "helm/wordpress"


def test_prometheus_config_wires_alertmanager_and_rules(repo_root):
    text = (repo_root / "k8s/monitoring/config/prometheus.yml").read_text(encoding="utf-8")
    assert "rule_files:" in text
    assert "alertmanagers:" in text
    assert "alertmanager.monitoring.svc:9093" in text


def test_prometheus_alert_rules_are_valid_yaml(repo_root):
    path = repo_root / "k8s/monitoring/config/alerts.yml"
    data = yaml.safe_load(path.read_text(encoding="utf-8"))
    assert isinstance(data, dict)
    groups = data.get("groups")
    assert isinstance(groups, list) and groups
    for group in groups:
        assert group.get("name")
        assert isinstance(group.get("rules"), list) and group["rules"]


def test_monitoring_dashboard_json_files_are_valid(repo_root, git_files):
    json_paths = sorted(
        p
        for p in git_files
        if p.startswith("k8s/monitoring/config/dashboards/") and p.endswith(".json")
    )
    assert json_paths
    for relative in json_paths:
        data = json.loads((repo_root / relative).read_text(encoding="utf-8"))
        assert isinstance(data, dict)
        assert "title" in data or "panels" in data or "dashboard" in data


@pytest.mark.skipif(shutil.which("kubeconform") is None, reason="kubeconform not installed")
def test_k8s_manifests_pass_kubeconform(repo_root, git_files):
    paths = [str(repo_root / p) for p in _k8s_yaml_paths(git_files)]
    subprocess.run(
        [
            "kubeconform",
            "-summary",
            "-strict",
            "-skip",
            "ClusterIssuer,Application,Certificate",
            *paths,
        ],
        check=True,
        capture_output=True,
        text=True,
    )
