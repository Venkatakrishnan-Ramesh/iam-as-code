"""Tests for the plan-JSON policy checker. Run: python3 -m unittest discover -s policy/tests"""
import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import check_plan  # noqa: E402


def plan(*resources):
    return {
        "resource_changes": [
            {"address": f"{t}.{n}", "type": t, "name": n, "change": {"actions": ["create"], "after": after, "after_unknown": unk}}
            for t, n, after, unk in resources
        ]
    }


def aws_policy(statements, rtype="aws_iam_policy", field="policy"):
    doc = json.dumps({"Version": "2012-10-17", "Statement": statements})
    return (rtype, "p", {field: doc}, {})


def rules(p, **kw):
    return sorted(v.rule for v in check_plan.check(p, **kw))


class AwsPolicyRules(unittest.TestCase):
    def test_scoped_allow_passes(self):
        p = plan(aws_policy([{"Effect": "Allow", "Action": ["s3:GetObject"], "Resource": ["arn:aws:s3:::b/*"]}]))
        self.assertEqual(rules(p), [])

    def test_wildcard_action_denied(self):
        p = plan(aws_policy([{"Effect": "Allow", "Action": "*", "Resource": "arn:aws:s3:::b/*"}]))
        self.assertEqual(rules(p), ["IAM-001"])

    def test_service_wildcard_action_denied(self):
        p = plan(aws_policy([{"Effect": "Allow", "Action": ["s3:Get*"], "Resource": "arn:aws:s3:::b/*"}]))
        self.assertEqual(rules(p), ["IAM-001"])

    def test_wildcard_resource_denied(self):
        p = plan(aws_policy([{"Effect": "Allow", "Action": ["s3:GetObject"], "Resource": "*"}]))
        self.assertEqual(rules(p), ["IAM-002"])

    def test_notaction_allow_denied(self):
        p = plan(aws_policy([{"Effect": "Allow", "NotAction": ["iam:*"], "Resource": "arn:aws:s3:::b/*"}]))
        self.assertEqual(rules(p), ["IAM-003"])

    def test_deny_statements_may_use_wildcards(self):
        p = plan(aws_policy([{"Effect": "Deny", "Action": ["iam:*"], "Resource": "*"}]))
        self.assertEqual(rules(p), [])

    def test_inline_role_policy_is_checked(self):
        p = plan(aws_policy([{"Effect": "Allow", "Action": "*", "Resource": "arn:aws:s3:::b"}], "aws_iam_role_policy"))
        self.assertEqual(rules(p), ["IAM-001"])

    def test_single_statement_object_form(self):
        p = plan(aws_policy({"Effect": "Allow", "Action": "ec2:*", "Resource": "arn:aws:ec2:::x"}))
        self.assertEqual(rules(p), ["IAM-001"])

    def test_unknown_policy_fails_closed(self):
        p = plan(("aws_iam_policy", "p", {}, {"policy": True}))
        self.assertEqual(rules(p), ["IAM-000"])

    def test_unknown_policy_can_be_allowed(self):
        p = plan(("aws_iam_policy", "p", {}, {"policy": True}))
        self.assertEqual(rules(p, allow_unknown=True), [])

    def test_deleted_resources_ignored(self):
        p = plan(aws_policy([{"Effect": "Allow", "Action": "*", "Resource": "*"}]))
        p["resource_changes"][0]["change"]["actions"] = ["delete"]
        self.assertEqual(rules(p), [])


class AwsTrustRules(unittest.TestCase):
    def trust(self, statement):
        return plan(aws_policy([statement], "aws_iam_role", "assume_role_policy"))

    def test_named_role_trust_passes(self):
        p = self.trust({"Effect": "Allow", "Action": "sts:AssumeRole", "Principal": {"AWS": ["arn:aws:iam::123456789012:role/x"]}})
        self.assertEqual(rules(p), [])

    def test_star_principal_without_condition_denied(self):
        p = self.trust({"Effect": "Allow", "Action": "sts:AssumeRole", "Principal": {"AWS": "*"}})
        self.assertEqual(rules(p), ["IAM-004"])

    def test_bare_star_principal_denied(self):
        p = self.trust({"Effect": "Allow", "Action": "sts:AssumeRole", "Principal": "*"})
        self.assertEqual(rules(p), ["IAM-004"])

    def test_account_root_trust_denied(self):
        p = self.trust({"Effect": "Allow", "Action": "sts:AssumeRole", "Principal": {"AWS": "arn:aws:iam::123456789012:root"}})
        self.assertEqual(rules(p), ["IAM-005"])

    def test_oidc_trust_without_sub_condition_denied(self):
        p = self.trust({
            "Effect": "Allow", "Action": "sts:AssumeRoleWithWebIdentity",
            "Principal": {"Federated": "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"},
        })
        self.assertEqual(rules(p), ["IAM-006"])

    def test_oidc_trust_with_pinned_sub_passes(self):
        p = self.trust({
            "Effect": "Allow", "Action": "sts:AssumeRoleWithWebIdentity",
            "Principal": {"Federated": "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"},
            "Condition": {"StringEquals": {"token.actions.githubusercontent.com:sub": ["repo:o/r:ref:refs/heads/main"]}},
        })
        self.assertEqual(rules(p), [])

    def test_oidc_trust_with_wildcard_sub_denied(self):
        p = self.trust({
            "Effect": "Allow", "Action": "sts:AssumeRoleWithWebIdentity",
            "Principal": {"Federated": "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"},
            "Condition": {"StringLike": {"token.actions.githubusercontent.com:sub": "repo:o/*"}},
        })
        self.assertEqual(rules(p), ["IAM-006"])


class GcpRules(unittest.TestCase):
    def member(self, role, member="serviceAccount:a@p.iam.gserviceaccount.com", rtype="google_project_iam_member"):
        return plan((rtype, "m", {"role": role, "member": member}, {}))

    def test_predefined_role_passes(self):
        self.assertEqual(rules(self.member("roles/storage.objectViewer")), [])

    def test_primitive_role_denied(self):
        for role in ("roles/owner", "roles/editor", "roles/viewer"):
            self.assertEqual(rules(self.member(role)), ["IAM-007"], role)

    def test_public_member_denied(self):
        for m in ("allUsers", "allAuthenticatedUsers"):
            self.assertEqual(rules(self.member("roles/storage.objectViewer", m)), ["IAM-008"], m)

    def test_binding_members_list_checked(self):
        p = plan(("google_project_iam_binding", "b", {"role": "roles/storage.objectViewer", "members": ["allUsers"]}, {}))
        self.assertEqual(rules(p), ["IAM-008"])

    def test_service_account_key_denied(self):
        p = plan(("google_service_account_key", "k", {}, {}))
        self.assertEqual(rules(p), ["IAM-009"])

    def test_aws_access_key_denied(self):
        p = plan(("aws_iam_access_key", "k", {}, {}))
        self.assertEqual(rules(p), ["IAM-009"])


class Cli(unittest.TestCase):
    def test_exit_codes(self):
        import subprocess, tempfile
        script = Path(check_plan.__file__)
        bad = plan(aws_policy([{"Effect": "Allow", "Action": "*", "Resource": "*"}]))
        good = plan(aws_policy([{"Effect": "Allow", "Action": ["s3:GetObject"], "Resource": ["arn:aws:s3:::b/*"]}]))
        with tempfile.TemporaryDirectory() as d:
            for name, doc, want in (("bad", bad, 1), ("good", good, 0)):
                f = Path(d) / f"{name}.json"
                f.write_text(json.dumps(doc))
                r = subprocess.run([sys.executable, str(script), str(f)], capture_output=True, text=True)
                self.assertEqual(r.returncode, want, r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
