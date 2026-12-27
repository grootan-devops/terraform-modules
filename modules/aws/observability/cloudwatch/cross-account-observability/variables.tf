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
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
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
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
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
  description = "Only in an account that shares its data: label to the sink of a monitoring account, at most 5. share is metrics, logs, traces, application_signals, application_insights and internet_monitors, and the sink must allow all of them. account_label is how the monitoring account shows this account. log_group_filter and metric_filter share only a part, such as LogGroupName LIKE '/orders/%' and Namespace IN ('AWS/SQS', 'Orders'). To take a filter away, set it to * first."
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
    condition     = alltrue([for key, link in var.links : link == null || try(link.log_group_filter == null || (contains(link.share, "logs") && (link.log_group_filter == "*" || strcontains(link.log_group_filter, "LogGroupName")) && length(link.log_group_filter) <= 2000), false)])
    error_message = "links log_group_filter needs logs in share, uses the word LogGroupName, or is * for all, and has at most 2,000 characters. Invalid keys: ${join(", ", [for key, link in var.links : key if !(link == null || try(link.log_group_filter == null || (contains(link.share, "logs") && (link.log_group_filter == "*" || strcontains(link.log_group_filter, "LogGroupName")) && length(link.log_group_filter) <= 2000), false))])}."
  }

  validation {
    condition     = alltrue([for key, link in var.links : link == null || try(link.metric_filter == null || (contains(link.share, "metrics") && (link.metric_filter == "*" || strcontains(link.metric_filter, "Namespace")) && length(link.metric_filter) <= 2000), false)])
    error_message = "links metric_filter needs metrics in share, uses the word Namespace, or is * for all, and has at most 2,000 characters. Invalid keys: ${join(", ", [for key, link in var.links : key if !(link == null || try(link.metric_filter == null || (contains(link.share, "metrics") && (link.metric_filter == "*" || strcontains(link.metric_filter, "Namespace")) && length(link.metric_filter) <= 2000), false))])}."
  }
}

variable "log_receivers" {
  description = "Only in an account that collects logs: label to a stream that takes log lines of other accounts and organizations. target_arn is a Firehose or Kinesis stream of this account. account_ids and organization_ids say who may send. kms_key = { arn } is the key of an encrypted Kinesis stream. The other accounts send with subscription_filters of observability/cloudwatch/log-group."
  type = map(object({
    target_arn       = string
    account_ids      = optional(set(string), [])
    organization_ids = optional(set(string), [])
    kms_key          = optional(object({ arn = string }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.log_receivers) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "log_receivers keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.log_receivers) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for receiver in values(var.log_receivers) : can(regex("^arn:aws[a-z-]*:(firehose:[a-z0-9-]+:[0-9]{12}:deliverystream|kinesis:[a-z0-9-]+:[0-9]{12}:stream)/.+$", receiver.target_arn))])
    error_message = "log_receivers target_arn must be the ARN of a Firehose or Kinesis stream. Invalid keys: ${join(", ", [for key, receiver in var.log_receivers : key if !can(regex("^arn:aws[a-z-]*:(firehose:[a-z0-9-]+:[0-9]{12}:deliverystream|kinesis:[a-z0-9-]+:[0-9]{12}:stream)/.+$", receiver.target_arn))])}."
  }

  validation {
    condition     = alltrue([for receiver in values(var.log_receivers) : try(length(receiver.account_ids) + length(receiver.organization_ids) > 0 && alltrue([for id in receiver.account_ids : can(regex("^[0-9]{12}$", id))]) && alltrue([for id in receiver.organization_ids : can(regex("^o-[a-z0-9]{10,32}$", id))]), false)])
    error_message = "log_receivers need at least one 12-digit account ID in account_ids or organization ID (o-...) in organization_ids. Invalid keys: ${join(", ", [for key, receiver in var.log_receivers : key if !try(length(receiver.account_ids) + length(receiver.organization_ids) > 0 && alltrue([for id in receiver.account_ids : can(regex("^[0-9]{12}$", id))]) && alltrue([for id in receiver.organization_ids : can(regex("^o-[a-z0-9]{10,32}$", id))]), false)])}."
  }

  validation {
    condition     = alltrue([for receiver in values(var.log_receivers) : try(receiver.kms_key == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", receiver.kms_key.arn)), false)])
    error_message = "log_receivers kms_key.arn must be the ARN of a KMS key, not an alias. Invalid keys: ${join(", ", [for key, receiver in var.log_receivers : key if !try(receiver.kms_key == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", receiver.kms_key.arn)), false)])}."
  }
}

variable "receiver_role" {
  description = "Role that writes into the streams of log_receivers. The module makes it. managed_policy_arns and permissions_boundary_arn change it. role = { arn } takes your own in its place."
  type = object({
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.receiver_role.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.receiver_role.role.arn)) && length(var.receiver_role.managed_policy_arns) == 0 && var.receiver_role.permissions_boundary_arn == null
    error_message = "receiver_role.role.arn must be the ARN of an IAM role. managed_policy_arns and permissions_boundary_arn work only for the role that the module makes."
  }
}

variable "central_logs" {
  description = "Only in the management account of the organization, or its delegated administrator for CloudWatch: label to a rule that copies new logs of many accounts and Regions into one place. from lists account IDs, OU IDs (ou-...) or the organization ID (o-...), from_regions their Regions. The copy goes to to_account_id (this account) and to_region (this Region), encrypted with kms_key_arn of that account and Region, or encryption = aws_key. log_groups is * or a filter such as LogGroupName LIKE '/aws/lambda%'. include_encrypted also copies groups with an own key. log_group_name is a pattern, see the README. backup = { region, kms_key_arn } keeps a second copy. metrics also copies all metrics. Data that data_protection masks at the source arrives unmasked, and the copies have no end date: see the README."
  type = map(object({
    from              = set(string)
    from_regions      = set(string)
    to_account_id     = optional(string, null)
    to_region         = optional(string, null)
    log_groups        = optional(string, "*")
    include_encrypted = optional(bool, true)
    log_group_name    = optional(string, null)
    encryption        = optional(string, "customer_key")
    kms_key_arn       = optional(string, null)
    backup            = optional(object({ region = string, kms_key_arn = optional(string, null) }), null)
    metrics           = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.central_logs) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "central_logs keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.central_logs) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.central_logs) : try(length(rule.from) > 0 && alltrue([for id in rule.from : can(regex("^([0-9]{12}|o-[a-z0-9]{10,32}|ou-[a-z0-9]{4,32}-[a-z0-9]{8,32})$", id))]), false)])
    error_message = "central_logs from needs at least one 12-digit account ID, OU ID (ou-...) or organization ID (o-...). Invalid keys: ${join(", ", [for key, rule in var.central_logs : key if !try(length(rule.from) > 0 && alltrue([for id in rule.from : can(regex("^([0-9]{12}|o-[a-z0-9]{10,32}|ou-[a-z0-9]{4,32}-[a-z0-9]{8,32})$", id))]), false)])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.central_logs) : try(length(rule.from_regions) > 0 && alltrue([for region in setunion(rule.from_regions, compact([rule.to_region, try(rule.backup.region, null)])) : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))]), false)])
    error_message = "central_logs from_regions needs at least one Region, and to_region and backup.region are Region names such as eu-west-1. Invalid keys: ${join(", ", [for key, rule in var.central_logs : key if !try(length(rule.from_regions) > 0 && alltrue([for region in setunion(rule.from_regions, compact([rule.to_region, try(rule.backup.region, null)])) : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))]), false)])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.central_logs) : try(rule.to_account_id == null || can(regex("^[0-9]{12}$", rule.to_account_id)), false)])
    error_message = "central_logs to_account_id must be a 12-digit account ID. Invalid keys: ${join(", ", [for key, rule in var.central_logs : key if !try(rule.to_account_id == null || can(regex("^[0-9]{12}$", rule.to_account_id)), false)])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.central_logs) : contains(["customer_key", "aws_key"], rule.encryption) && (rule.encryption == "customer_key") == (rule.kms_key_arn != null) && (rule.backup == null ? true : (rule.encryption == "customer_key") == (rule.backup.kms_key_arn != null))])
    error_message = "central_logs need kms_key_arn, also in backup, with encryption customer_key, and leave it out with aws_key. Invalid keys: ${join(", ", [for key, rule in var.central_logs : key if !(contains(["customer_key", "aws_key"], rule.encryption) && (rule.encryption == "customer_key") == (rule.kms_key_arn != null) && (rule.backup == null ? true : (rule.encryption == "customer_key") == (rule.backup.kms_key_arn != null)))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.central_logs) : try(length(rule.log_groups) >= 1 && length(rule.log_groups) <= 2000 && (rule.log_groups == "*" || strcontains(rule.log_groups, "LogGroupName")), false)])
    error_message = "central_logs log_groups must be * or a filter with the word LogGroupName, at most 2,000 characters. Invalid keys: ${join(", ", [for key, rule in var.central_logs : key if !try(length(rule.log_groups) >= 1 && length(rule.log_groups) <= 2000 && (rule.log_groups == "*" || strcontains(rule.log_groups, "LogGroupName")), false)])}."
  }
}
