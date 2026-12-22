variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag."
  type        = string
  nullable    = false
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or switch depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Instance name. Last part of the rendered name <application>-<environment>-<name>, which sets the graph's Name tag. Detective resources have no name argument."
  type        = string
  nullable    = false

  # The rendered name is a tag value, which Detective limits to 256 characters (CreateGraph API).
  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 256
    error_message = "The rendered name ${var.application}-${var.environment}-${var.name} has ${length("${var.application}-${var.environment}-${var.name}")} characters. It is the Name tag value, which allows at most 256; shorten name or application."
  }
}

variable "tags" {
  description = "Caller tags for the behavior graph (the only resource in this module with tags). The mandatory tags (Application, Environment, Name, ManagedBy) merge last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(merge(var.tags, { Application = "", Environment = "", Name = "", ManagedBy = "" })) <= 46
    error_message = "tags has ${length(var.tags)} keys. With the four mandatory tags a resource may carry at most 46 module tags (standard 12); remove caller tags."
  }
}

variable "graph" {
  description = "Detective behavior graph in this account and Region. Off by default because a graph has ongoing cost. Deleting the graph disables Detective and deletes its data, which cannot be restored."
  type = object({
    create = optional(bool, false)
  })
  default  = {}
  nullable = false
}

variable "graph_arn" {
  description = "ARN of an existing behavior graph that this account administers (for example the organization graph that designation created). Used for members and the organization configuration when graph.create = false."
  type        = string
  default     = null

  # V3: pattern from the Detective API reference (CreateGraph response, GraphArn).
  validation {
    condition     = var.graph_arn == null ? true : can(regex("^arn:aws[a-z-]{0,10}:detective:[a-z0-9-]{2,20}:[0-9]{12}:graph:[a-f0-9]{32}$", var.graph_arn))
    error_message = "graph_arn is \"${coalesce(var.graph_arn, "null")}\". It must be a Detective graph ARN: arn:<partition>:detective:<region>:<12-digit account>:graph:<32 hex characters>."
  }

  # V9: a created graph is not also an input.
  validation {
    condition     = !(var.graph.create && var.graph_arn != null)
    error_message = "graph.create = true and graph_arn = \"${coalesce(var.graph_arn, "null")}\" are both set. The created graph is used; remove graph_arn, or set graph.create = false to use an existing graph."
  }
}

variable "members" {
  description = "Accounts to invite to the graph, keyed by 12-digit account ID. email_address is the account's root user email (stored in state; see the README). Run from the graph's administrator account. Needs graph.create = true or graph_arn."
  type = map(object({
    email_address              = string
    message                    = optional(string, null)
    disable_email_notification = optional(bool, false)
  }))
  default  = {}
  nullable = false

  # V1
  validation {
    condition     = alltrue([for id in keys(var.members) : can(regex("^[0-9]{12}$", id))])
    error_message = "members keys are ${jsonencode(keys(var.members))}. Each key must be a 12-digit account ID."
  }

  # V2: required by the provider; 1 to 64 characters in the Detective API (Account.EmailAddress).
  validation {
    condition     = alltrue([for member in values(var.members) : try(length(member.email_address) <= 64 && can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", member.email_address)), false)])
    error_message = "members ${jsonencode([for id, member in var.members : id if !(try(length(member.email_address) <= 64 && can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", member.email_address)), false))])} have an empty, malformed or longer than 64 characters email_address."
  }

  # Detective API CreateMembers: Message is 1 to 1000 characters.
  validation {
    condition     = alltrue([for member in values(var.members) : member.message == null ? true : (length(member.message) >= 1 && length(member.message) <= 1000)])
    error_message = "members ${jsonencode([for id, member in var.members : id if member.message == null ? false : (length(member.message) < 1 || length(member.message) > 1000)])} have a message outside 1 to 1000 characters."
  }

  # V5: members are invited to a graph this account administers.
  validation {
    condition     = length(var.members) == 0 || var.graph.create || var.graph_arn != null
    error_message = "members has ${length(var.members)} accounts but there is no graph. Set graph.create = true or graph_arn."
  }
}

variable "invitation" {
  description = "Member side: accept an invitation to another account's graph. Run in the invited member account, in the graph's Region."
  type = object({
    accept    = optional(bool, false)
    graph_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  # V4
  validation {
    condition     = var.invitation.graph_arn == null ? true : can(regex("^arn:aws[a-z-]{0,10}:detective:[a-z0-9-]{2,20}:[0-9]{12}:graph:[a-f0-9]{32}$", var.invitation.graph_arn))
    error_message = "invitation.graph_arn is \"${coalesce(var.invitation.graph_arn, "null")}\". It must be a Detective graph ARN: arn:<partition>:detective:<region>:<12-digit account>:graph:<32 hex characters>."
  }

  # V6
  validation {
    condition     = !var.invitation.accept || var.invitation.graph_arn != null
    error_message = "invitation.accept = true needs invitation.graph_arn, the ARN of the graph that sent the invitation."
  }
}

variable "organization" {
  description = "Organization setup. admin_account_id is set only in the management account's instance. auto_enable is set only in the Detective administrator's instance and needs a graph: null leaves the setting unmanaged, true or false sets it. It applies to accounts that join the organization later, not existing ones. Set false (not null) to turn it off; the provider does not reset it on destroy."
  type = object({
    admin_account_id = optional(string, null)
    auto_enable      = optional(bool, null)
  })
  default  = {}
  nullable = false

  # V7
  validation {
    condition     = var.organization.admin_account_id == null ? true : can(regex("^[0-9]{12}$", var.organization.admin_account_id))
    error_message = "organization.admin_account_id is \"${coalesce(var.organization.admin_account_id, "null")}\". It must be a 12-digit account ID."
  }

  # V8
  validation {
    condition     = var.organization.auto_enable == null || var.graph.create || var.graph_arn != null
    error_message = "organization.auto_enable = ${jsonencode(var.organization.auto_enable)} needs the organization graph. Set graph.create = true or graph_arn."
  }
}
