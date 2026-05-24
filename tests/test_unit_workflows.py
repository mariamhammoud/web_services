"""Unit tests for GitHub Actions workflows and CI/CD layout files."""
from __future__ import annotations

import pytest

from tests._helpers import parse_yaml_documents

pytestmark = pytest.mark.unit

WORKFLOW_FILES = (
    ".github/workflows/ci.yml",
    ".github/workflows/ci-cd.yml",
    ".github/workflows/deploy-dev.yml",
    ".github/workflows/deploy-prod.yml",
)

CICD_FILES = (
    "cicd/github-actions/test.yml",
    "cicd/github-actions/build.yml",
    "cicd/github-actions/deploy-dev.yml",
    "cicd/github-actions/deploy-prod.yml",
    "cicd/jenkins/Jenkinsfile",
)


@pytest.mark.parametrize("relative_path", WORKFLOW_FILES)
def test_github_workflow_files_exist_and_define_jobs(repo_root, relative_path):
    path = repo_root / relative_path
    assert path.is_file()
    docs = parse_yaml_documents(path)
    workflow = docs[0]
    assert workflow.get("name"), f"{relative_path}: missing workflow name"
    assert "jobs" in workflow, f"{relative_path}: missing jobs"


def test_ci_workflow_runs_repo_tests(repo_root):
    docs = parse_yaml_documents(repo_root / ".github/workflows/ci.yml")
    jobs = docs[0]["jobs"]
    lint_job = jobs.get("lint") or jobs.get("test")
    assert lint_job is not None
    steps_text = str(lint_job.get("steps", []))
    assert "ci-test.sh" in steps_text or "pytest" in steps_text


@pytest.mark.parametrize("relative_path", CICD_FILES)
def test_cicd_reference_files_exist(repo_root, relative_path):
    assert (repo_root / relative_path).is_file()
