terraform {
  required_version = ">= 1.7"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.0, < 8.0"
    }
  }
}

variable "project_id" {
  type    = string
  default = "example-project"
}

variable "region" {
  type    = string
  default = "europe-west1"
}

provider "google" {
  project = var.project_id
  region  = var.region
}

module "ci_deployer" {
  source = "../../modules/gcp/service-account"

  project_id   = var.project_id
  account_id   = "ci-deployer"
  display_name = "CI deployer"

  role_bindings = [
    {
      role = "roles/storage.objectAdmin"
      condition = {
        title      = "artifacts-bucket-only"
        expression = "resource.name.startsWith('projects/_/buckets/example-artifacts/')"
      }
    },
    { role = "roles/artifactregistry.writer" },
  ]
}

module "github_federation" {
  source = "../../modules/gcp/workload-identity-github"

  project_id           = var.project_id
  github_owner         = "example-org"
  allowed_repositories = ["example-org/example-app"]
  allowed_refs         = ["refs/heads/main"]
  service_account_id   = module.ci_deployer.id
}

output "workload_identity_provider" {
  value = module.github_federation.provider_name
}

output "service_account_email" {
  value = module.ci_deployer.email
}
