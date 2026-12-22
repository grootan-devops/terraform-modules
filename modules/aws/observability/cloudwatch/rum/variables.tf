variable "application" {
  description = "Application label, part of the rendered name application-environment-name and the Application tag. Non-empty; letters, digits and _ + = . @ - only."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ + = . @ -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Component name, part of the rendered name application-environment-name (the monitor name). Non-empty; letters, digits and _ + = . @ - only. The rendered name is at most 255 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.name)) && length(var.application) + length(var.environment) + length(var.name) + 2 <= 255
    error_message = "name must be non-empty, contain only letters, digits and _ + = . @ -, and keep the rendered name at most 255 characters. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Additional tags. At most 46 entries. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries. Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case."
  }
}

variable "domain" {
  description = "Web domain the app monitor covers, for example shop.example.com (no scheme, no path). Lowercase letters, digits, hyphens and dots."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,63}$", var.domain))
    error_message = "domain must be a host name such as shop.example.com, with no scheme or path. Got \"${var.domain}\"."
  }
}

variable "identity_pool_arn" {
  description = "Cognito identity pool ARN (arn:<partition>:cognito-identity:<region>:<account>:identitypool/<region>:<uuid>) that issues guest credentials for RUM. Required. The module passes the pool ID (region:uuid) to the provider. No default pool is created."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:cognito-identity:[a-z0-9-]+:[0-9]{12}:identitypool/[a-z0-9-]+:[0-9a-f-]{36}$", var.identity_pool_arn))
    error_message = "identity_pool_arn must be a Cognito identity pool ARN (identitypool/<region>:<uuid>). Got \"${var.identity_pool_arn}\"."
  }
}

variable "guest_role_arn" {
  description = "Optional IAM role ARN that unauthenticated users assume through the identity pool. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.guest_role_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.guest_role_arn))
    error_message = "guest_role_arn must be an IAM role ARN when set."
  }
}

variable "session_sample_rate" {
  description = "Fraction of user sessions recorded, 0 to 1."
  type        = number
  default     = 0.1

  validation {
    condition     = var.session_sample_rate >= 0 && var.session_sample_rate <= 1
    error_message = "session_sample_rate must be between 0 and 1. Got ${var.session_sample_rate}."
  }
}

variable "telemetries" {
  description = "Telemetry types to collect: any of errors, performance, http."
  type        = set(string)
  default     = ["errors", "performance"]
  nullable    = false

  validation {
    condition     = length(setsubtract(var.telemetries, ["errors", "performance", "http"])) == 0
    error_message = "telemetries may contain only errors, performance and http. Invalid: ${join(", ", setsubtract(var.telemetries, ["errors", "performance", "http"]))}."
  }
}

variable "enable_xray" {
  description = "Trace RUM requests with AWS X-Ray."
  type        = bool
  default     = false
  nullable    = false
}

variable "cw_log_enabled" {
  description = "Send RUM events to CloudWatch Logs (the RUM-managed log group)."
  type        = bool
  default     = true
  nullable    = false
}

variable "allow_cookies" {
  description = "Allow RUM to set cookies for session tracking."
  type        = bool
  default     = true
  nullable    = false
}

variable "included_pages" {
  description = "URL patterns to monitor. Empty list monitors all pages on the domain."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "excluded_pages" {
  description = "URL patterns to exclude from monitoring."
  type        = list(string)
  default     = []
  nullable    = false
}
