variable "application" {
  description = "Application label, first part of the rendered name application-environment-name and the Application tag. Letters, digits, hyphens and underscores."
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
  description = "Component name. The sink is named <application>-<environment>-<name>. Letters, digits, hyphens and underscores; the rendered name is at most 255 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 255
    error_message = "The rendered name \"${var.application}-${var.environment}-${var.name}\" is longer than 255 characters. Shorten application or name."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the sink and the link. At most 46."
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

variable "sink" {
  description = "Monitoring-account sink. Set create = true in the monitoring account only. source_account_ids lists the accounts allowed to create links to this sink. source_org_id (o-...) allows every account in an organization and is off by default. At least one of the two is required when create = true."
  type = object({
    create             = optional(bool, false)
    source_account_ids = optional(list(string), [])
    source_org_id      = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for id in var.sink.source_account_ids : can(regex("^[0-9]{12}$", id))])
    error_message = "sink.source_account_ids must be 12-digit AWS account IDs. Invalid: ${jsonencode([for id in var.sink.source_account_ids : id if !can(regex("^[0-9]{12}$", id))])}."
  }

  validation {
    condition     = var.sink.source_org_id == null || can(regex("^o-[a-z0-9]{10,32}$", var.sink.source_org_id))
    error_message = "sink.source_org_id \"${coalesce(var.sink.source_org_id, "null")}\" must be an AWS Organizations ID such as o-a1b2c3d4e5. Allowed: o- followed by 10 to 32 lowercase letters or digits."
  }

  validation {
    condition     = !var.sink.create || length(var.sink.source_account_ids) > 0 || var.sink.source_org_id != null
    error_message = "sink.create is true but no principal is set. Set sink.source_account_ids, sink.source_org_id, or both."
  }
}

variable "link" {
  description = "Source-account link to a sink. Set create = true in each source account. sink_arn is the OAM sink ARN from the monitoring account. resource_types is the set of types shared (AWS::CloudWatch::Metric, AWS::Logs::LogGroup, AWS::XRay::Trace, AWS::ApplicationInsights::Application, AWS::InternetMonitor::Monitor). log_group_filter and metric_filter are passed to the link's link_configuration, and each needs its type in resource_types."
  type = object({
    create           = optional(bool, false)
    sink_arn         = optional(string, null)
    resource_types   = optional(set(string), ["AWS::CloudWatch::Metric", "AWS::Logs::LogGroup"])
    label_template   = optional(string, "$AccountName")
    log_group_filter = optional(string, null)
    metric_filter    = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for type in var.link.resource_types : contains(["AWS::CloudWatch::Metric", "AWS::Logs::LogGroup", "AWS::XRay::Trace", "AWS::ApplicationInsights::Application", "AWS::InternetMonitor::Monitor"], type)])
    error_message = "link.resource_types contains an unsupported type. Allowed: AWS::CloudWatch::Metric, AWS::Logs::LogGroup, AWS::XRay::Trace, AWS::ApplicationInsights::Application, AWS::InternetMonitor::Monitor. Got: ${jsonencode(tolist(var.link.resource_types))}."
  }

  validation {
    condition     = !var.link.create || length(var.link.resource_types) > 0
    error_message = "link.resource_types must hold at least one type when link.create is true."
  }

  validation {
    condition     = !var.link.create || var.link.sink_arn != null
    error_message = "link.sink_arn is required when link.create is true. Allowed: an OAM sink ARN, arn:<partition>:oam:<region>:<monitoring account>:sink/<id>."
  }

  validation {
    condition     = var.link.sink_arn == null || can(regex("^arn:aws[a-z-]*:oam:[a-z0-9-]+:[0-9]{12}:sink/[A-Za-z0-9-]+$", var.link.sink_arn))
    error_message = "link.sink_arn \"${coalesce(var.link.sink_arn, "null")}\" is not an OAM sink ARN. Allowed: arn:<partition>:oam:<region>:<12-digit account>:sink/<id>."
  }

  validation {
    condition     = var.link.log_group_filter == null || contains(var.link.resource_types, "AWS::Logs::LogGroup")
    error_message = "link.log_group_filter is set but AWS::Logs::LogGroup is not in link.resource_types. Add the type or remove the filter."
  }

  validation {
    condition     = var.link.metric_filter == null || contains(var.link.resource_types, "AWS::CloudWatch::Metric")
    error_message = "link.metric_filter is set but AWS::CloudWatch::Metric is not in link.resource_types. Add the type or remove the filter."
  }
}
