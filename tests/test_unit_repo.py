import pytest

pytestmark = pytest.mark.unit

DOCKERFILE = "app/docker/Dockerfile"
CHART = "helm/wordpress"
CHART_FILES = (
    "Chart.yaml",
    "values.yaml",
    "values-dev.yaml",
    "values-prod.yaml",
    "values-dev.secrets.example.yaml",
    "values-prod.secrets.example.yaml",
)


@pytest.mark.parametrize("relative_path", [DOCKERFILE, *[f"{CHART}/{name}" for name in CHART_FILES]])
def test_required_repo_files_exist(repo_root, relative_path):
    path = repo_root / relative_path
    assert path.is_file(), f"Expected file missing: {relative_path}"


def test_helm_chart_has_wordpress_key(repo_root):
    values = (repo_root / CHART / "values.yaml").read_text(encoding="utf-8")
    assert "wordpress:" in values
    assert "image:" in values
