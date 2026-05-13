#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHART_DIR="$ROOT/helm/wordpress"
RENDER_DIR="${TMPDIR:-/tmp}/web-services-ci-rendered"

info() {
  echo "[CI LINT] $*"
}

require_command() {
  local command_name="$1"
  if ! command -v "$command_name" >/dev/null 2>&1; then
    echo "Missing required command: $command_name" >&2
    exit 1
  fi
}

lint_helm_environment() {
  local environment="$1"
  local namespace="$2"
  local values_file="$CHART_DIR/values-${environment}.yaml"
  local secrets_file="$CHART_DIR/values-${environment}.secrets.example.yaml"
  local rendered_file="$RENDER_DIR/${environment}.yaml"

  info "Helm lint: $environment"
  helm lint "$CHART_DIR" -f "$values_file" -f "$secrets_file"

  info "Helm template: $environment"
  helm template wordpress "$CHART_DIR" --namespace "$namespace" -f "$values_file" -f "$secrets_file" >"$rendered_file"

  if command -v kubeconform >/dev/null 2>&1; then
    info "Kubernetes schema validation: $environment"
    kubeconform -summary -strict -ignore-missing-schemas "$rendered_file"
  else
    info "Skipping kubeconform validation; kubeconform is not installed"
  fi
}

info "Checking required tools"
require_command helm
require_command bash
require_command python3

mkdir -p "$RENDER_DIR"

lint_helm_environment dev dev
lint_helm_environment prod prod

info "Checking shell syntax"
while IFS= read -r shell_file; do
  bash -n "$ROOT/$shell_file"
done < <(git -C "$ROOT" ls-files '*.sh')

info "Checking Python syntax"
python3 - "$ROOT" <<'PY'
import ast
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
for path in root.rglob("*.py"):
    if ".git" in path.parts or "__pycache__" in path.parts:
        continue
    ast.parse(path.read_text(), filename=str(path))
PY

info "CI lint checks passed"
