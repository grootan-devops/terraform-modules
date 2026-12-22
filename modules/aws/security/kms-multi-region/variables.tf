variable "application" {
  description = "Application name. Part of the alias alias/<application>-<environment>-<name> and of the replica's Name tag. Lowercase letters, digits and hyphens."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: lowercase letters, digits and hyphens."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Key name part. The replica alias is alias/<application>-<environment>-<name>. Letters, digits, hyphens and underscores (with / allowed by KMS). Validated, not truncated."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: letters, digits, hyphens and underscores."
  }

  validation {
    condition = (
      can(regex("^alias/[a-zA-Z0-9/_-]+$", "alias/${var.application}-${var.environment}-${var.name}")) &&
      length("alias/${var.application}-${var.environment}-${var.name}") <= 256
    )
    error_message = "The rendered alias alias/${var.application}-${var.environment}-${var.name} must be 1-256 characters, use letters, digits, / _ and -."
  }
}

variable "primary_key_arn" {
  description = "ARN of the existing multi-Region primary key (key ID prefix mrk-), created with security/kms in the primary Region. Required. This module never creates a primary key."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/mrk-[0-9a-f]{32}$", var.primary_key_arn))
    error_message = "primary_key_arn must be the ARN of a multi-Region primary key (arn:<partition>:kms:<region>:<account>:key/mrk-<32 hex>). Got \"${var.primary_key_arn}\"."
  }
}

variable "deletion_window_in_days" {
  description = "Waiting period before the replica key is deleted, 7 to 30 days."
  type        = number
  default     = 30
  nullable    = false

  validation {
    condition     = var.deletion_window_in_days >= 7 && var.deletion_window_in_days <= 30 && floor(var.deletion_window_in_days) == var.deletion_window_in_days
    error_message = "deletion_window_in_days is ${var.deletion_window_in_days}. Allowed: a whole number from 7 to 30."
  }
}

variable "description" {
  description = "Description of the replica key, visible in CloudTrail. No secrets. At most 8192 characters. Null renders \"Replica of <primary_key_arn>\"."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) <= 8192
    error_message = "description is at most 8192 characters."
  }
}

variable "policy" {
  description = "Key policy JSON for the replica key. Null uses the provider default (the account root can delegate with IAM). A replica has its own policy; it does not inherit the primary's. Must be valid JSON."
  type        = string
  default     = null

  validation {
    condition     = var.policy == null ? true : can(jsondecode(var.policy))
    error_message = "policy must be valid JSON or null."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the replica key. At most 46. No aws: keys."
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
