variable "application" {
  description = "Application name. First part of the rendered name <application>-<environment>-<name>, which names the domain. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: letters, digits, hyphens and underscores."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Name part of the rendered name. Letters, digits, hyphens and underscores. The rendered name is at most 64 characters, the DataZone domain name limit."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: letters, digits, hyphens and underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 64
    error_message = "The rendered name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 64. Shorten application or name."
  }
}

variable "description" {
  description = "Domain description shown in the portal and the console. At most 200 characters."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = length(var.description) <= 200
    error_message = "description has ${length(var.description)} characters. Allowed: at most 200."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the domain. At most 46. Provider default_tags count against the same 50-tag AWS limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the domain's data. Required. Create the key with security/kms at the root of your stack and pass its arn. Aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted. Got \"${var.kms_key_arn}\"."
  }
}

variable "domain_execution_role_arn" {
  description = "ARN of the IAM role that the domain uses to manage its resources (DataZone domain execution role). Required. Created by the caller, with a trust policy for datazone.amazonaws.com."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.domain_execution_role_arn))
    error_message = "domain_execution_role_arn must be an IAM role ARN. Got \"${var.domain_execution_role_arn}\"."
  }
}

variable "service_role_arn" {
  description = "ARN of the IAM service role that DataZone assumes for its own service calls. Optional; null lets the service use its default. Created by the caller, with a trust policy for datazone.amazonaws.com."
  type        = string
  default     = null

  validation {
    condition     = var.service_role_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", coalesce(var.service_role_arn, "null")))
    error_message = "service_role_arn is \"${coalesce(var.service_role_arn, "null")}\". Allowed: null or an IAM role ARN."
  }
}

variable "user_assignment" {
  description = "How users get into projects. MANUAL (default): an administrator adds each user to a project. AUTOMATIC: users are assigned on first sign-in. Sign-in is IAM Identity Center only, and the account's Identity Center instance must already be enabled in this Region."
  type        = string
  default     = "MANUAL"
  nullable    = false

  validation {
    condition     = contains(["MANUAL", "AUTOMATIC"], var.user_assignment)
    error_message = "user_assignment is \"${var.user_assignment}\". Allowed: MANUAL or AUTOMATIC."
  }
}
