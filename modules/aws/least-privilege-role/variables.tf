variable "name" {
  description = "Name of the IAM role and its policy."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", var.name))
    error_message = "name must be 1-64 characters from [A-Za-z0-9+=,.@_-]."
  }
}

variable "description" {
  description = "Role description."
  type        = string
  default     = "Managed by iam-as-code."
}

variable "trusted_principals" {
  description = <<-EOT
    Who may assume the role. `aws` takes specific role or user ARNs (never account
    roots or bare account IDs); `services` takes service principals such as
    "lambda.amazonaws.com".
  EOT
  type = object({
    aws      = optional(list(string), [])
    services = optional(list(string), [])
  })
  default = {}

  validation {
    condition = alltrue([
      for p in concat(var.trusted_principals.aws, var.trusted_principals.services) : !strcontains(p, "*")
    ])
    error_message = "trusted_principals must not contain wildcards."
  }

  validation {
    condition = alltrue([
      for p in var.trusted_principals.aws : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[A-Za-z0-9+=,.@_/-]+$", p))
    ])
    error_message = "trusted_principals.aws entries must be role or user ARNs; account roots and bare account IDs are refused."
  }

  validation {
    condition = alltrue([
      for p in var.trusted_principals.services : can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.amazonaws\\.com(\\.cn)?$", p))
    ])
    error_message = "trusted_principals.services entries must look like <service>.amazonaws.com."
  }
}

variable "github_oidc" {
  description = <<-EOT
    Trust GitHub Actions through an existing OIDC provider. `subjects` are exact
    `sub` claims, for example "repo:acme/app:ref:refs/heads/main" or
    "repo:acme/app:environment:prod". Wildcards are refused.
  EOT
  type = object({
    provider_arn = string
    subjects     = list(string)
  })
  default = null

  validation {
    condition = var.github_oidc == null ? true : can(
      regex("^arn:aws[a-z-]*:iam::[0-9]{12}:oidc-provider/token\\.actions\\.githubusercontent\\.com$", var.github_oidc.provider_arn)
    )
    error_message = "github_oidc.provider_arn must be the ARN of the token.actions.githubusercontent.com OIDC provider."
  }

  validation {
    condition = var.github_oidc == null ? true : (
      length(var.github_oidc.subjects) > 0 && alltrue([
        for s in var.github_oidc.subjects :
        can(regex("^repo:[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+:(ref:refs/(heads|tags)/[^*]+|environment:[^*]+|pull_request)$", s))
      ])
    )
    error_message = "github_oidc.subjects must be a non-empty list of exact repo:<owner>/<repo>:(ref:refs/heads/<b>|ref:refs/tags/<t>|environment:<e>|pull_request) claims with no wildcards."
  }
}

variable "require_mfa" {
  description = "Require MFA on the session of any AWS principal assuming the role."
  type        = bool
  default     = false
}

variable "external_id" {
  description = "Optional sts:ExternalId required from AWS principals (confused-deputy protection)."
  type        = string
  default     = null
}

variable "statements" {
  description = <<-EOT
    Allow statements for the role. Actions must be fully qualified (service:Action)
    with no wildcards; resources must not be a bare "*". `condition` uses the native
    IAM shape: { StringEquals = { "aws:RequestedRegion" = ["eu-west-1"] } }.
  EOT
  type = list(object({
    sid       = string
    actions   = list(string)
    resources = list(string)
    condition = optional(map(map(list(string))), {})
  }))

  validation {
    condition     = length(var.statements) > 0
    error_message = "statements must contain at least one statement."
  }

  validation {
    condition = alltrue([
      for s in var.statements : length(s.actions) > 0 && alltrue([
        for a in s.actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9]+$", a))
      ])
    ])
    error_message = "Every action must be fully qualified (service:Action) with no wildcards. Enumerate the actions the role needs."
  }

  validation {
    condition = alltrue([
      for s in var.statements : length(s.resources) > 0 && alltrue([
        for r in s.resources : r != "*" && !can(regex("^arn:[^:]*:[^:]*:[^:]*:[^:]*:\\*$", r))
      ])
    ])
    error_message = "Resources must be scoped; a bare \"*\" or arn:...:* is refused."
  }

  validation {
    condition     = alltrue([for s in var.statements : can(regex("^[A-Za-z0-9]+$", s.sid))])
    error_message = "Each sid must be alphanumeric."
  }
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary policy ARN attached to the role."
  type        = string
  default     = null
}

variable "max_session_duration" {
  description = "Maximum session duration in seconds."
  type        = number
  default     = 3600

  validation {
    condition     = var.max_session_duration >= 3600 && var.max_session_duration <= 43200
    error_message = "max_session_duration must be between 3600 and 43200 seconds."
  }
}

variable "tags" {
  description = "Tags applied to the role and policy."
  type        = map(string)
  default     = {}
}
