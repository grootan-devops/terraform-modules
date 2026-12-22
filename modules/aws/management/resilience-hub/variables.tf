variable "application" {
  description = "Application name. First part of the policy name <application>-<environment>-<key> and the Application tag. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, hyphens or underscores."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. Part of the policy name."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "policies" {
  description = "Resiliency policies keyed by name part. Each value: tier (MissionCritical, Critical, Important, CoreServices, NonCritical or NotApplicable), description, data_location_constraint (AnyLocation, SameContinent or SameCountry), az, hardware and software (each with rpo and rto), and optional region (rpo and rto). RPO and RTO are Go durations such as 1h, 30m, 1h30m or 90s."
  type = map(object({
    tier                     = string
    description              = optional(string)
    data_location_constraint = optional(string)
    az                       = object({ rpo = string, rto = string })
    hardware                 = object({ rpo = string, rto = string })
    software                 = object({ rpo = string, rto = string })
    region                   = optional(object({ rpo = optional(string), rto = optional(string) }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, policy in var.policies : contains(["MissionCritical", "Critical", "Important", "CoreServices", "NonCritical", "NotApplicable"], policy.tier)])
    error_message = "A policy tier is not allowed. Allowed: MissionCritical, Critical, Important, CoreServices, NonCritical, NotApplicable."
  }

  validation {
    condition = alltrue([for key, policy in var.policies : alltrue([
      for duration in [policy.az.rpo, policy.az.rto, policy.hardware.rpo, policy.hardware.rto, policy.software.rpo, policy.software.rto] :
      duration != "" && can(regex("^(?:[0-9]+h)?(?:[0-9]+m)?(?:[0-9]+s)?$", duration))
    ])])
    error_message = "RPO and RTO must be Go durations such as 1h, 30m, 1h30m or 90s. Check az, hardware and software values."
  }

  validation {
    condition = alltrue([for key, policy in var.policies : policy.region == null ? true : alltrue([
      for duration in [coalesce(policy.region.rpo, "1h"), coalesce(policy.region.rto, "1h")] :
      can(regex("^(?:[0-9]+h)?(?:[0-9]+m)?(?:[0-9]+s)?$", duration)) && duration != ""
    ])])
    error_message = "region rpo and rto, when set, must be Go durations such as 1h, 30m or 90s."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy.data_location_constraint == null || contains(["AnyLocation", "SameContinent", "SameCountry"], coalesce(policy.data_location_constraint, "null"))])
    error_message = "data_location_constraint must be null, AnyLocation, SameContinent or SameCountry."
  }

  validation {
    condition     = alltrue([for key in keys(var.policies) : can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{0,39}$", key))])
    error_message = "policies keys must start with a letter or digit, then letters, digits, hyphens or underscores, at most 40 characters."
  }
}

variable "tags" {
  description = "Caller tags merged under the governance tags on every policy. At most 46. Provider default_tags count against the same 50-tag AWS limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}
