#!/usr/bin/env bash
# Run terraform plan and exit non-zero if the plan would create or destroy VMs.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TF_DIR="$ROOT/terraform"

cd "$TF_DIR"
plan_out="$(mktemp)"
trap 'rm -f "$plan_out"' EXIT

terraform plan -no-color -out=/dev/null 2>&1 | tee "$plan_out"

if grep -qE 'Plan: [0-9]+ to add' "$plan_out" && grep -q 'to add' "$plan_out"; then
  adds="$(sed -n 's/^Plan: \([0-9]*\) to add.*/\1/p' "$plan_out" | head -1)"
  if [[ -n "$adds" && "$adds" != "0" ]]; then
    echo "" >&2
    echo "ERROR: Plan would add $adds resource(s). Do not apply — fix imports or config first." >&2
    exit 1
  fi
fi

if grep -qE 'Plan: .* to destroy' "$plan_out"; then
  destroys="$(sed -n 's/^Plan: .* \([0-9]*\) to destroy.*/\1/p' "$plan_out" | head -1)"
  if [[ -n "$destroys" && "$destroys" != "0" ]]; then
    echo "" >&2
    echo "ERROR: Plan would destroy $destroys resource(s). Review before apply." >&2
    exit 1
  fi
fi

echo ""
echo "Plan OK (no creates/destroys detected). Review any 'to change' lines before apply."
