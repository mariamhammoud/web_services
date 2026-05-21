"""Load scripts/generate-helm-secrets-yaml.py as an importable module for tests."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "generate-helm-secrets-yaml.py"

_spec = spec_from_file_location("generate_helm_secrets_yaml", SCRIPT)
assert _spec and _spec.loader
_mod = module_from_spec(_spec)
_spec.loader.exec_module(_mod)

_yaml_double_quoted = _mod._yaml_double_quoted
_wordpress_secret_string_data = _mod._wordpress_secret_string_data
cmd_helm = _mod.cmd_helm
cmd_k8s_secret = _mod.cmd_k8s_secret
cmd_mariadb_k8s_secret = _mod.cmd_mariadb_k8s_secret
