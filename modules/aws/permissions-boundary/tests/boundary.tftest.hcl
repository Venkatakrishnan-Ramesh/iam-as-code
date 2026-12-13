mock_provider "aws" {}

variables {
  name              = "team-boundary"
  allowed_actions   = ["s3:GetObject", "s3:PutObject"]
  allowed_resources = ["arn:aws:s3:::example-team-data/*"]
}

run "ceiling_and_escalation_denies" {
  command = plan

  assert {
    condition     = jsondecode(aws_iam_policy.boundary.policy).Statement[0].Effect == "Allow"
    error_message = "first statement must be the allow ceiling"
  }

  assert {
    condition = (
      contains(jsondecode(aws_iam_policy.boundary.policy).Statement[1].Action, "iam:PutRolePolicy")
      && contains(jsondecode(aws_iam_policy.boundary.policy).Statement[1].Action, "iam:DeleteRolePermissionsBoundary")
      && jsondecode(aws_iam_policy.boundary.policy).Statement[1].Effect == "Deny"
    )
    error_message = "boundary must deny privilege escalation and boundary removal"
  }

  assert {
    condition     = length(jsondecode(aws_iam_policy.boundary.policy).Statement) == 2
    error_message = "no region statement when allowed_regions is empty"
  }
}

run "region_lock_when_requested" {
  command = plan

  variables {
    allowed_regions = ["eu-west-1"]
  }

  assert {
    condition     = jsondecode(aws_iam_policy.boundary.policy).Statement[2].Condition.StringNotEquals["aws:RequestedRegion"] == ["eu-west-1"]
    error_message = "region deny must list the allowed regions"
  }
}

run "rejects_wildcard_ceiling_action" {
  command = plan

  variables {
    allowed_actions = ["s3:*"]
  }

  expect_failures = [var.allowed_actions]
}

run "rejects_bare_wildcard_resource" {
  command = plan

  variables {
    allowed_resources = ["*"]
  }

  expect_failures = [var.allowed_resources]
}
