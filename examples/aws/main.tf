terraform {
  required_version = ">= 1.7"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.81, < 7.0"
    }
  }
}

variable "region" {
  type    = string
  default = "eu-west-1"
}

# CI sets this so `terraform plan` runs with no AWS account or credentials.
variable "offline" {
  type    = bool
  default = false
}

provider "aws" {
  region                      = var.region
  skip_credentials_validation = var.offline
  skip_requesting_account_id  = var.offline
  skip_metadata_api_check     = var.offline
}

locals {
  account_id = "123456789012" # documentation account; replace with your own
  repo       = "example-org/example-app"

  # The provider ARN is deterministic, so build it instead of reading the
  # resource attribute. That keeps the trust policy known at plan time, which
  # the policy gate in policy/check_plan.py needs in order to evaluate it.
  github_oidc_provider_arn = "arn:aws:iam::${local.account_id}:oidc-provider/token.actions.githubusercontent.com"
}

# One per account. Skip this module if the account already has the provider.
module "github_oidc" {
  source = "../../modules/aws/github-oidc-provider"
}

module "boundary" {
  source = "../../modules/aws/permissions-boundary"

  name              = "example-ci-boundary"
  allowed_actions   = ["s3:GetObject", "s3:PutObject", "s3:ListBucket"]
  allowed_resources = ["arn:aws:s3:::example-artifacts", "arn:aws:s3:::example-artifacts/*"]
  allowed_regions   = [var.region]
}

# A CI role that can only write build artifacts from the main branch.
module "ci_deployer" {
  source = "../../modules/aws/least-privilege-role"

  name = "example-ci-deployer"

  github_oidc = {
    provider_arn = local.github_oidc_provider_arn
    subjects     = ["repo:${local.repo}:ref:refs/heads/main"]
  }

  statements = [
    {
      sid       = "WriteArtifacts"
      actions   = ["s3:PutObject", "s3:GetObject"]
      resources = ["arn:aws:s3:::example-artifacts/builds/*"]
    },
    {
      sid       = "ListArtifacts"
      actions   = ["s3:ListBucket"]
      resources = ["arn:aws:s3:::example-artifacts"]
      condition = { StringLike = { "s3:prefix" = ["builds/*"] } }
    },
  ]

  permissions_boundary_arn = module.boundary.arn
  max_session_duration     = 3600
}

# A human break-glass reader: named role only, MFA enforced.
module "audit_reader" {
  source = "../../modules/aws/least-privilege-role"

  name = "example-audit-reader"

  trusted_principals = { aws = ["arn:aws:iam::${local.account_id}:role/security-team"] }
  require_mfa        = true

  statements = [{
    sid       = "ReadAuditLogs"
    actions   = ["s3:GetObject", "s3:ListBucket"]
    resources = ["arn:aws:s3:::example-audit-logs", "arn:aws:s3:::example-audit-logs/*"]
  }]

  permissions_boundary_arn = module.boundary.arn
}
