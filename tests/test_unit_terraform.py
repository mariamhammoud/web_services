"""Unit tests for Terraform layout and validation."""
from __future__ import annotations

import os
import shutil
import subprocess

import pytest

pytestmark = pytest.mark.unit

TF_DIR = "terraform"
REQUIRED_ROOT_TF = tuple(f"terraform/{name}" for name in (
    "main.tf",
    "versions.tf",
    "providers.tf",
    "variables.tf",
    "locals.tf",
    "outputs.tf",
    "vms.tf",
    "lxc.tf",
    "network.tf",
    "security_groups.tf",
    "k3s_cluster.tf",
    "kubernetes.tf",
    "kubernetes_platform.tf",
    "kubernetes_providers.tf",
    "database.tf",
))
MODULE_TF = (
    "terraform/modules/kubernetes_platform/versions.tf",
    "terraform/modules/kubernetes_platform/variables.tf",
    "terraform/modules/kubernetes_platform/namespaces.tf",
    "terraform/modules/kubernetes_platform/database.tf",
    "terraform/modules/kubernetes_platform/loadbalancer.tf",
    "terraform/modules/kubernetes_platform/outputs.tf",
)


@pytest.mark.parametrize("relative_path", [*REQUIRED_ROOT_TF, *MODULE_TF])
def test_terraform_files_exist(repo_root, relative_path):
    path = repo_root / relative_path
    assert path.is_file(), f"Missing Terraform file: {relative_path}"


def test_all_tracked_terraform_files_under_terraform(repo_root, git_files):
    tf_files = [p for p in git_files if p.endswith(".tf")]
    assert tf_files, "Expected tracked .tf files"
    non_empty = 0
    for relative in tf_files:
        assert relative.startswith("terraform/"), f"Unexpected .tf location: {relative}"
        if (repo_root / relative).read_text(encoding="utf-8").strip():
            non_empty += 1
    assert non_empty >= 10, "Expected most Terraform files to contain configuration"


def test_terraform_versions_declares_required_providers(repo_root):
    text = (repo_root / TF_DIR / "versions.tf").read_text(encoding="utf-8")
    for provider in ("proxmox", "kubernetes", "helm", "null"):
        assert provider in text, f"versions.tf should reference provider {provider}"


def test_terraform_tfvars_example_documents_key_variables(repo_root):
    example = repo_root / TF_DIR / "terraform.tfvars.example"
    assert example.is_file()
    text = example.read_text(encoding="utf-8")
    assert "proxmox" in text.lower() or "pm_" in text


@pytest.fixture(scope="module")
def terraform_initialized(repo_root, tmp_path_factory):
    if shutil.which("terraform") is None:
        pytest.skip("terraform is not installed")
    tf_dir = repo_root / TF_DIR
    env = {**os.environ, "TF_DATA_DIR": str(tmp_path_factory.mktemp("terraform-data"))}
    subprocess.run(
        ["terraform", "-chdir=" + str(tf_dir), "init", "-backend=false", "-input=false"],
        check=True,
        capture_output=True,
        text=True,
        env=env,
    )
    return tf_dir, env


def test_terraform_fmt_is_clean(repo_root, terraform_initialized):
    tf_dir, env = terraform_initialized
    completed = subprocess.run(
        ["terraform", "-chdir=" + str(tf_dir), "fmt", "-check", "-recursive"],
        capture_output=True,
        text=True,
        env=env,
    )
    assert completed.returncode == 0, completed.stdout + completed.stderr


def test_terraform_validate_passes(repo_root, terraform_initialized):
    tf_dir, env = terraform_initialized
    completed = subprocess.run(
        ["terraform", "-chdir=" + str(tf_dir), "validate"],
        capture_output=True,
        text=True,
        env=env,
    )
    assert completed.returncode == 0, completed.stderr
