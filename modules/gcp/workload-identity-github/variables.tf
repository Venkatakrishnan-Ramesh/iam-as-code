variable "project_id" {
  description = "Project that hosts the workload identity pool."
  type        = string
}

variable "pool_id" {
  description = "Workload identity pool ID."
  type        = string
  default     = "github-actions"

  validation {
    condition     = can(regex("^[a-z][-a-z0-9]{2,30}[a-z0-9]$", var.pool_id))
    error_message = "pool_id must be 4-32 lowercase letters, digits or hyphens."
  }
}

variable "provider_id" {
  description = "Workload identity pool provider ID."
  type        = string
  default     = "github"
}

variable "github_owner" {
  description = "GitHub organisation or user that owns every allowed repository."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9-]{1,39}$", var.github_owner))
    error_message = "github_owner must be a GitHub user or organisation name."
  }
}

variable "allowed_repositories" {
  description = "Repositories (owner/name) allowed to impersonate the service account. No wildcards."
  type        = list(string)

  validation {
    condition = length(var.allowed_repositories) > 0 && alltrue([
      for r in var.allowed_repositories : can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9_.-]+$", r))
    ])
    error_message = "allowed_repositories must be a non-empty list of exact owner/name values with no wildcards."
  }
}

variable "allowed_refs" {
  description = "If set, only workflows running on these refs (for example refs/heads/main) are accepted."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for r in var.allowed_refs : can(regex("^refs/(heads|tags)/[^*]+$", r))])
    error_message = "allowed_refs must be exact refs/heads/<branch> or refs/tags/<tag> values."
  }
}

variable "service_account_id" {
  description = "Fully qualified service account name (projects/<p>/serviceAccounts/<email>), as output by the service-account module."
  type        = string
}
