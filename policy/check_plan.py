#!/usr/bin/env python3
"""Policy-as-code gate for `terraform show -json` plan output.

Fails (exit 1) when a plan would create IAM that violates the rule set below.
Stdlib only, so it runs anywhere CI runs. Usage:

    terraform show -json plan.bin > plan.json
    python3 policy/check_plan.py plan.json [more.json ...] [--allow-unknown]

Rules
  IAM-000  policy document not known at plan time (fail closed)
  IAM-001  Allow statement with a wildcard action ("*" or "s3:Get*")
  IAM-002  Allow statement whose resource is a bare "*"
  IAM-003  Allow statement using NotAction
  IAM-004  trust policy names "*" as principal
  IAM-005  trust policy trusts an account root
  IAM-006  OIDC trust without an exact, wildcard-free `sub` condition
  IAM-007  GCP primitive role (owner, editor, viewer)
  IAM-008  GCP allUsers / allAuthenticatedUsers member
  IAM-009  long-lived credential resource (service account key, IAM access key)
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Iterable

AWS_POLICY_FIELDS = {
    "aws_iam_policy": "policy",
    "aws_iam_role_policy": "policy",
    "aws_iam_user_policy": "policy",
    "aws_iam_group_policy": "policy",
}
AWS_TRUST_FIELDS = {"aws_iam_role": "assume_role_policy"}
GCP_BINDING_TYPES = re.compile(r"^google_\w+_iam_(member|binding)$")
PRIMITIVE_ROLES = {"roles/owner", "roles/editor", "roles/viewer"}
PUBLIC_MEMBERS = {"allUsers", "allAuthenticatedUsers"}
LONG_LIVED = {"google_service_account_key", "aws_iam_access_key"}
BARE_WILDCARD_ARN = re.compile(r"^arn:[^:]*:[^:]*:[^:]*:[^:]*:\*$")
ROOT_ARN = re.compile(r"^arn:[^:]*:iam::\d{12}:root$")
SUB_KEY = re.compile(r":sub$")


@dataclass(frozen=True)
class Violation:
    rule: str
    address: str
    message: str

    def __str__(self) -> str:
        return f"{self.rule} {self.address}: {self.message}"


def as_list(value: Any) -> list:
    if value is None:
        return []
    return value if isinstance(value, list) else [value]


def statements(doc: dict) -> list[dict]:
    return [s for s in as_list(doc.get("Statement")) if isinstance(s, dict)]


def has_wildcard(value: str) -> bool:
    return "*" in value


def check_identity_policy(address: str, doc: dict) -> Iterable[Violation]:
    for stmt in statements(doc):
        if stmt.get("Effect") != "Allow":
            continue
        sid = stmt.get("Sid", "<no sid>")
        if "NotAction" in stmt:
            yield Violation("IAM-003", address, f"statement {sid} uses NotAction in an Allow")
        for action in as_list(stmt.get("Action")):
            if has_wildcard(str(action)):
                yield Violation("IAM-001", address, f"statement {sid} allows wildcard action {action!r}")
        for resource in as_list(stmt.get("Resource")):
            r = str(resource)
            if r == "*" or BARE_WILDCARD_ARN.match(r):
                yield Violation("IAM-002", address, f"statement {sid} allows bare wildcard resource {r!r}")


def check_trust_policy(address: str, doc: dict) -> Iterable[Violation]:
    for stmt in statements(doc):
        if stmt.get("Effect") != "Allow":
            continue
        sid = stmt.get("Sid", "<no sid>")
        principal = stmt.get("Principal")
        if principal == "*":
            yield Violation("IAM-004", address, f"statement {sid} trusts any principal")
            continue
        if not isinstance(principal, dict):
            continue
        for kind, values in principal.items():
            for p in map(str, as_list(values)):
                if p == "*":
                    yield Violation("IAM-004", address, f"statement {sid} trusts any {kind} principal")
                elif kind == "AWS" and ROOT_ARN.match(p):
                    yield Violation("IAM-005", address, f"statement {sid} trusts account root {p}")
        if "Federated" in principal and "AssumeRoleWithWebIdentity" in " ".join(map(str, as_list(stmt.get("Action")))):
            subs = [
                sub
                for operator in (stmt.get("Condition") or {}).values()
                for key, value in operator.items()
                if SUB_KEY.search(key)
                for sub in as_list(value)
            ]
            if not subs or any(has_wildcard(str(s)) for s in subs):
                yield Violation("IAM-006", address, f"statement {sid} OIDC trust lacks an exact `sub` condition")


def check_gcp(address: str, rtype: str, after: dict) -> Iterable[Violation]:
    role = after.get("role")
    if role in PRIMITIVE_ROLES:
        yield Violation("IAM-007", address, f"primitive role {role}")
    members = as_list(after.get("member")) + as_list(after.get("members"))
    for m in members:
        if m in PUBLIC_MEMBERS:
            yield Violation("IAM-008", address, f"public member {m}")


def check(plan: dict, allow_unknown: bool = False) -> list[Violation]:
    found: list[Violation] = []
    for rc in plan.get("resource_changes", []):
        change = rc.get("change", {})
        if change.get("actions") in (["delete"], ["no-op"]):
            continue
        address, rtype = rc.get("address", "?"), rc.get("type", "")
        after = change.get("after") or {}
        unknown = change.get("after_unknown") or {}

        if rtype in LONG_LIVED:
            found.append(Violation("IAM-009", address, f"{rtype} creates a long-lived credential"))

        for fields, checker in ((AWS_POLICY_FIELDS, check_identity_policy), (AWS_TRUST_FIELDS, check_trust_policy)):
            field = fields.get(rtype)
            if field is None:
                continue
            raw = after.get(field)
            if raw is None or unknown.get(field):
                if not allow_unknown:
                    found.append(Violation("IAM-000", address, f"{field} is not known at plan time"))
                continue
            found.extend(checker(address, json.loads(raw)))

        if GCP_BINDING_TYPES.match(rtype):
            found.extend(check_gcp(address, rtype, after))
    return found


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("plans", nargs="+", type=Path, help="plan JSON files from `terraform show -json`")
    ap.add_argument("--allow-unknown", action="store_true", help="do not fail on policies unknown at plan time")
    args = ap.parse_args(argv)

    total = 0
    for path in args.plans:
        violations = check(json.loads(path.read_text()), allow_unknown=args.allow_unknown)
        for v in violations:
            print(f"{path}: {v}")
        print(f"{path}: {len(violations)} violation(s)")
        total += len(violations)
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main())
