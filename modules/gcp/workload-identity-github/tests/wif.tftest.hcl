mock_provider "google" {}

variables {
  project_id         = "example-project"
  github_owner       = "example-org"
  service_account_id = "projects/example-project/serviceAccounts/ci-deployer@example-project.iam.gserviceaccount.com"
}

run "provider_is_pinned_to_owner_and_repo" {
  command = plan

  variables {
    allowed_repositories = ["example-org/app"]
  }

  assert {
    condition = (
      google_iam_workload_identity_pool_provider.github.attribute_condition
      == "assertion.repository_owner == 'example-org' && assertion.repository in ['example-org/app']"
    )
    error_message = "attribute_condition must pin owner and repository"
  }

  assert {
    condition     = one(google_iam_workload_identity_pool_provider.github.oidc).issuer_uri == "https://token.actions.githubusercontent.com"
    error_message = "issuer must be GitHub's token endpoint"
  }
}

run "refs_are_added_to_the_condition" {
  command = plan

  variables {
    allowed_repositories = ["example-org/app"]
    allowed_refs         = ["refs/heads/main"]
  }

  assert {
    condition     = endswith(google_iam_workload_identity_pool_provider.github.attribute_condition, "&& assertion.ref in ['refs/heads/main']")
    error_message = "ref restriction missing from condition"
  }
}

# member embeds the pool's computed name, which is unknown at plan time, so this
# run applies against the mock provider (no cloud account involved).
run "binding_is_per_repository_workload_identity_user" {
  command = apply

  variables {
    allowed_repositories = ["example-org/app", "example-org/infra"]
  }

  assert {
    condition     = length(google_service_account_iam_member.workload_identity_user) == 2
    error_message = "one binding per repository expected"
  }

  assert {
    condition = alltrue([
      for k, b in google_service_account_iam_member.workload_identity_user :
      b.role == "roles/iam.workloadIdentityUser" && endswith(b.member, "/attribute.repository/${k}")
    ])
    error_message = "each binding must be workloadIdentityUser scoped to its own repository"
  }
}

run "rejects_wildcard_repository" {
  command = plan

  variables {
    allowed_repositories = ["example-org/*"]
  }

  expect_failures = [var.allowed_repositories]
}

run "rejects_empty_repository_list" {
  command = plan

  variables {
    allowed_repositories = []
  }

  expect_failures = [var.allowed_repositories]
}

run "rejects_repository_from_another_owner" {
  command = plan

  variables {
    allowed_repositories = ["someone-else/app"]
  }

  expect_failures = [google_iam_workload_identity_pool.this]
}

run "rejects_wildcard_ref" {
  command = plan

  variables {
    allowed_repositories = ["example-org/app"]
    allowed_refs         = ["refs/heads/*"]
  }

  expect_failures = [var.allowed_refs]
}
