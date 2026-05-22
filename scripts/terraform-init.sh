#!/usr/bin/env bash
# Initialize Terraform providers for terraform/.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TF_DIR="$ROOT/terraform"

if ! command -v terraform >/dev/null 2>&1; then
  echo "terraform CLI not found. Install OpenTofu or HashiCorp Terraform >= 1.5." >&2
  exit 1
fi

cd "$TF_DIR"
terraform init -upgrade=false
echo "Terraform initialized in $TF_DIR"
