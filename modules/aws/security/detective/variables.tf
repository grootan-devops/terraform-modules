variable "application" {
  description = "First part of the Name tag <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ . -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the Name tag <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 256
    error_message = "The rendered name <application>-<environment>-<name> must be at most 256 characters, the limit of a tag value. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9+=._:/-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits and + = . _ : / -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9+=._:/-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "delegated_admin_account_id" {
  description = "Account that manages Amazon Detective for the organization. Set it only in a call that runs in the management account. null leaves it alone."
  type        = string
  default     = null

  validation {
    condition     = var.delegated_admin_account_id == null || can(regex("^[0-9]{12}$", var.delegated_admin_account_id))
    error_message = "delegated_admin_account_id must be a 12-digit account ID. Got \"${coalesce(var.delegated_admin_account_id, "null")}\"."
  }
}

variable "enabled" {
  description = "Turns Detective on in this account and Region by creating its behavior graph. Set false in the management account when it only names the administrator. Changing true to false deletes the graph and its history."
  type        = bool
  default     = true
  nullable    = false
}

variable "members" {
  description = "Accounts whose activity goes into this graph: account ID to email, the address of its root user. Accounts in the organization are added at once. Others get an invitation; message is added to it, and send_email = false leaves out the email."
  type = map(object({
    email      = string
    message    = optional(string, null)
    send_email = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.members) : can(regex("^[0-9]{12}$", key))])
    error_message = "members keys must be 12-digit account IDs. Invalid keys: ${join(", ", [for key in keys(var.members) : key if !can(regex("^[0-9]{12}$", key))])}."
  }

  validation {
    condition     = alltrue([for member in values(var.members) : member != null])
    error_message = "members entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, member in var.members : key if member == null])}."
  }

  validation {
    condition     = alltrue([for key, member in var.members : member == null || try(can(regex("^[^\\s@]+@[^\\s@]+$", member.email)) && length(member.email) <= 64, false)])
    error_message = "members[*].email must be an email address of at most 64 characters. Invalid keys: ${join(", ", [for key, member in var.members : key if !(member == null || try(can(regex("^[^\\s@]+@[^\\s@]+$", member.email)) && length(member.email) <= 64, false))])}."
  }

  validation {
    condition     = alltrue([for key, member in var.members : member == null || try(member.message == null || try(length(member.message) >= 1 && length(member.message) <= 1000, false), false)])
    error_message = "members[*].message must be 1 to 1,000 characters. Invalid keys: ${join(", ", [for key, member in var.members : key if !(member == null || try(member.message == null || try(length(member.message) >= 1 && length(member.message) <= 1000, false), false))])}."
  }

  validation {
    condition     = length(var.members) <= 1200
    error_message = "members allows at most 1,200 accounts, the limit of a graph. Got ${length(var.members)}."
  }

  validation {
    condition     = length(var.members) == 0 || var.enabled
    error_message = "members need enabled = true. Got ${length(var.members)} members and enabled = ${var.enabled}."
  }
}

variable "auto_enable_new_accounts" {
  description = "Adds accounts that join the organization later. Set it only in the delegated administrator account. null leaves the setting alone."
  type        = bool
  default     = null

  validation {
    condition     = var.auto_enable_new_accounts == null || var.enabled
    error_message = "auto_enable_new_accounts needs enabled = true."
  }
}

variable "accept_invitation_from" {
  description = "In a member account outside the organization, as { graph_arn }: the graph whose invitation this account accepts, from the output arn there. It may then see the activity of this account."
  type        = object({ graph_arn = string })
  default     = null

  validation {
    condition     = var.accept_invitation_from == null ? true : can(regex("^arn:aws[a-z-]*:detective:[a-z0-9-]+:[0-9]{12}:graph:[0-9a-f]{32}$", var.accept_invitation_from.graph_arn))
    error_message = "accept_invitation_from.graph_arn must be the ARN of a Detective graph. Got \"${var.accept_invitation_from == null ? "null" : var.accept_invitation_from.graph_arn}\"."
  }
}
