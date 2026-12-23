variable "application" {
  description = "First part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ . -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 191
    error_message = "The rendered name <application>-<environment>-<name> must be at most 191 characters, which leaves room for the key in the Name tag. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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

variable "sink" {
  description = "Only in the monitoring account, which sees the data of the others. allowed_sources says which accounts may link: account IDs, the organization ID, or paths of OUs such as o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/, which include the OUs below. share is the most that they can share: metrics, logs, traces, application_signals, application_insights and internet_monitors. null creates no sink."
  type = object({
    allowed_sources = set(string)
    share           = optional(set(string), ["metrics", "logs"])
  })
  default = null

  validation {
    condition     = var.sink == null || try(length(var.sink.allowed_sources) > 0 && alltrue([for source in var.sink.allowed_sources : can(regex("^([0-9]{12}|o-[a-z0-9]{10,32}|o-[a-z0-9]{10,32}/r-[a-z0-9]{4,32}/(ou-[a-z0-9]{4,32}-[a-z0-9]{8,32}/)+)$", source))]), false)
    error_message = "sink.allowed_sources needs at least one 12-digit account ID, organization ID (o-...) or OU path that ends in /, such as o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/. Got: ${try(join(", ", [for source in var.sink.allowed_sources : coalesce(source, "null")]), "null")}."
  }

  validation {
    condition     = var.sink == null || try(length(var.sink.share) > 0 && length(setsubtract(var.sink.share, ["metrics", "logs", "traces", "application_signals", "application_insights", "internet_monitors"])) == 0, false)
    error_message = "sink.share needs at least one of metrics, logs, traces, application_signals, application_insights and internet_monitors. Got: ${try(join(", ", [for kind in var.sink.share : coalesce(kind, "null")]), "null")}."
  }
}

variable "links" {
  description = "Only in an account that shares its data: label to the sink of a monitoring account, at most 5. share is metrics, logs, traces, application_signals, application_insights and internet_monitors, and the sink must allow all of them. account_label is how the monitoring account shows this account. log_group_filter and metric_filter share only a part, such as LogGroupName LIKE '/orders/%' and Namespace IN ('AWS/SQS', 'Orders')."
  type = map(object({
    sink_arn         = string
    share            = optional(set(string), ["metrics", "logs"])
    account_label    = optional(string, "$AccountName")
    log_group_filter = optional(string, null)
    metric_filter    = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.links) <= 5
    error_message = "links allows at most 5 entries: an account can share with 5 monitoring accounts. Got ${length(var.links)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.links) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "links keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.links) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for link in values(var.links) : link != null])
    error_message = "links entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, link in var.links : key if link == null])}."
  }

  validation {
    condition     = alltrue([for key, link in var.links : link == null || try(can(regex("^arn:aws[a-z-]*:oam:[a-z0-9-]+:[0-9]{12}:sink/[A-Za-z0-9-]+$", link.sink_arn)), false)])
    error_message = "links sink_arn must be the ARN of a sink: arn:aws:oam:<Region>:<monitoring account>:sink/<ID>. Invalid keys: ${join(", ", [for key, link in var.links : key if !(link == null || try(can(regex("^arn:aws[a-z-]*:oam:[a-z0-9-]+:[0-9]{12}:sink/[A-Za-z0-9-]+$", link.sink_arn)), false))])}."
  }

  validation {
    condition     = length(distinct([for link in values(var.links) : try(link.sink_arn, null)])) == length(var.links)
    error_message = "links must not use the same sink_arn twice: an account has one link to each sink."
  }

  validation {
    condition     = alltrue([for key, link in var.links : link == null || try(length(link.share) > 0 && length(setsubtract(link.share, ["metrics", "logs", "traces", "application_signals", "application_insights", "internet_monitors"])) == 0, false)])
    error_message = "links share needs at least one of metrics, logs, traces, application_signals, application_insights and internet_monitors. Invalid keys: ${join(", ", [for key, link in var.links : key if !(link == null || try(length(link.share) > 0 && length(setsubtract(link.share, ["metrics", "logs", "traces", "application_signals", "application_insights", "internet_monitors"])) == 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, link in var.links : link == null || try(length(trimspace(link.account_label)) > 0 && length(link.account_label) <= 64, false)])
    error_message = "links account_label must be 1 to 64 characters. Invalid keys: ${join(", ", [for key, link in var.links : key if !(link == null || try(length(trimspace(link.account_label)) > 0 && length(link.account_label) <= 64, false))])}."
  }

  validation {
    condition     = alltrue([for key, link in var.links : link == null || try(link.log_group_filter == null || (contains(link.share, "logs") && strcontains(link.log_group_filter, "LogGroupName") && length(link.log_group_filter) <= 2000), false)])
    error_message = "links log_group_filter needs logs in share, uses the word LogGroupName and has at most 2,000 characters. Invalid keys: ${join(", ", [for key, link in var.links : key if !(link == null || try(link.log_group_filter == null || (contains(link.share, "logs") && strcontains(link.log_group_filter, "LogGroupName") && length(link.log_group_filter) <= 2000), false))])}."
  }

  validation {
    condition     = alltrue([for key, link in var.links : link == null || try(link.metric_filter == null || (contains(link.share, "metrics") && strcontains(link.metric_filter, "Namespace") && length(link.metric_filter) <= 2000), false)])
    error_message = "links metric_filter needs metrics in share, uses the word Namespace and has at most 2,000 characters. Invalid keys: ${join(", ", [for key, link in var.links : key if !(link == null || try(link.metric_filter == null || (contains(link.share, "metrics") && strcontains(link.metric_filter, "Namespace") && length(link.metric_filter) <= 2000), false))])}."
  }
}
