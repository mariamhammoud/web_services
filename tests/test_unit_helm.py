"""Unit tests for the WordPress Helm chart (lint + rendered manifest shape)."""
from __future__ import annotations

import shutil

import pytest

from tests._helpers import helm_lint, kinds_in_manifest, parse_helm_rendered_manifest

pytestmark = pytest.mark.unit

COMMON_KINDS = frozenset(
    {
        "Deployment",
        "Service",
        "Ingress",
        "ConfigMap",
        "PersistentVolumeClaim",
    }
)

ENV_KINDS = {
    "dev": COMMON_KINDS | {"StatefulSet"},
    "prod": COMMON_KINDS,
}


@pytest.fixture(scope="module")
def require_helm():
    if shutil.which("helm") is None:
        pytest.skip("helm is not installed")


@pytest.mark.parametrize("environment", ["dev", "prod"])
def test_helm_lint_passes(repo_root, require_helm, environment):
    helm_lint(repo_root, environment)


@pytest.mark.parametrize(
    "rendered_fixture,environment",
    [
        ("helm_rendered_dev", "dev"),
        ("helm_rendered_prod", "prod"),
    ],
)
def test_helm_template_includes_core_resources(request, require_helm, rendered_fixture, environment):
    rendered = request.getfixturevalue(rendered_fixture)
    kinds = kinds_in_manifest(rendered)
    required = ENV_KINDS[environment]
    missing = required - kinds
    assert not missing, f"Rendered chart missing kinds: {sorted(missing)}"

    docs = parse_helm_rendered_manifest(rendered)
    assert docs, f"Expected rendered manifests for {environment}"
    names = {doc.get("metadata", {}).get("name") for doc in docs if doc.get("metadata")}
    assert any(names), f"Expected named resources in {environment} render"
