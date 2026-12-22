variable "application" {
  description = "Application name. Part of the rendered name and the Application tag."
  type        = string

  validation {
    condition     = length(var.application) > 0
    error_message = "application must not be empty."
  }
}

variable "environment" {
  description = "Deployment environment name (for example dev, staging, prod). Lowercase letters, digits and hyphens."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.environment))
    error_message = "environment must contain only lowercase letters, digits and hyphens."
  }
}

variable "name" {
  description = "Name of this Amplify app within the application and environment. Rendered as <application>-<environment>-<name>."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{1,40}$", var.name))
    error_message = "name must be 1 to 40 lowercase letters, digits or hyphens."
  }
}

variable "branches" {
  description = "Branch names to create. Auto build is off for every branch; deployments are triggered by the caller."
  type        = set(string)

  validation {
    condition     = length(var.branches) > 0 && alltrue([for b in var.branches : can(regex("^[A-Za-z0-9._/-]{1,255}$", b))])
    error_message = "branches must be non-empty and each name must be 1 to 255 characters from A-Z, a-z, 0-9, '.', '_', '/' or '-'."
  }
}

variable "domain_associations" {
  description = <<-EOT
    Custom domains keyed by domain name. acm_certificate_arn is an ACM certificate in us-east-1 for CloudFront;
    null uses an Amplify managed certificate. sub_domains maps a prefix key to a branch in var.branches.
    wait_for_verification blocks apply until DNS validation completes.
  EOT
  type = map(object({
    acm_certificate_arn   = optional(string)
    wait_for_verification = optional(bool, true)
    sub_domains = optional(map(object({
      branch_name = string
      prefix      = string
    })), {})
  }))
  default = {}

  validation {
    condition     = alltrue([for d in values(var.domain_associations) : d.acm_certificate_arn == null ? true : can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]+$", d.acm_certificate_arn))])
    error_message = "acm_certificate_arn must be an ACM certificate ARN or null."
  }

  validation {
    condition     = alltrue([for d in values(var.domain_associations) : alltrue([for s in values(d.sub_domains) : contains(var.branches, s.branch_name)])])
    error_message = "every sub_domains branch_name must be one of var.branches."
  }
}

variable "custom_rules" {
  description = "Rewrite and redirect rules, applied in order. status is a provider value such as 200, 301, 302, 404 or 404-200."
  type = list(object({
    source    = string
    target    = string
    status    = optional(string)
    condition = optional(string)
  }))
  default = []
}

variable "custom_headers" {
  description = "Custom response headers as an Amplify YAML document. Null sets none."
  type        = string
  default     = null
  nullable    = true
}

variable "tags" {
  description = "Additional tags. Mandatory tags (Application, Environment, Name, ManagedBy) are applied last and cannot be overridden."
  type        = map(string)
  default     = {}
}
