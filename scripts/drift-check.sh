#!/usr/bin/env bash
# Drift check: exit 0 = in sync, 2 = live IAM differs from code, 1 = error.
# Needs real state and credentials (backend config + cloud auth), so CI only runs
# it on a schedule and only when a repository variable opts in.
# Usage: scripts/drift-check.sh <root-module-dir>
set -euo pipefail
dir="${1:?usage: drift-check.sh <dir>}"
cd "$dir"
terraform init -input=false >/dev/null
set +e
terraform plan -input=false -lock=false -refresh=true -detailed-exitcode -no-color
code=$?
set -e
case "$code" in
  0) echo "No drift." ;;
  2) echo "DRIFT: live IAM differs from the code in $dir." >&2 ;;
  *) echo "terraform plan failed." >&2 ;;
esac
exit "$code"
