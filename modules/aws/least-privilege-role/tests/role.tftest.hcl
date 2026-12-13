mock_provider "aws" {}

variables {
  name = "report-reader"
  statements = [{
    sid       = "ReadReports"
    actions   = ["s3:GetObject", "s3:ListBucket"]
    resources = ["arn:aws:s3:::example-reports", "arn:aws:s3:::example-reports/*"]
  }]
}

run "service_trust_is_exact" {
  command = plan

  variables {
    trusted_principals = { services = ["lambda.amazonaws.com"] }
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Principal.Service == ["lambda.amazonaws.com"]
    error_message = "trust policy must name only the requested service"
  }

  assert {
    condition     = !can(jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition)
    error_message = "no empty Condition block when no conditions are requested"
  }
}

run "policy_has_no_wildcards" {
  command = plan

  variables {
    trusted_principals = { services = ["lambda.amazonaws.com"] }
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_policy.this.policy).Statement :
      alltrue([for a in s.Action : !strcontains(a, "*")]) && !contains(s.Resource, "*")
    ])
    error_message = "rendered policy must contain no wildcard actions or bare wildcard resources"
  }

  assert {
    condition     = jsondecode(aws_iam_policy.this.policy).Statement[0].Sid == "ReadReports"
    error_message = "statement sid must be preserved"
  }
}

run "mfa_and_external_id_conditions" {
  command = plan

  variables {
    trusted_principals = { aws = ["arn:aws:iam::123456789012:role/operator"] }
    require_mfa        = true
    external_id        = "unique-id-123"
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.Bool["aws:MultiFactorAuthPresent"] == "true"
    error_message = "MFA condition missing"
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["sts:ExternalId"] == "unique-id-123"
    error_message = "ExternalId condition missing"
  }
}

run "github_oidc_pins_audience_and_subject" {
  command = plan

  variables {
    github_oidc = {
      provider_arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
      subjects     = ["repo:example/app:ref:refs/heads/main"]
    }
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Action == "sts:AssumeRoleWithWebIdentity"
    error_message = "OIDC trust must use AssumeRoleWithWebIdentity"
  }

  assert {
    condition = (
      jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"]
      == ["repo:example/app:ref:refs/heads/main"]
    )
    error_message = "subject must be pinned to the exact repo and ref"
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:aud"] == "sts.amazonaws.com"
    error_message = "audience must be pinned to sts.amazonaws.com"
  }
}

run "permissions_boundary_is_attached" {
  command = plan

  variables {
    trusted_principals       = { services = ["lambda.amazonaws.com"] }
    permissions_boundary_arn = "arn:aws:iam::123456789012:policy/team-boundary"
  }

  assert {
    condition     = aws_iam_role.this.permissions_boundary == "arn:aws:iam::123456789012:policy/team-boundary"
    error_message = "boundary must be set on the role"
  }
}

run "rejects_wildcard_action" {
  command = plan

  variables {
    trusted_principals = { services = ["lambda.amazonaws.com"] }
    statements = [{
      sid       = "Bad"
      actions   = ["s3:*"]
      resources = ["arn:aws:s3:::example-reports/*"]
    }]
  }

  expect_failures = [var.statements]
}

run "rejects_service_prefix_wildcard" {
  command = plan

  variables {
    trusted_principals = { services = ["lambda.amazonaws.com"] }
    statements = [{
      sid       = "Bad"
      actions   = ["s3:Get*"]
      resources = ["arn:aws:s3:::example-reports/*"]
    }]
  }

  expect_failures = [var.statements]
}

run "rejects_bare_wildcard_resource" {
  command = plan

  variables {
    trusted_principals = { services = ["lambda.amazonaws.com"] }
    statements = [{
      sid       = "Bad"
      actions   = ["s3:GetObject"]
      resources = ["*"]
    }]
  }

  expect_failures = [var.statements]
}

run "rejects_star_principal" {
  command = plan

  variables {
    trusted_principals = { aws = ["*"] }
  }

  expect_failures = [var.trusted_principals]
}

run "rejects_account_root_trust" {
  command = plan

  variables {
    trusted_principals = { aws = ["arn:aws:iam::123456789012:root"] }
  }

  expect_failures = [var.trusted_principals]
}

run "rejects_wildcard_github_subject" {
  command = plan

  variables {
    github_oidc = {
      provider_arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
      subjects     = ["repo:example/*:ref:refs/heads/main"]
    }
  }

  expect_failures = [var.github_oidc]
}

run "rejects_role_with_no_trust_source" {
  command = plan

  expect_failures = [aws_iam_role.this]
}
