"""Unit tests for Docker build contexts (Dockerfiles and referenced files)."""
from __future__ import annotations

import re

import pytest

pytestmark = pytest.mark.unit

WORDPRESS_DOCKER = "app/docker"
MARIADB_DOCKER = "db"


def _dockerfile_copy_paths(dockerfile_text: str) -> list[str]:
    return re.findall(r"^\s*COPY\s+(\S+)", dockerfile_text, re.MULTILINE)


@pytest.mark.parametrize(
    "dockerfile,copy_paths",
    [
        (
            f"{WORDPRESS_DOCKER}/Dockerfile",
            [
                "./wp-config.php",
                "./nginx.conf",
                "./supervisord.conf",
                "./entrypoint.sh",
                "./wordpress-auto-install.sh",
            ],
        ),
        (f"{MARIADB_DOCKER}/Dockerfile", ["init.sql"]),
    ],
)
def test_dockerfile_from_and_copy_sources_exist(repo_root, dockerfile, copy_paths):
    path = repo_root / dockerfile
    text = path.read_text(encoding="utf-8")
    assert re.search(r"^FROM\s+\S+", text, re.MULTILINE), f"{dockerfile}: missing FROM"
    for copy_src in copy_paths:
        assert (path.parent / copy_src.removeprefix("./")).is_file(), (
            f"{dockerfile} copies missing file: {copy_src}"
        )


def test_wordpress_dockerfile_exposes_http_port(repo_root):
    text = (repo_root / WORDPRESS_DOCKER / "Dockerfile").read_text(encoding="utf-8")
    assert "EXPOSE 80" in text


def test_mariadb_dockerfile_exposes_mysql_port(repo_root):
    text = (repo_root / MARIADB_DOCKER / "Dockerfile").read_text(encoding="utf-8")
    assert "EXPOSE 3306" in text


def test_wp_config_reads_required_env_vars(repo_root):
    text = (repo_root / WORDPRESS_DOCKER / "wp-config.php").read_text(encoding="utf-8")
    for var in (
        "WORDPRESS_DB_NAME",
        "WORDPRESS_DB_USER",
        "WORDPRESS_DB_PASSWORD",
        "WORDPRESS_DB_HOST",
        "WORDPRESS_HOME",
        "WORDPRESS_SITEURL",
    ):
        assert var in text, f"wp-config.php should reference {var}"


def test_db_init_sql_creates_database(repo_root):
    text = (repo_root / MARIADB_DOCKER / "init.sql").read_text(encoding="utf-8").upper()
    assert "CREATE" in text and "DATABASE" in text
