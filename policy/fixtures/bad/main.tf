# Deliberately insecure. The policy gate MUST reject this plan (see scripts/policy-gate.sh).
# Never apply it. It exists only to prove the gate has teeth.
terraform {
  required_providers {
    aws    = { source = "hashicorp/aws" }
    google = { source = "hashicorp/google" }
  }
}

provider "aws" {
  region                      = "eu-west-1"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

provider "google" {
  project = "example-project"
}

resource "aws_iam_policy" "admin" {
  name = "everything"
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Sid = "All", Effect = "Allow", Action = "*", Resource = "*" }]
  })
}

resource "aws_iam_role" "open" {
  name = "open-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = "sts:AssumeRole", Principal = { AWS = "arn:aws:iam::123456789012:root" } },
      { Effect = "Allow", Action = "sts:AssumeRole", Principal = "*" },
    ]
  })
}

resource "aws_iam_role" "any_repo" {
  name = "any-repo"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com" }
    }]
  })
}

resource "google_project_iam_member" "owner" {
  project = "example-project"
  role    = "roles/owner"
  member  = "allUsers"
}

resource "google_service_account" "sa" {
  account_id = "bad-account"
}

resource "google_service_account_key" "key" {
  service_account_id = google_service_account.sa.name
}
