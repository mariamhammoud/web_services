import pytest

from tests._import_generate_helm_secrets import (
    _wordpress_secret_string_data,
    _yaml_double_quoted,
    cmd_helm,
    cmd_k8s_secret,
    cmd_mariadb_k8s_secret,
)

pytestmark = pytest.mark.unit


@pytest.mark.parametrize(
    "raw,expected",
    [
        ("plain", '"plain"'),
        ('say "hi"', '"say \\"hi\\""'),
        ("back\\slash", '"back\\\\slash"'),
    ],
)
def test_yaml_double_quoted(raw, expected):
    assert _yaml_double_quoted(raw) == expected


def test_wordpress_secret_string_data_has_required_keys():
    data = _wordpress_secret_string_data("db-pass", "admin-pass")
    assert data["WORDPRESS_DB_PASSWORD"] == "db-pass"
    assert data["WORDPRESS_ADMIN_PASSWORD"] == "admin-pass"
    for key in (
        "WORDPRESS_AUTH_KEY",
        "WORDPRESS_SECURE_AUTH_KEY",
        "WORDPRESS_LOGGED_IN_KEY",
        "WORDPRESS_NONCE_KEY",
        "WORDPRESS_AUTH_SALT",
        "WORDPRESS_SECURE_AUTH_SALT",
        "WORDPRESS_LOGGED_IN_SALT",
        "WORDPRESS_NONCE_SALT",
    ):
        assert len(data[key]) >= 32


def test_cmd_helm_writes_values_file(tmp_path, monkeypatch):
    monkeypatch.setenv("WORDPRESS_DB_PASSWORD", "wp-secret")
    monkeypatch.setenv("MYSQL_ROOT_PASSWORD", "root-secret")
    monkeypatch.setenv("INSTALL_ADMIN_PASSWORD", "admin-secret")
    out = tmp_path / "values.secrets.yaml"
    cmd_helm(out)
    text = out.read_text(encoding="utf-8")
    assert "wordpress:" in text
    assert "mariadb:" in text
    assert "wp-secret" in text
    assert "admin-secret" in text
    assert 'rootPassword: "root-secret"' in text


def test_cmd_k8s_secret_manifest(capsys, monkeypatch):
    monkeypatch.setenv("WORDPRESS_DB_PASSWORD", "wp-secret")
    monkeypatch.setenv("INSTALL_ADMIN_PASSWORD", "admin-secret")
    cmd_k8s_secret("dev", "wordpress-helm-credentials")
    out = capsys.readouterr().out
    assert "kind: Secret" in out
    assert "namespace: dev" in out
    assert "WORDPRESS_DB_PASSWORD: \"wp-secret\"" in out
    assert "WORDPRESS_ADMIN_PASSWORD: \"admin-secret\"" in out


def test_cmd_mariadb_k8s_secret_manifest(capsys, monkeypatch):
    monkeypatch.setenv("WORDPRESS_DB_PASSWORD", "wp-secret")
    monkeypatch.setenv("MYSQL_ROOT_PASSWORD", "root-secret")
    cmd_mariadb_k8s_secret("prod", "wordpress-mariadb-secret")
    out = capsys.readouterr().out
    assert "kind: Secret" in out
    assert "namespace: prod" in out
    assert "MARIADB_ROOT_PASSWORD: \"root-secret\"" in out
    assert "MARIADB_PASSWORD: \"wp-secret\"" in out


def test_cmd_helm_exits_when_passwords_missing(tmp_path, monkeypatch):
    monkeypatch.delenv("WORDPRESS_DB_PASSWORD", raising=False)
    monkeypatch.delenv("MYSQL_ROOT_PASSWORD", raising=False)
    with pytest.raises(SystemExit) as exc:
        cmd_helm(tmp_path / "out.yaml")
    assert exc.value.code != 0


def test_cmd_k8s_secret_exits_without_db_password(monkeypatch):
    monkeypatch.delenv("WORDPRESS_DB_PASSWORD", raising=False)
    with pytest.raises(SystemExit) as exc:
        cmd_k8s_secret("dev", "wordpress-helm-credentials")
    assert exc.value.code != 0


def test_cmd_mariadb_k8s_secret_exits_without_root_password(monkeypatch):
    monkeypatch.setenv("WORDPRESS_DB_PASSWORD", "wp-secret")
    monkeypatch.delenv("MYSQL_ROOT_PASSWORD", raising=False)
    with pytest.raises(SystemExit) as exc:
        cmd_mariadb_k8s_secret("dev", "wordpress-mariadb-secret")
    assert exc.value.code != 0
