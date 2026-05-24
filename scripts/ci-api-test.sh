#!/usr/bin/env bash
# Backward-compatible wrapper; runs the full integration suite (includes API tests).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec bash "${ROOT}/scripts/ci-integration-test.sh"
