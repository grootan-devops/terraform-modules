variable "application" {
  description = "Application name. First part of the account name <application>-<environment>-<name> and the Application tag. Lowercase letters, digits and hyphens."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: lowercase letters, digits and hyphens."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; it is not checked against the parent OU."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Account name part. The account is named <application>-<environment>-<name>. Lowercase letters, digits and hyphens. The rendered name is validated, not truncated: at most 50 characters (Organizations limit)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: lowercase letters, digits and hyphens."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 50
    error_message = "The rendered account name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 50. Shorten name or application."
  }
}

variable "email" {
  description = "Root user email of the new account. It must be unique across AWS, so it is refused if it equals the management account's root email or any address in reserved_emails. Changing it is a change to the root user, which the module treats as a replacement (check the plan)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.email)) && length(var.email) <= 64
    error_message = "email \"${var.email}\" is not a valid address of at most 64 characters."
  }
}

variable "parent_id" {
  description = "Parent of the account: a root ID (r-xxxx) or an OU ID (ou-xxxx-xxxxxxxx). Required, no default. Changing it moves the account to another parent; that move is the only way this module moves an account."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^(r-[0-9a-z]{4,32}|ou-[0-9a-z]{4,32}-[a-z0-9]{8,32})$", var.parent_id))
    error_message = "parent_id is \"${var.parent_id}\". Allowed: a root ID (r-xxxx) or an OU ID (ou-xxxx-xxxxxxxx)."
  }
}

variable "role_name" {
  description = "Name of the IAM role that AWS creates in the new account and that trusts the management account. Lets the management account administer the member account."
  type        = string
  default     = "OrganizationAccountAccessRole"
  nullable    = false

  validation {
    condition     = can(regex("^[\\w+=,.@-]{1,64}$", var.role_name))
    error_message = "role_name \"${var.role_name}\" is not a valid IAM role name (1-64 characters: letters, digits and +=,.@-_)."
  }
}

variable "close_on_deletion" {
  description = "When true, destroying this resource closes the account (the account enters a 90-day suspension before closure). When false, destroying it only removes the account from the organization. Closing an account is irreversible after 90 days."
  type        = bool
  default     = false
  nullable    = false
}

variable "reserved_emails" {
  description = "Root emails of accounts that already exist outside this stack. Compared case-insensitively. A match fails the plan. The management account's root email is always checked; it does not need to be listed here."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for email in var.reserved_emails : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", email))])
    error_message = "reserved_emails must contain only email addresses."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the account. At most 46. Do not put billing or cost-centre settings here; those come from default_tags."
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
