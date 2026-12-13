variable "project_id" {
  description = "Project that owns the service account."
  type        = string
}

variable "account_id" {
  description = "Service account ID (6-30 chars, lowercase letters, digits, hyphens)."
  type        = string

  validation {
    condition     = can(regex("^[a-z]([-a-z0-9]{4,28})[a-z0-9]$", var.account_id))
    error_message = "account_id must be 6-30 characters, start with a letter and end with a letter or digit."
  }
}

variable "display_name" {
  description = "Display name."
  type        = string
  default     = null
}

variable "description" {
  description = "Description."
  type        = string
  default     = "Managed by iam-as-code."
}

variable "role_bindings" {
  description = <<-EOT
    Project-level roles granted to the service account. Primitive roles and roles
    that allow privilege escalation are refused. `condition` adds an IAM Condition
    (CEL expression) so the grant can be time- or resource-scoped.
  EOT
  type = list(object({
    role = string
    condition = optional(object({
      title       = string
      description = optional(string)
      expression  = string
    }))
  }))
  default = []

  validation {
    condition = alltrue([
      for b in var.role_bindings :
      can(regex("^(roles/[A-Za-z0-9._]+|projects/[a-z][-a-z0-9:.]+/roles/[A-Za-z0-9_.]+|organizations/[0-9]+/roles/[A-Za-z0-9_.]+)$", b.role))
    ])
    error_message = "Each role must be a predefined (roles/...) or custom role name."
  }

  validation {
    condition = alltrue([
      for b in var.role_bindings : !contains([
        "roles/owner",
        "roles/editor",
        "roles/viewer",
        "roles/iam.securityAdmin",
        "roles/iam.serviceAccountAdmin",
        "roles/iam.serviceAccountKeyAdmin",
        "roles/iam.serviceAccountTokenCreator",
        "roles/iam.serviceAccountUser",
        "roles/iam.workloadIdentityPoolAdmin",
        "roles/resourcemanager.projectIamAdmin",
      ], b.role)
    ])
    error_message = "Primitive roles and roles that allow privilege escalation (owner, editor, viewer, *.securityAdmin, *.serviceAccountAdmin, *.serviceAccountKeyAdmin, serviceAccountTokenCreator, serviceAccountUser, projectIamAdmin) are refused. Grant a narrower role."
  }
}

variable "impersonators" {
  description = "Members allowed to impersonate this service account (roles/iam.serviceAccountTokenCreator on it only). Use instead of keys."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for m in var.impersonators : can(regex("^(user|group|serviceAccount):[^*]+$", m))])
    error_message = "impersonators must be user:, group: or serviceAccount: members with no wildcards; allUsers, allAuthenticatedUsers and domain: are refused."
  }
}
