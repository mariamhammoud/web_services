"""Unit tests for every tracked Python and shell script in the repo."""
from __future__ import annotations

import pytest

from tests._helpers import (
    YAML_ALLOW_EMPTY,
    check_shell_syntax,
    parse_python_file,
    parse_yaml_documents,
    should_parse_yaml,
)

pytestmark = pytest.mark.unit


def test_all_tracked_python_files_parse(repo_root, git_files):
    py_files = [repo_root / path for path in git_files if path.endswith(".py")]
    assert py_files, "Expected at least one tracked Python file"
    for path in py_files:
        parse_python_file(path)


def test_all_tracked_shell_scripts_have_valid_syntax(repo_root, git_files):
    shell_files = [repo_root / path for path in git_files if path.endswith(".sh")]
    assert shell_files, "Expected at least one tracked shell script"
    for path in shell_files:
        check_shell_syntax(path)


def test_all_tracked_yaml_files_parse(repo_root, git_files):
    yaml_paths = [path for path in git_files if should_parse_yaml(path)]
    assert yaml_paths, "Expected tracked YAML files to validate"
    for relative in yaml_paths:
        docs = parse_yaml_documents(repo_root / relative)
        if not docs and relative in YAML_ALLOW_EMPTY:
            continue
        assert docs, f"{relative}: YAML file produced no documents"
