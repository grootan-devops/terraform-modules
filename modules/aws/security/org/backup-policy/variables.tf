variable "application" {
  description = "Application name. First part of the policy name <application>-<environment>-<name> and the Application tag. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, hyphens or underscores."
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
  description = "Policy name part. The policy is named <application>-<environment>-<name>. Letters, digits, hyphens and underscores. Validated, not truncated: the rendered name is at most 128 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 128
    error_message = "The rendered policy name has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 128. Shorten application or name."
  }
}

variable "description" {
  description = "Policy description. Null for none. At most 512 characters."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) <= 512
    error_message = "description must be at most 512 characters."
  }
}

variable "tags" {
  description = "Caller tags merged under the four governance tags (Application, Environment, Name, ManagedBy), which always win. At most 46 distinct keys counting the governance tags. Keys must not start with aws:."
  type        = map(string)
  default     = {}

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} distinct keys with the 4 governance tags. Allowed: at most 46."
  }

  validation {
    condition     = alltrue([for k in keys(var.tags) : !startswith(lower(k), "aws:")])
    error_message = "tags keys must not start with aws: (reserved by AWS)."
  }
}

variable "targets" {
  description = "Attachment targets, keyed by a stable name. Each value is a root ID (r-...), an OU ID (ou-...) or a 12-digit account ID. Empty means the policy is created but not attached."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.targets) : can(regex("^[A-Za-z0-9_-]+$", k))])
    error_message = "targets keys must be letters, digits, hyphens or underscores."
  }

  validation {
    condition     = alltrue([for v in values(var.targets) : can(regex("^(r-[0-9a-z]{4,32}|ou-[0-9a-z]{4,32}-[a-z0-9]{8,32}|[0-9]{12})$", v))])
    error_message = "Each target must be a root ID (r-xxxx), an OU ID (ou-xxxx-xxxxxxxx) or a 12-digit account ID."
  }
}

variable "plans" {
  description = <<-EOT
    Backup plans, keyed by plan name. Each plan sets regions (required), backup_role_name (default
    AWSBackupDefaultServiceRole, used through the $account placeholder), rules keyed by rule name,
    and tag_selections keyed by selection name. Each plan needs at least one rule and one selection.
    Rule fields: schedule_expression (cron(...) or rate(...)), target_vault_name (an existing vault in
    each member account; default Default), start_window_minutes (at least 60, default 60),
    completion_window_minutes (at least start plus 60, default 180), delete_after_days (default 35),
    move_to_cold_storage_after_days (null for none; at least 90; delete_after_days must be at least
    the cold transition plus 90). The module creates no vault and no backup role.
  EOT
  type = map(object({
    regions          = list(string)
    backup_role_name = optional(string, "AWSBackupDefaultServiceRole")
    rules = map(object({
      schedule_expression             = string
      target_vault_name               = optional(string, "Default")
      start_window_minutes            = optional(number, 60)
      completion_window_minutes       = optional(number, 180)
      delete_after_days               = optional(number, 35)
      move_to_cold_storage_after_days = optional(number, null)
    }))
    tag_selections = map(object({
      tag_key    = string
      tag_values = list(string)
    }))
  }))

  validation {
    condition     = length(var.plans) > 0
    error_message = "At least one plan is required."
  }

  validation {
    condition     = alltrue([for k in keys(var.plans) : can(regex("^[A-Za-z0-9_-]{1,50}$", k))])
    error_message = "Plan keys must be 1 to 50 letters, digits, hyphens or underscores."
  }

  validation {
    condition     = alltrue([for p in values(var.plans) : length(p.regions) > 0 && alltrue([for r in p.regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", r))])])
    error_message = "Each plan needs at least one region, and each region must look like us-east-1."
  }

  validation {
    condition     = alltrue([for p in values(var.plans) : can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", p.backup_role_name))])
    error_message = "backup_role_name must be 1 to 64 IAM role name characters."
  }

  validation {
    condition     = alltrue([for p in values(var.plans) : length(p.rules) > 0 && length(p.tag_selections) > 0])
    error_message = "Each plan needs at least one rule and at least one tag selection."
  }

  validation {
    condition     = alltrue([for p in values(var.plans) : alltrue([for k in keys(p.rules) : can(regex("^[A-Za-z0-9_-]{1,50}$", k))])])
    error_message = "Rule keys must be 1 to 50 letters, digits, hyphens or underscores."
  }

  validation {
    condition     = alltrue([for p in values(var.plans) : alltrue([for r in values(p.rules) : can(regex("^(cron\\(.+\\)|rate\\(.+\\))$", r.schedule_expression))])])
    error_message = "schedule_expression must be cron(...) or rate(...)."
  }

  validation {
    condition     = alltrue([for p in values(var.plans) : alltrue([for r in values(p.rules) : can(regex("^[A-Za-z0-9_-]{2,50}$", r.target_vault_name))])])
    error_message = "target_vault_name must be 2 to 50 letters, digits, hyphens or underscores."
  }

  validation {
    condition     = alltrue([for p in values(var.plans) : alltrue([for r in values(p.rules) : r.start_window_minutes >= 60 && r.completion_window_minutes >= r.start_window_minutes + 60])])
    error_message = "start_window_minutes must be at least 60, and completion_window_minutes at least start_window_minutes + 60."
  }

  validation {
    condition     = alltrue([for p in values(var.plans) : alltrue([for r in values(p.rules) : r.delete_after_days >= 1])])
    error_message = "delete_after_days must be at least 1."
  }

  validation {
    condition = alltrue([
      for p in values(var.plans) : alltrue([
        for r in values(p.rules) : r.move_to_cold_storage_after_days == null ? true : (
          r.move_to_cold_storage_after_days >= 90 && r.delete_after_days >= r.move_to_cold_storage_after_days + 90
        )
      ])
    ])
    error_message = "move_to_cold_storage_after_days must be at least 90, and delete_after_days at least the cold transition plus 90."
  }

  validation {
    condition     = alltrue([for p in values(var.plans) : alltrue([for s in values(p.tag_selections) : length(s.tag_key) >= 1 && !startswith(lower(s.tag_key), "aws:") && length(s.tag_values) > 0])])
    error_message = "Each tag selection needs a tag_key that does not start with aws: and at least one tag_value."
  }
}
