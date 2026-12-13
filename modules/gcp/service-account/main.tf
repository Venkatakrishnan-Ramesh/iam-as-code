# No google_service_account_key resource exists in this module on purpose:
# long-lived keys are the credential this repo exists to avoid. Use
# `impersonators` for humans and workload-identity-github for CI.
resource "google_service_account" "this" {
  project      = var.project_id
  account_id   = var.account_id
  display_name = coalesce(var.display_name, var.account_id)
  description  = var.description
}

resource "google_project_iam_member" "this" {
  for_each = { for b in var.role_bindings : "${b.role}|${try(b.condition.title, "")}" => b }

  project = var.project_id
  role    = each.value.role
  member  = "serviceAccount:${google_service_account.this.email}"

  dynamic "condition" {
    for_each = each.value.condition == null ? [] : [each.value.condition]
    content {
      title       = condition.value.title
      description = condition.value.description
      expression  = condition.value.expression
    }
  }
}

resource "google_service_account_iam_member" "impersonation" {
  for_each = toset(var.impersonators)

  service_account_id = google_service_account.this.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = each.value
}
