from pathlib import Path

import pytest

from tests._helpers import git_ls_files, helm_template

ROOT = Path(__file__).resolve().parent.parent


@pytest.fixture(scope="session")
def repo_root():
    return ROOT


@pytest.fixture(scope="session")
def git_files(repo_root):
    return git_ls_files(repo_root)


@pytest.fixture(scope="session")
def helm_rendered_dev(repo_root):
    return helm_template(repo_root, "dev", "dev")


@pytest.fixture(scope="session")
def helm_rendered_prod(repo_root):
    return helm_template(repo_root, "prod", "prod")
