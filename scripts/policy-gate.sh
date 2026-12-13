#!/usr/bin/env bash
# Policy-as-code gate.
#  1. Every example plan must satisfy policy/check_plan.py.
#  2. The deliberately bad fixture must be REJECTED, otherwise the gate is toothless.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"

for ex in examples/aws examples/gcp; do
  json="$("$root/scripts/plan-json.sh" "$root/$ex")"
  python3 "$root/policy/check_plan.py" "$json"
done

bad="$("$root/scripts/plan-json.sh" "$root/policy/fixtures/bad")"
if out="$(python3 "$root/policy/check_plan.py" "$bad")"; then
  echo "FAIL: the bad fixture passed the gate" >&2
  exit 1
fi
echo "bad fixture rejected as expected:"
echo "$out"

# Every rule must be exercised by the fixture, so a regression in any rule is caught.
for rule in IAM-001 IAM-002 IAM-004 IAM-005 IAM-006 IAM-007 IAM-008 IAM-009; do
  grep -q "$rule" <<<"$out" || { echo "FAIL: $rule not triggered by fixture" >&2; exit 1; }
done
echo "policy gate OK"
