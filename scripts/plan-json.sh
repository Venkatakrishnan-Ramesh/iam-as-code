#!/usr/bin/env bash
# Plan a root module with no cloud account and print its plan JSON path.
# Usage: scripts/plan-json.sh <dir>   (writes <dir>/plan.json)
set -euo pipefail
dir="${1:?usage: plan-json.sh <dir>}"
cd "$dir"

# Fake credentials: nothing here calls a cloud API. Plans of these resources are
# computed locally by the providers.
export AWS_ACCESS_KEY_ID=offline AWS_SECRET_ACCESS_KEY=offline AWS_EC2_METADATA_DISABLED=true
export GOOGLE_OAUTH_ACCESS_TOKEN=offline
export TF_IN_AUTOMATION=1

terraform init -backend=false -input=false >/dev/null
args=()
if grep -q 'variable "offline"' ./*.tf; then args+=(-var offline=true); fi
terraform plan -input=false -lock=false "${args[@]}" -out=plan.bin >/dev/null
terraform show -json plan.bin >plan.json
rm -f plan.bin
echo "$dir/plan.json"
