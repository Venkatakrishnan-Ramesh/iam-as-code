mock_provider "google" {}

variables {
  project_id = "example-project"
  account_id = "report-reader"
}

run "grants_only_requested_roles_to_the_account" {
  command = plan

  variables {
    role_bindings = [{ role = "roles/storage.objectViewer" }]
  }

  assert {
    condition     = length(google_project_iam_member.this) == 1
    error_message = "exactly one project binding expected"
  }

  assert {
    condition     = google_project_iam_member.this["roles/storage.objectViewer|"].role == "roles/storage.objectViewer"
    error_message = "role mismatch"
  }

  assert {
    condition     = startswith(google_project_iam_member.this["roles/storage.objectViewer|"].member, "serviceAccount:")
    error_message = "binding must target the service account only"
  }
}

run "conditional_binding_carries_the_condition" {
  command = plan

  variables {
    role_bindings = [{
      role      = "roles/storage.objectViewer"
      condition = { title = "reports-only", expression = "resource.name.startsWith('projects/_/buckets/example-reports/')" }
    }]
  }

  assert {
    condition     = one(google_project_iam_member.this["roles/storage.objectViewer|reports-only"].condition).title == "reports-only"
    error_message = "IAM condition must be set"
  }
}

run "impersonation_is_token_creator_on_the_account_only" {
  command = plan

  variables {
    impersonators = ["user:dev@example.com"]
  }

  assert {
    condition     = google_service_account_iam_member.impersonation["user:dev@example.com"].role == "roles/iam.serviceAccountTokenCreator"
    error_message = "impersonation must use serviceAccountTokenCreator"
  }

  assert {
    condition     = length(google_project_iam_member.this) == 0
    error_message = "impersonation must not create a project-level grant"
  }
}

run "rejects_owner" {
  command = plan

  variables {
    role_bindings = [{ role = "roles/owner" }]
  }

  expect_failures = [var.role_bindings]
}

run "rejects_editor" {
  command = plan

  variables {
    role_bindings = [{ role = "roles/editor" }]
  }

  expect_failures = [var.role_bindings]
}

run "rejects_escalation_role" {
  command = plan

  variables {
    role_bindings = [{ role = "roles/iam.serviceAccountTokenCreator" }]
  }

  expect_failures = [var.role_bindings]
}

run "rejects_public_impersonator" {
  command = plan

  variables {
    impersonators = ["allUsers"]
  }

  expect_failures = [var.impersonators]
}

run "rejects_short_account_id" {
  command = plan

  variables {
    account_id = "ci"
  }

  expect_failures = [var.account_id]
}
