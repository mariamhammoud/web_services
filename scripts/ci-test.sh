#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

info() {
  echo "[CI TEST] $*"
}

info "Installing lint and test dependencies"
python3 -m pip install --upgrade yamllint -r "$ROOT/requirements-dev.txt"

info "Running lint checks"
bash "$ROOT/scripts/ci-lint.sh"

info "Running unit tests"
cd "$ROOT"
python3 -m pytest

info "CI test checks passed"
