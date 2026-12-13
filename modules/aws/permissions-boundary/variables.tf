variable "name" {
  description = "Name of the boundary policy."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,128}$", var.name))
    error_message = "name must be 1-128 characters from [A-Za-z0-9+=,.@_-]."
  }
}

variable "allowed_actions" {
  description = "Ceiling of actions any role under this boundary may ever be granted. Fully qualified, no wildcards."
  type        = list(string)

  validation {
    condition     = length(var.allowed_actions) > 0 && alltrue([for a in var.allowed_actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9]+$", a))])
    error_message = "allowed_actions must be a non-empty list of fully qualified actions with no wildcards."
  }
}

variable "allowed_resources" {
  description = "Resource ARN patterns the boundary permits. A bare \"*\" is refused."
  type        = list(string)

  validation {
    condition     = length(var.allowed_resources) > 0 && alltrue([for r in var.allowed_resources : r != "*" && !can(regex("^arn:[^:]*:[^:]*:[^:]*:[^:]*:\\*$", r))])
    error_message = "allowed_resources must be scoped ARNs; a bare \"*\" is refused."
  }
}

variable "allowed_regions" {
  description = "If set, deny every regional API call outside these regions (global services are exempt)."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Tags applied to the policy."
  type        = map(string)
  default     = {}
}
