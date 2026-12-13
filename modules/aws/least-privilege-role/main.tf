locals {
  aws_conditions = merge(
    { for k, v in { Bool = { "aws:MultiFactorAuthPresent" = "true" } } : k => v if var.require_mfa },
    { for k, v in { StringEquals = { "sts:ExternalId" = var.external_id } } : k => v if var.external_id != null },
  )

  trust_statements = concat(
    [for _ in [1] : merge(
      { Effect = "Allow", Action = "sts:AssumeRole", Principal = { AWS = var.trusted_principals.aws } },
      { for k, v in { Condition = local.aws_conditions } : k => v if length(local.aws_conditions) > 0 },
    ) if length(var.trusted_principals.aws) > 0],
    [for _ in [1] : {
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = var.trusted_principals.services }
    } if length(var.trusted_principals.services) > 0],
    [for g in(var.github_oidc == null ? [] : [var.github_oidc]) : {
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = g.provider_arn }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = g.subjects
        }
      }
    }],
  )

  policy_statements = [for s in var.statements : merge(
    { Sid = s.sid, Effect = "Allow", Action = s.actions, Resource = s.resources },
    { for k, v in { Condition = s.condition } : k => v if length(s.condition) > 0 },
  )]
}

resource "aws_iam_role" "this" {
  name                 = var.name
  description          = var.description
  max_session_duration = var.max_session_duration
  permissions_boundary = var.permissions_boundary_arn

  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.trust_statements
  })

  tags = var.tags

  lifecycle {
    precondition {
      condition     = length(local.trust_statements) > 0
      error_message = "Set at least one trust source: trusted_principals.aws, trusted_principals.services or github_oidc."
    }
  }
}

resource "aws_iam_policy" "this" {
  name        = var.name
  description = var.description

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.policy_statements
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "this" {
  role       = aws_iam_role.this.name
  policy_arn = aws_iam_policy.this.arn
}
