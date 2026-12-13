locals {
  # Actions that let a principal widen its own power. A boundary must make these
  # unreachable regardless of what the role's identity policy says.
  privilege_escalation_actions = [
    "iam:AttachRolePolicy",
    "iam:AttachUserPolicy",
    "iam:CreateAccessKey",
    "iam:CreateLoginProfile",
    "iam:CreatePolicyVersion",
    "iam:CreateRole",
    "iam:CreateUser",
    "iam:DeleteRolePermissionsBoundary",
    "iam:DeleteUserPermissionsBoundary",
    "iam:PutRolePermissionsBoundary",
    "iam:PutRolePolicy",
    "iam:PutUserPermissionsBoundary",
    "iam:PutUserPolicy",
    "iam:SetDefaultPolicyVersion",
    "iam:UpdateAssumeRolePolicy",
    "iam:UpdateLoginProfile",
  ]

  global_service_not_actions = [
    "cloudfront:*",
    "iam:*",
    "organizations:*",
    "route53:*",
    "sts:*",
    "support:*",
  ]

  region_deny = [for _ in [1] : {
    Sid       = "DenyOutsideAllowedRegions"
    Effect    = "Deny"
    NotAction = local.global_service_not_actions
    Resource  = "*"
    Condition = { StringNotEquals = { "aws:RequestedRegion" = var.allowed_regions } }
  } if length(var.allowed_regions) > 0]
}

resource "aws_iam_policy" "boundary" {
  name        = var.name
  description = "Permissions boundary managed by iam-as-code."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid      = "AllowCeiling"
          Effect   = "Allow"
          Action   = var.allowed_actions
          Resource = var.allowed_resources
        },
        {
          Sid      = "DenyPrivilegeEscalation"
          Effect   = "Deny"
          Action   = local.privilege_escalation_actions
          Resource = "*"
        },
      ],
      local.region_deny,
    )
  })

  tags = var.tags
}
