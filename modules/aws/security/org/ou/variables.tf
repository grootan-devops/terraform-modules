variable "application" {
  description = "Application name. Applied as the Application tag on every OU. Lowercase letters, digits and hyphens."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: lowercase letters, digits and hyphens."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. Applied as the Environment tag on every OU."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "parent_id" {
  description = "Root ID (r-xxxx) or existing OU ID (ou-xxxx-xxxxxxxx) under which the top-level OUs (those with parent = null) are created. Required, no default."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^(r-[0-9a-z]{4,32}|ou-[0-9a-z]{4,32}-[a-z0-9]{8,32})$", var.parent_id))
    error_message = "parent_id is \"${var.parent_id}\". Allowed: a root ID (r-xxxx) or an OU ID (ou-xxxx-xxxxxxxx)."
  }
}

variable "organizational_units" {
  description = "The OU tree. The map key is the OU name, which is also the OU's Name and must be unique in the tree. parent is the name of another key in this map, or null to create the OU directly under parent_id. Names are 1-128 characters: letters, digits, spaces and _+=,.@-. Accounts are not placed or moved here."
  type = map(object({
    parent = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.organizational_units) : can(regex("^[\\w\\s+=,.@-]{1,128}$", name))])
    error_message = "OU names ${jsonencode(keys(var.organizational_units))} must each be 1-128 characters of letters, digits, spaces and _+=,.@-."
  }

  validation {
    condition     = alltrue([for name, ou in var.organizational_units : ou.parent == null ? true : (ou.parent != name && contains(keys(var.organizational_units), ou.parent))])
    error_message = "Each parent must be null or the name of another OU in organizational_units, and an OU cannot be its own parent. Check: ${jsonencode({ for name, ou in var.organizational_units : name => ou.parent })}."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on each OU. At most 46. No aws: keys."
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
