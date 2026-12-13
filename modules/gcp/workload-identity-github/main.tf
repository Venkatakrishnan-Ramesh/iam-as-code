locals {
  repo_condition = "assertion.repository in [${join(", ", [for r in var.allowed_repositories : "'${r}'"])}]"
  ref_condition  = length(var.allowed_refs) == 0 ? "" : " && assertion.ref in [${join(", ", [for r in var.allowed_refs : "'${r}'"])}]"
  # Owner check first so a spoofed repo name in another org can never match.
  attribute_condition = "assertion.repository_owner == '${var.github_owner}' && ${local.repo_condition}${local.ref_condition}"
}

resource "google_iam_workload_identity_pool" "this" {
  project                   = var.project_id
  workload_identity_pool_id = var.pool_id
  display_name              = var.pool_id
  description               = "GitHub Actions federation managed by iam-as-code."

  lifecycle {
    precondition {
      condition     = alltrue([for r in var.allowed_repositories : startswith(r, "${var.github_owner}/")])
      error_message = "Every allowed repository must belong to github_owner."
    }
  }
}

resource "google_iam_workload_identity_pool_provider" "github" {
  # checkov:skip=CKV_GCP_125: the check only recognises a single `assertion.sub == '...'`. This module pins
  # repository_owner AND an exact `repository in [...]` list (plus optional refs); wildcards are rejected by
  # variable validation and asserted in tests/wif.tftest.hcl.
  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.this.workload_identity_pool_id
  workload_identity_pool_provider_id = var.provider_id
  display_name                       = var.provider_id

  attribute_mapping = {
    "google.subject"             = "assertion.sub"
    "attribute.repository"       = "assertion.repository"
    "attribute.repository_owner" = "assertion.repository_owner"
    "attribute.ref"              = "assertion.ref"
  }

  attribute_condition = local.attribute_condition

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account_iam_member" "workload_identity_user" {
  for_each = toset(var.allowed_repositories)

  service_account_id = var.service_account_id
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.this.name}/attribute.repository/${each.value}"
}
