variable "application" {
  description = "First part of the default account alias <application>-<environment>-<name>. These settings take no tags."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ + = . @ -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. Second part of the default account alias. No other setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the default account alias."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ + = . @ -. Got \"${var.name}\"."
  }
}

variable "account_alias" {
  description = "Account alias, the readable name in the sign-in URL https://<alias>.signin.aws.amazon.com/console. enabled creates it; name replaces the default <application>-<environment>-<name>. It must be unique across all of AWS."
  type = object({
    enabled = optional(bool, false)
    name    = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.account_alias.name == null || var.account_alias.enabled
    error_message = "account_alias.name is \"${coalesce(var.account_alias.name, "null")}\" but account_alias.enabled is false, so no alias would be created."
  }

  validation {
    condition     = !var.account_alias.enabled || can(regex("^[a-z0-9](-?[a-z0-9])*$", coalesce(var.account_alias.name, "${var.application}-${var.environment}-${var.name}"))) && !can(regex("^[0-9]{12}$", coalesce(var.account_alias.name, "x"))) && length(coalesce(var.account_alias.name, "${var.application}-${var.environment}-${var.name}")) >= 3 && length(coalesce(var.account_alias.name, "${var.application}-${var.environment}-${var.name}")) <= 63
    error_message = "The account alias must be 3 to 63 lowercase letters, digits and single hyphens, must not start or end with a hyphen, and must not be a 12-digit number. Got \"${coalesce(var.account_alias.name, "${var.application}-${var.environment}-${var.name}")}\"."
  }
}

variable "password_policy" {
  description = "Rules for the console passwords of IAM users. It replaces the policy the account has now. enabled = false leaves the policy to AWS or another tool. max_age_days = null means passwords do not expire."
  type = object({
    enabled                  = optional(bool, true)
    minimum_length           = optional(number, 14)
    require_lowercase        = optional(bool, true)
    require_uppercase        = optional(bool, true)
    require_numbers          = optional(bool, true)
    require_symbols          = optional(bool, true)
    reuse_prevention         = optional(number, 24)
    max_age_days             = optional(number, null)
    admin_reset_when_expired = optional(bool, false)
    users_can_change         = optional(bool, true)
  })
  default  = {}
  nullable = false

  validation {
    condition     = floor(var.password_policy.minimum_length) == var.password_policy.minimum_length && var.password_policy.minimum_length >= 6 && var.password_policy.minimum_length <= 128
    error_message = "password_policy.minimum_length must be a whole number from 6 to 128. Got ${var.password_policy.minimum_length}."
  }

  validation {
    condition     = floor(var.password_policy.reuse_prevention) == var.password_policy.reuse_prevention && var.password_policy.reuse_prevention >= 0 && var.password_policy.reuse_prevention <= 24
    error_message = "password_policy.reuse_prevention must be a whole number from 0 (off) to 24. Got ${var.password_policy.reuse_prevention}."
  }

  validation {
    condition     = var.password_policy.max_age_days == null ? true : floor(var.password_policy.max_age_days) == var.password_policy.max_age_days && var.password_policy.max_age_days >= 1 && var.password_policy.max_age_days <= 1095
    error_message = "password_policy.max_age_days must be null or a whole number from 1 to 1095. Got ${coalesce(var.password_policy.max_age_days, 0)}."
  }

  validation {
    condition     = !var.password_policy.admin_reset_when_expired || var.password_policy.max_age_days != null
    error_message = "password_policy.admin_reset_when_expired = true needs max_age_days, because without it passwords never expire."
  }
}

variable "sts_token_version" {
  description = "Token version of the global STS endpoint: v1Token works only in Regions that are on by default, v2Token in all. Null leaves the account as it is. Setting it back to null changes nothing in AWS."
  type        = string
  default     = null

  validation {
    condition     = var.sts_token_version == null || contains(["v1Token", "v2Token"], coalesce(var.sts_token_version, "null"))
    error_message = "sts_token_version must be null, v1Token or v2Token. Got \"${coalesce(var.sts_token_version, "null")}\"."
  }
}

variable "outbound_federation_enabled" {
  description = "Let roles in this account request signed tokens (sts:GetWebIdentityToken) to sign in to services outside AWS. Turning it off and on again changes the signing keys."
  type        = bool
  default     = false
  nullable    = false
}

variable "organization_features" {
  description = "Central root access for every member account: RootCredentialsManagement deletes and recovers their root credentials, RootSessions runs root-only tasks in them. Only for the management account of the organization. Empty leaves it off."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(setsubtract(var.organization_features, ["RootCredentialsManagement", "RootSessions"])) == 0
    error_message = "organization_features takes RootCredentialsManagement and RootSessions. Got: ${join(", ", [for feature in var.organization_features : coalesce(feature, "null")])}."
  }
}
