variable "application" {
  description = "First part of every name, <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]+$", var.application))
    error_message = "application takes only letters, digits, _ and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. Changes no default."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]+$", var.name))
    error_message = "name takes only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 238
    error_message = "<application>-<environment>-<name> must be at most 238 characters. Log sources and destinations allow only 60 with their label. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Extra tags, at most 46. Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags takes at most 46 entries: AWS allows 50 and this module adds 4. Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : try(can(regex("^[a-zA-Z0-9+=._:/@ -]{1,128}$", key)) && !startswith(lower(key), "aws:") && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)), false)])
    error_message = "tags keys take 1 to 128 and values 0 to 256 letters, digits, spaces and _ . : / = + @ -, and keys must not start with aws:. Invalid keys: ${join(", ", [for key, value in var.tags : key if !try(can(regex("^[a-zA-Z0-9+=._:/@ -]{1,128}$", key)) && !startswith(lower(key), "aws:") && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)), false)])}."
  }
}

variable "log_sources" {
  description = "AWS resources that send logs, by label: the ARN of the resource and the log type, such as ACCESS_LOGS. The README links to the list of AWS."
  type = map(object({
    resource_arn = string
    log_type     = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.log_sources) : can(regex("^[a-zA-Z0-9_-]+$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 60])
    error_message = "log_sources keys take letters, digits, _ and -, and <application>-<environment>-<name>-<key> must be at most 60 characters. Invalid keys: ${join(", ", [for key in keys(var.log_sources) : key if !(can(regex("^[a-zA-Z0-9_-]+$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 60)])}."
  }

  validation {
    condition     = alltrue([for key, source in var.log_sources : try(can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:([0-9]{12})?:.+$", source.resource_arn)), false)])
    error_message = "log_sources resource_arn must be the ARN of an AWS resource. Invalid keys: ${join(", ", [for key, source in var.log_sources : key if !try(can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:([0-9]{12})?:.+$", source.resource_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for key, source in var.log_sources : try(can(regex("^\\w{1,255}$", source.log_type)), false)])
    error_message = "log_sources log_type takes 1 to 255 letters, digits and _, such as ACCESS_LOGS. Invalid keys: ${join(", ", [for key, source in var.log_sources : key if !try(can(regex("^\\w{1,255}$", source.log_type)), false)])}."
  }

  validation {
    condition     = alltrue([for key, source in var.log_sources : try(source.log_type != "SECURITY_FINDING_LOGS" || can(regex(":securityhub:.*:hub(v2)?/\\*$", source.resource_arn)), false)])
    error_message = "log_sources with log_type SECURITY_FINDING_LOGS need a resource_arn that ends in hub/* or hubv2/*. Invalid keys: ${join(", ", [for key, source in var.log_sources : key if !try(source.log_type != "SECURITY_FINDING_LOGS" || can(regex(":securityhub:.*:hub(v2)?/\\*$", source.resource_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for key, source in var.log_sources : try(source.log_type != "INSIGHTS_QUERY_LOGS" || can(regex(":log-group:\\*$", source.resource_arn)), false)])
    error_message = "log_sources with log_type INSIGHTS_QUERY_LOGS need a resource_arn that ends in log-group:*. Invalid keys: ${join(", ", [for key, source in var.log_sources : key if !try(source.log_type != "INSIGHTS_QUERY_LOGS" || can(regex(":log-group:\\*$", source.resource_arn)), false)])}."
  }

  validation {
    condition     = length(distinct([for source in values(var.log_sources) : try("${source.resource_arn} ${source.log_type}", null)])) == length(var.log_sources)
    error_message = "log_sources must name each resource_arn and log_type once. Send one source to several destinations with log_deliveries."
  }
}

variable "log_destinations" {
  description = "Where logs go, by label: arn is a log group, an S3 bucket with an optional prefix, or a Firehose stream. xray = true sends traces to X-Ray and takes no arn. Null output_format uses the default of the log type. allowed_account_ids are other accounts that may send their logs here."
  type = map(object({
    arn           = optional(string, null)
    xray          = optional(bool, false)
    output_format = optional(string, null)

    allowed_account_ids = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for destination in values(var.log_destinations) : try(alltrue([for id in destination.allowed_account_ids : can(regex("^[0-9]{12}$", id))]) && (length(destination.allowed_account_ids) == 0 || !destination.xray), false)])
    error_message = "log_destinations allowed_account_ids must be 12-digit account IDs, and does not go with xray. Invalid keys: ${join(", ", [for key, destination in var.log_destinations : key if !try(alltrue([for id in destination.allowed_account_ids : can(regex("^[0-9]{12}$", id))]) && (length(destination.allowed_account_ids) == 0 || !destination.xray), false)])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.log_destinations) : can(regex("^[a-zA-Z0-9_-]+$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 60])
    error_message = "log_destinations keys take letters, digits, _ and -, and <application>-<environment>-<name>-<key> must be at most 60 characters. Invalid keys: ${join(", ", [for key in keys(var.log_destinations) : key if !(can(regex("^[a-zA-Z0-9_-]+$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 60)])}."
  }

  validation {
    condition     = alltrue([for key, destination in var.log_destinations : try((destination.arn != null) != destination.xray, false)])
    error_message = "log_destinations need exactly one of arn and xray = true. Invalid keys: ${join(", ", [for key, destination in var.log_destinations : key if !try((destination.arn != null) != destination.xray, false)])}."
  }

  validation {
    condition     = alltrue([for key, destination in var.log_destinations : try(destination.arn == null || can(regex("^arn:aws[a-z-]*:(s3:::[a-z0-9.-]{3,63}(/.*)?|logs:[a-z0-9-]+:[0-9]{12}:log-group:[^:*]+(:\\*)?|firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/.+)$", destination.arn)), false)])
    error_message = "log_destinations arn must be the ARN of a log group, an S3 bucket or a Firehose stream. Invalid keys: ${join(", ", [for key, destination in var.log_destinations : key if !try(destination.arn == null || can(regex("^arn:aws[a-z-]*:(s3:::[a-z0-9.-]{3,63}(/.*)?|logs:[a-z0-9-]+:[0-9]{12}:log-group:[^:*]+(:\\*)?|firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/.+)$", destination.arn)), false)])}."
  }

  validation {
    condition     = alltrue([for key, destination in var.log_destinations : try(destination.output_format == null || contains(["json", "plain", "w3c", "raw", "parquet"], destination.output_format) && !destination.xray, false)])
    error_message = "log_destinations output_format must be json, plain, w3c, raw or parquet, and does not go with xray. Invalid keys: ${join(", ", [for key, destination in var.log_destinations : key if !try(destination.output_format == null || contains(["json", "plain", "w3c", "raw", "parquet"], destination.output_format) && !destination.xray, false)])}."
  }

  validation {
    condition     = alltrue([for key, destination in var.log_destinations : try(destination.output_format != "parquet" || destination.arn == null || can(regex("^arn:aws[a-z-]*:s3:::", destination.arn)), false)])
    error_message = "log_destinations output_format parquet needs the arn of an S3 bucket. Invalid keys: ${join(", ", [for key, destination in var.log_destinations : key if !try(destination.output_format != "parquet" || destination.arn == null || can(regex("^arn:aws[a-z-]*:s3:::", destination.arn)), false)])}."
  }
}

variable "log_deliveries" {
  description = "Connects a source to a destination, by label. source and destination are labels of the other two inputs. destination_arn, in place of destination, is a destination of another account that allows yours, from the output log_destination_arns there. Empty record_fields sends the default fields of a new delivery. s3 works only with a bucket. Taking out record_fields, field_delimiter or s3 later keeps the last value."
  type = map(object({
    source          = string
    destination     = optional(string, null)
    destination_arn = optional(string, null)
    record_fields   = optional(list(string), [])
    field_delimiter = optional(string, null)
    s3 = optional(object({
      suffix_path          = optional(string, null)
      hive_compatible_path = optional(bool, false)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, delivery in var.log_deliveries : try(contains(keys(var.log_sources), delivery.source) && (delivery.destination_arn != null ? delivery.destination == null && can(regex("^arn:aws[a-z-]*:logs:[a-z0-9-]+:[0-9]{12}:delivery-destination:.+$", delivery.destination_arn)) : contains(keys(var.log_destinations), delivery.destination)), false)])
    error_message = "log_deliveries source must be a label of log_sources, and destination a label of log_destinations, or destination_arn the ARN of a delivery destination. Invalid keys: ${join(", ", [for key, delivery in var.log_deliveries : key if !try(contains(keys(var.log_sources), delivery.source) && (delivery.destination_arn != null ? delivery.destination == null && can(regex("^arn:aws[a-z-]*:logs:[a-z0-9-]+:[0-9]{12}:delivery-destination:.+$", delivery.destination_arn)) : contains(keys(var.log_destinations), delivery.destination)), false)])}."
  }

  validation {
    condition     = length(distinct([for delivery in values(var.log_deliveries) : try("${delivery.source} ${coalesce(delivery.destination_arn, delivery.destination)}", null)])) == length(var.log_deliveries)
    error_message = "log_deliveries must connect the same source and destination once."
  }

  validation {
    condition     = alltrue([for key, delivery in var.log_deliveries : try(length(delivery.record_fields) <= 128 && alltrue([for field in delivery.record_fields : length(field) >= 1 && length(field) <= 64]), false)])
    error_message = "log_deliveries record_fields takes at most 128 names of 1 to 64 characters. Invalid keys: ${join(", ", [for key, delivery in var.log_deliveries : key if !try(length(delivery.record_fields) <= 128 && alltrue([for field in delivery.record_fields : length(field) >= 1 && length(field) <= 64]), false)])}."
  }

  validation {
    condition     = alltrue([for key, delivery in var.log_deliveries : try(delivery.field_delimiter == null || length(delivery.field_delimiter) <= 5 && (delivery.destination_arn != null || contains(["plain", "w3c", "raw"], coalesce(var.log_destinations[delivery.destination].output_format, "none"))), false)])
    error_message = "log_deliveries field_delimiter takes at most 5 characters and needs a destination with output_format plain, w3c or raw. Invalid keys: ${join(", ", [for key, delivery in var.log_deliveries : key if !try(delivery.field_delimiter == null || length(delivery.field_delimiter) <= 5 && (delivery.destination_arn != null || contains(["plain", "w3c", "raw"], coalesce(var.log_destinations[delivery.destination].output_format, "none"))), false)])}."
  }

  validation {
    condition     = alltrue([for key, delivery in var.log_deliveries : try(delivery.s3 == null || (delivery.destination_arn != null || can(regex("^arn:aws[a-z-]*:s3:::", var.log_destinations[delivery.destination].arn))) && (delivery.s3.suffix_path == null || length(delivery.s3.suffix_path) >= 1 && length(delivery.s3.suffix_path) <= 256), false)])
    error_message = "log_deliveries s3 needs a destination that is an S3 bucket, and suffix_path takes 1 to 256 characters. Invalid keys: ${join(", ", [for key, delivery in var.log_deliveries : key if !try(delivery.s3 == null || (delivery.destination_arn != null || can(regex("^arn:aws[a-z-]*:s3:::", var.log_destinations[delivery.destination].arn))) && (delivery.s3.suffix_path == null || length(delivery.s3.suffix_path) >= 1 && length(delivery.s3.suffix_path) <= 256), false)])}."
  }
}

variable "metric_streams" {
  description = "Streams that send metrics to Firehose, by label. Each needs firehose_arn and exactly one of include, exclude and all_metrics. include and exclude map a namespace to metric names, [] is the whole namespace. The README has every field."
  type = map(object({
    firehose_arn         = string
    firehose_kms_key_arn = optional(string, null)
    include              = optional(map(set(string)), {})
    exclude              = optional(map(set(string)), {})
    all_metrics          = optional(bool, false)
    output_format        = optional(string, "json")
    additional_statistics = optional(list(object({
      namespace    = string
      metric_names = set(string)
      statistics   = set(string)
    })), [])
    include_linked_accounts = optional(bool, false)
    role = optional(object({
      arn = string
    }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for stream in values(var.metric_streams) : try(stream.role == null, true) ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", stream.role.arn)) && length(stream.managed_policy_arns) == 0 && stream.permissions_boundary_arn == null])
    error_message = "metric_streams[*].role.arn must be the ARN of an IAM role, without managed_policy_arns and permissions_boundary_arn, which are for the role of the module. Invalid keys: ${join(", ", [for key, stream in var.metric_streams : key if !(try(stream.role == null, true) ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", stream.role.arn)) && length(stream.managed_policy_arns) == 0 && stream.permissions_boundary_arn == null)])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.metric_streams) : can(regex("^[a-z][a-z0-9_-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 225])
    error_message = "metric_streams keys take lowercase letters, digits, _ and -, start with a letter, and <application>-<environment>-<name>-<key> must be at most 225 characters, which leaves room for the alarm name. Invalid keys: ${join(", ", [for key in keys(var.metric_streams) : key if !(can(regex("^[a-z][a-z0-9_-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 225)])}."
  }

  validation {
    condition     = length([for key, stream in var.metric_streams : key if !try(can(regex("^arn:aws[a-z-]*:firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/[A-Za-z0-9_.-]{1,64}$", stream.firehose_arn)), false)]) == 0
    error_message = "metric_streams firehose_arn must be the ARN of a Firehose stream. Invalid keys: ${join(", ", [for key, stream in var.metric_streams : key if !try(can(regex("^arn:aws[a-z-]*:firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/[A-Za-z0-9_.-]{1,64}$", stream.firehose_arn)), false)])}."
  }

  validation {
    condition     = length([for key, stream in var.metric_streams : key if stream != null && !try(stream.firehose_kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", stream.firehose_kms_key_arn)), false)]) == 0
    error_message = "metric_streams firehose_kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Invalid keys: ${join(", ", [for key, stream in var.metric_streams : key if stream != null && !try(stream.firehose_kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", stream.firehose_kms_key_arn)), false)])}."
  }

  validation {
    condition     = length([for key, stream in var.metric_streams : key if stream != null && !try(length([for used in [length(stream.include) > 0, length(stream.exclude) > 0, stream.all_metrics] : used if used]) == 1, false)]) == 0
    error_message = "metric_streams need exactly one of include, exclude and all_metrics = true. Invalid keys: ${join(", ", [for key, stream in var.metric_streams : key if stream != null && !try(length([for used in [length(stream.include) > 0, length(stream.exclude) > 0, stream.all_metrics] : used if used]) == 1, false)])}."
  }

  validation {
    condition     = length(flatten([for key, stream in var.metric_streams : try([for namespace, names in stream.include : "${key}: ${namespace}" if !try(can(regex("^[^:]", namespace)) && length(namespace) <= 255 && alltrue([for name in names : length(trimspace(name)) >= 1 && length(name) <= 255]), false)], [])])) == 0
    error_message = "metric_streams include needs namespaces of 1 to 255 characters that do not start with a colon, each with a list of metric names of 1 to 255 characters. Invalid: ${join(", ", flatten([for key, stream in var.metric_streams : try([for namespace, names in stream.include : "${key}: ${namespace}" if !try(can(regex("^[^:]", namespace)) && length(namespace) <= 255 && alltrue([for name in names : length(trimspace(name)) >= 1 && length(name) <= 255]), false)], [])]))}."
  }

  validation {
    condition     = length([for key, stream in var.metric_streams : key if stream != null && !try(length(stream.include) + length(flatten([for names in values(stream.include) : try(tolist(names), [])])) <= 1000, false)]) == 0
    error_message = "metric_streams include allows at most 1,000 names, namespaces and metrics together. Invalid keys: ${join(", ", [for key, stream in var.metric_streams : key if stream != null && !try(length(stream.include) + length(flatten([for names in values(stream.include) : try(tolist(names), [])])) <= 1000, false)])}."
  }

  validation {
    condition     = length(flatten([for key, stream in var.metric_streams : try([for namespace, names in stream.exclude : "${key}: ${namespace}" if !try(can(regex("^[^:]", namespace)) && length(namespace) <= 255 && alltrue([for name in names : length(trimspace(name)) >= 1 && length(name) <= 255]), false)], [])])) == 0
    error_message = "metric_streams exclude needs namespaces of 1 to 255 characters that do not start with a colon, each with a list of metric names of 1 to 255 characters. Invalid: ${join(", ", flatten([for key, stream in var.metric_streams : try([for namespace, names in stream.exclude : "${key}: ${namespace}" if !try(can(regex("^[^:]", namespace)) && length(namespace) <= 255 && alltrue([for name in names : length(trimspace(name)) >= 1 && length(name) <= 255]), false)], [])]))}."
  }

  validation {
    condition     = length([for key, stream in var.metric_streams : key if stream != null && !try(length(stream.exclude) + length(flatten([for names in values(stream.exclude) : try(tolist(names), [])])) <= 1000, false)]) == 0
    error_message = "metric_streams exclude allows at most 1,000 names, namespaces and metrics together. Invalid keys: ${join(", ", [for key, stream in var.metric_streams : key if stream != null && !try(length(stream.exclude) + length(flatten([for names in values(stream.exclude) : try(tolist(names), [])])) <= 1000, false)])}."
  }

  validation {
    condition     = length([for key, stream in var.metric_streams : key if stream != null && !try(contains(["json", "opentelemetry1.0", "opentelemetry0.7"], stream.output_format), false)]) == 0
    error_message = "metric_streams output_format must be json, opentelemetry1.0 or opentelemetry0.7. Invalid keys: ${join(", ", [for key, stream in var.metric_streams : key if stream != null && !try(contains(["json", "opentelemetry1.0", "opentelemetry0.7"], stream.output_format), false)])}."
  }

  validation {
    condition     = length([for key, stream in var.metric_streams : key if stream != null && !try(length(stream.additional_statistics) <= 100, false)]) == 0
    error_message = "metric_streams additional_statistics allows at most 100 entries. Invalid keys: ${join(", ", [for key, stream in var.metric_streams : key if stream != null && !try(length(stream.additional_statistics) <= 100, false)])}."
  }

  validation {
    condition     = length(flatten([for key, stream in var.metric_streams : try([for index, entry in stream.additional_statistics : "${key}: ${index}" if !try(length(entry.namespace) > 0 && length(entry.metric_names) >= 1 && length(entry.metric_names) <= 100 && length(entry.statistics) >= 1 && length(entry.statistics) <= 20, false)], [])])) == 0
    error_message = "Each entry of additional_statistics in metric_streams needs a namespace, 1 to 100 metric_names and 1 to 20 statistics. Entries are counted from 0. Invalid: ${join(", ", flatten([for key, stream in var.metric_streams : try([for index, entry in stream.additional_statistics : "${key}: ${index}" if !try(length(entry.namespace) > 0 && length(entry.metric_names) >= 1 && length(entry.metric_names) <= 100 && length(entry.statistics) >= 1 && length(entry.statistics) <= 20, false)], [])]))}."
  }

  validation {
    condition     = length(flatten([for key, stream in var.metric_streams : try([for index, entry in stream.additional_statistics : "${key}: ${index}" if !try(stream.output_format == "json" || alltrue([for statistic in entry.statistics : can(regex("^p[0-9]", statistic))]), false)], [])])) == 0
    error_message = "additional_statistics in metric_streams allows only percentiles such as p99 with OpenTelemetry. Use output_format = json for the others. Entries are counted from 0. Invalid: ${join(", ", flatten([for key, stream in var.metric_streams : try([for index, entry in stream.additional_statistics : "${key}: ${index}" if !try(stream.output_format == "json" || alltrue([for statistic in entry.statistics : can(regex("^p[0-9]", statistic))]), false)], [])]))}."
  }

  validation {
    condition     = length(flatten([for key, stream in var.metric_streams : try([for index, entry in stream.additional_statistics : "${key}: ${index}" if !try(length(stream.include) == 0 || (contains(keys(stream.include), entry.namespace) && (length(stream.include[entry.namespace]) == 0 || length(setsubtract(entry.metric_names, stream.include[entry.namespace])) == 0)), false)], [])])) == 0
    error_message = "additional_statistics in metric_streams has metrics that include does not send. Entries are counted from 0. Invalid: ${join(", ", flatten([for key, stream in var.metric_streams : try([for index, entry in stream.additional_statistics : "${key}: ${index}" if !try(length(stream.include) == 0 || (contains(keys(stream.include), entry.namespace) && (length(stream.include[entry.namespace]) == 0 || length(setsubtract(entry.metric_names, stream.include[entry.namespace])) == 0)), false)], [])]))}."
  }

  validation {
    condition     = length([for key, stream in var.metric_streams : key if stream != null && !try(stream.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", stream.permissions_boundary_arn)), false)]) == 0
    error_message = "metric_streams permissions_boundary_arn must be the ARN of an IAM policy. Invalid keys: ${join(", ", [for key, stream in var.metric_streams : key if stream != null && !try(stream.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", stream.permissions_boundary_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for key, stream in var.metric_streams : stream == null || try(alltrue([for arn in stream.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && length(distinct(stream.managed_policy_arns)) == length(stream.managed_policy_arns), false)])
    error_message = "metric_streams managed_policy_arns must be ARNs of IAM policies, each only once. Invalid keys: ${join(", ", [for key, stream in var.metric_streams : key if !(stream == null || try(alltrue([for arn in stream.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && length(distinct(stream.managed_policy_arns)) == length(stream.managed_policy_arns), false))])}."
  }
}

variable "alarms" {
  description = "Alarms for metric streams, off by default: set create = true. disabled and thresholds use the alarm keys <stream>_publish_errors. A threshold is the share of updates that may fail, from 0 to below 1, and 0 by default."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(local.alarm_keys, key)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for key in var.alarms.disabled : key if !contains(local.alarm_keys, key)])}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(local.alarm_keys, key)])
    error_message = "alarms.thresholds has unknown keys: ${join(", ", [for key in keys(var.alarms.thresholds) : key if !contains(local.alarm_keys, key)])}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : try(value >= 0 && value < 1, false)])
    error_message = "alarms.thresholds must be from 0 to below 1. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if !try(value >= 0 && value < 1, false)])}."
  }
}
