variable "application" {
  description = "Application label. Used in the rendered name <application>-<environment>-<name> and the Application tag."
  type        = string
  nullable    = false

  validation {
    condition     = length(var.application) > 0
    error_message = "application must be non-empty."
  }

  validation {
    condition     = !can(regex("[:*]", var.application))
    error_message = "application ${jsonencode(var.application)} must not contain \":\" or \"*\". Child names (metric and subscription filter names) follow the AWS pattern [^:*]*."
  }

  validation {
    condition     = can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]*$", var.application))
    error_message = "application ${jsonencode(var.application)} may contain only letters, digits, spaces and _ . / = + - @; no control characters (the CloudWatch Logs tag value character set; application reaches the Name and Application tags)."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Component name. Used in the rendered name <application>-<environment>-<name>, the Name tag and child resource names. The log group itself is named by log_group_name."
  type        = string
  nullable    = false

  validation {
    condition     = length(var.name) > 0
    error_message = "name must be non-empty."
  }

  validation {
    condition     = !can(regex("[:*]", var.name))
    error_message = "name ${jsonencode(var.name)} must not contain \":\" or \"*\". Child names (metric and subscription filter names) follow the AWS pattern [^:*]*."
  }

  validation {
    condition     = can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]*$", var.name))
    error_message = "name ${jsonencode(var.name)} may contain only letters, digits, spaces and _ . / = + - @; no control characters (the CloudWatch Logs tag value character set; name reaches the Name tag)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 256
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters; the limit is 256 (the Name tag value limit)."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource. Governance tags (Application, Environment, Name, ManagedBy) are merged last and cannot be overridden."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (a log group takes 50 tags, 4 are governance tags, and provider default_tags count against the same 50). Got ${length(var.tags)}."
  }

  validation {
    condition = alltrue([
      for key, value in var.tags :
      can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))
    ])
    error_message = "tags keys must be 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -. Invalid entries: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "log_group_name" {
  description = "Log group name, fixed by the calling service (for example /aws/lambda/<function>). 1 to 512 characters of A-Z a-z 0-9 . - _ / #, not starting with aws/. Changing it replaces the log group and deletes its data."
  type        = string
  nullable    = false

  validation {
    condition     = length(var.log_group_name) >= 1 && length(var.log_group_name) <= 512 && can(regex("^[._/#A-Za-z0-9-]+$", var.log_group_name)) && !startswith(var.log_group_name, "aws/")
    error_message = "log_group_name must be 1 to 512 characters of A-Z a-z 0-9 . - _ / # and must not start with aws/. Got \"${var.log_group_name}\" (${length(var.log_group_name)} characters)."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the log group and the anomaly detector. Required. CloudWatch Logs takes the key ARN only (no key ID, no alias); single-Region (key/<uuid>) and multi-Region (key/mrk-<32 hex>) key ARNs are accepted; the key must be symmetric and in the same account, Region and partition. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = length(var.kms_key_arn) <= 256 && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key-id>, where <key-id> is a 36-character key ID or mrk-<32 hex> for a multi-Region key; at most 256 characters). Key IDs, aliases and AWS managed keys are not accepted. Got \"${var.kms_key_arn}\"."
  }
}

variable "retention_in_days" {
  description = "Days to keep log events. 0 means never expire (no cost cap). Ignored for the DELIVERY class, whose retention AWS fixes. An account-level retention policy overrides this value."
  type        = number
  default     = 7
  nullable    = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.retention_in_days)
    error_message = "retention_in_days must be one of 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653. Got ${var.retention_in_days}."
  }
}

variable "log_group_class" {
  description = "Log class: STANDARD, INFREQUENT_ACCESS or DELIVERY. Read at create time only; to change it, run terraform apply -replace on the log group (this deletes its data). Metric filters, subscription filters, the field index policy and the anomaly detector need STANDARD."
  type        = string
  default     = "STANDARD"
  nullable    = false

  validation {
    condition     = contains(["STANDARD", "INFREQUENT_ACCESS", "DELIVERY"], var.log_group_class)
    error_message = "log_group_class must be STANDARD, INFREQUENT_ACCESS or DELIVERY. Got \"${var.log_group_class}\". ESSENTIALS is an AWS value that hashicorp/aws 6.75.0 does not accept yet."
  }
}

variable "protection" {
  description = "Deletion safeguards. deletion_protection_enabled blocks DeleteLogGroup in AWS; skip_destroy removes the log group from state on destroy and leaves it in AWS."
  type = object({
    deletion_protection_enabled = optional(bool, false)
    skip_destroy                = optional(bool, false)
  })
  default  = {}
  nullable = false
}

variable "producers" {
  description = "AWS services that write to this log group (for example delivery.logs.amazonaws.com). The module writes one log-group-scoped resource policy granting logs:CreateLogStream and logs:PutLogEvents, scoped by aws:SourceAccount and aws:SourceArn. Key is the statement Sid suffix: lowercase letters and digits."
  type = map(object({
    service         = string
    source_accounts = optional(list(string), [])
    source_arns     = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.producers) : can(regex("^[a-z][a-z0-9]{0,31}$", key))])
    error_message = "producers keys must match ^[a-z][a-z0-9]{0,31}$ (they become IAM Sids, which allow only letters and digits). Invalid: ${join(", ", [for key in keys(var.producers) : key if !can(regex("^[a-z][a-z0-9]{0,31}$", key))])}."
  }

  validation {
    condition     = alltrue([for producer in values(var.producers) : can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", producer.service))])
    error_message = "producers[*].service must be an AWS service principal such as delivery.logs.amazonaws.com. Invalid: ${join(", ", [for key, producer in var.producers : "${key}=${producer.service}" if !can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", producer.service))])}."
  }

  validation {
    condition     = alltrue([for producer in values(var.producers) : length(producer.source_accounts) + length(producer.source_arns) > 0])
    error_message = "Each producer needs at least one entry in source_accounts or source_arns (confused-deputy protection). Missing on: ${join(", ", [for key, producer in var.producers : key if length(producer.source_accounts) + length(producer.source_arns) == 0])}."
  }

  validation {
    condition     = alltrue(flatten([for producer in values(var.producers) : [for account in producer.source_accounts : can(regex("^[0-9]{12}$", account))]]))
    error_message = "producers[*].source_accounts entries must be 12-digit account IDs. Invalid: ${join(", ", flatten([for producer in values(var.producers) : [for account in producer.source_accounts : account if !can(regex("^[0-9]{12}$", account))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for producer in values(var.producers) : [for arn in producer.source_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]*:.+$", arn))]]))
    error_message = "producers[*].source_arns entries must be ARNs (arn:<partition>:<service>:<region>:<account>:<resource>). Invalid: ${join(", ", flatten([for producer in values(var.producers) : [for arn in producer.source_arns : arn if !can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]*:.+$", arn))]]))}."
  }
}

variable "log_streams" {
  description = "Log stream names to pre-create, for consumers that need a named stream. Each 1 to 512 characters without : or *."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for stream in var.log_streams : length(stream) >= 1 && length(stream) <= 512 && !can(regex("[:*]", stream))])
    error_message = "log_streams entries must be 1 to 512 characters without \":\" or \"*\". Invalid: ${join(", ", [for stream in var.log_streams : "\"${stream}\"" if !(length(stream) >= 1 && length(stream) <= 512 && !can(regex("[:*]", stream)))])}."
  }
}

variable "metric_filters" {
  description = "Metric filters keyed by a stable key; each is named <application>-<environment>-<name>-<key>. Needs log_group_class STANDARD. At most 100. Feed metric_namespace and metric_name to the alarm module."
  type = map(object({
    pattern                   = string
    metric_name               = string
    metric_namespace          = string
    metric_value              = string
    default_value             = optional(number, null)
    dimensions                = optional(map(string), {})
    unit                      = optional(string, "None")
    apply_on_transformed_logs = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.metric_filters) : can(regex("^[a-z][a-z0-9_]{0,63}$", key))])
    error_message = "metric_filters keys must match ^[a-z][a-z0-9_]{0,63}$. Invalid: ${join(", ", [for key in keys(var.metric_filters) : key if !can(regex("^[a-z][a-z0-9_]{0,63}$", key))])}."
  }

  validation {
    condition     = length(var.metric_filters) <= 100
    error_message = "metric_filters allows at most 100 entries per log group (AWS quota, not adjustable). Got ${length(var.metric_filters)}."
  }

  validation {
    condition     = alltrue([for filter in values(var.metric_filters) : length(filter.pattern) <= 1024])
    error_message = "metric_filters[*].pattern must be at most 1024 characters. Too long: ${join(", ", [for key, filter in var.metric_filters : key if length(filter.pattern) > 1024])}."
  }

  validation {
    condition     = alltrue([for filter in values(var.metric_filters) : can(regex("^[^:*$]{1,255}$", filter.metric_name)) && can(regex("^[^:*$]{1,255}$", filter.metric_namespace))])
    error_message = "metric_filters[*].metric_name and metric_namespace must be 1 to 255 characters without \":\", \"*\" or \"$\". Invalid: ${join(", ", [for key, filter in var.metric_filters : key if !(can(regex("^[^:*$]{1,255}$", filter.metric_name)) && can(regex("^[^:*$]{1,255}$", filter.metric_namespace)))])}."
  }

  validation {
    condition     = alltrue([for filter in values(var.metric_filters) : length(filter.metric_value) >= 1 && length(filter.metric_value) <= 100])
    error_message = "metric_filters[*].metric_value must be 1 to 100 characters. Invalid: ${join(", ", [for key, filter in var.metric_filters : key if length(filter.metric_value) < 1 || length(filter.metric_value) > 100])}."
  }

  validation {
    condition     = alltrue([for filter in values(var.metric_filters) : length(filter.dimensions) <= 3])
    error_message = "metric_filters[*].dimensions allows at most 3 entries. Too many: ${join(", ", [for key, filter in var.metric_filters : "${key} (${length(filter.dimensions)})" if length(filter.dimensions) > 3])}."
  }

  validation {
    condition     = alltrue(flatten([for filter in values(var.metric_filters) : [for dimension in keys(filter.dimensions) : length(dimension) >= 1 && length(dimension) <= 255]]))
    error_message = "metric_filters[*].dimensions keys (dimension names) must be 1 to 255 characters. Invalid: ${join(", ", flatten([for key, filter in var.metric_filters : [for dimension in keys(filter.dimensions) : "${key} (${length(dimension)})" if length(dimension) < 1 || length(dimension) > 255]]))}."
  }

  validation {
    condition     = alltrue(flatten([for filter in values(var.metric_filters) : [for selector in values(filter.dimensions) : length(selector) >= 1 && length(selector) <= 255]]))
    error_message = "metric_filters[*].dimensions values (field selectors such as $.route) must be 1 to 255 characters. Invalid: ${join(", ", flatten([for key, filter in var.metric_filters : [for dimension, selector in filter.dimensions : "${key}.${substr(dimension, 0, 40)} (${length(selector)})" if length(selector) < 1 || length(selector) > 255]]))}."
  }

  validation {
    condition     = alltrue([for filter in values(var.metric_filters) : length(filter.dimensions) == 0 || filter.default_value == null])
    error_message = "metric_filters[*] cannot set both dimensions and default_value (AWS rejects the combination). Both set on: ${join(", ", [for key, filter in var.metric_filters : key if length(filter.dimensions) > 0 && filter.default_value != null])}."
  }

  validation {
    condition = alltrue([
      for filter in values(var.metric_filters) : contains([
        "Seconds", "Microseconds", "Milliseconds", "Bytes", "Kilobytes", "Megabytes", "Gigabytes", "Terabytes",
        "Bits", "Kilobits", "Megabits", "Gigabits", "Terabits", "Percent", "Count",
        "Bytes/Second", "Kilobytes/Second", "Megabytes/Second", "Gigabytes/Second", "Terabytes/Second",
        "Bits/Second", "Kilobits/Second", "Megabits/Second", "Gigabits/Second", "Terabits/Second",
        "Count/Second", "None",
      ], filter.unit)
    ])
    error_message = "metric_filters[*].unit must be one of Seconds, Microseconds, Milliseconds, Bytes, Kilobytes, Megabytes, Gigabytes, Terabytes, Bits, Kilobits, Megabits, Gigabits, Terabits, Percent, Count, Bytes/Second, Kilobytes/Second, Megabytes/Second, Gigabytes/Second, Terabytes/Second, Bits/Second, Kilobits/Second, Megabits/Second, Gigabits/Second, Terabits/Second, Count/Second, None. Invalid: ${join(", ", [for key, filter in var.metric_filters : "${key}=${filter.unit}" if !contains(["Seconds", "Microseconds", "Milliseconds", "Bytes", "Kilobytes", "Megabytes", "Gigabytes", "Terabytes", "Bits", "Kilobits", "Megabits", "Gigabits", "Terabits", "Percent", "Count", "Bytes/Second", "Kilobytes/Second", "Megabytes/Second", "Gigabytes/Second", "Terabytes/Second", "Bits/Second", "Kilobits/Second", "Megabits/Second", "Gigabits/Second", "Terabits/Second", "Count/Second", "None"], filter.unit)])}."
  }

  validation {
    condition     = length(var.metric_filters) == 0 || var.log_group_class == "STANDARD"
    error_message = "metric_filters needs log_group_class = \"STANDARD\". Got log_group_class = \"${var.log_group_class}\" with ${length(var.metric_filters)} metric filter(s)."
  }
}

variable "subscription_filters" {
  description = "Subscription filters keyed by a stable key; each is named <application>-<environment>-<name>-<key>. destination_arn is a Kinesis stream, Firehose stream, Lambda function or CloudWatch Logs destination. role_arn is required for Kinesis and Firehose and must be null for Lambda and Logs destinations. Kinesis, Firehose and Lambda destinations must be in the caller's account; a Logs destination must be in the log group's Region. distribution applies to Kinesis destinations only. Needs log_group_class STANDARD. At most 5."
  type = map(object({
    destination_arn           = string
    filter_pattern            = optional(string, "")
    role_arn                  = optional(string, null)
    distribution              = optional(string, null)
    emit_system_fields        = optional(list(string), null)
    apply_on_transformed_logs = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.subscription_filters) : can(regex("^[a-z][a-z0-9_]{0,63}$", key))])
    error_message = "subscription_filters keys must match ^[a-z][a-z0-9_]{0,63}$. Invalid: ${join(", ", [for key in keys(var.subscription_filters) : key if !can(regex("^[a-z][a-z0-9_]{0,63}$", key))])}."
  }

  validation {
    condition     = length(var.subscription_filters) <= 5
    error_message = "subscription_filters allows at most 5 entries per log group (AWS quota). Got ${length(var.subscription_filters)}."
  }

  validation {
    condition = alltrue([
      for filter in values(var.subscription_filters) :
      can(regex("^arn:aws[a-z-]*:(kinesis:[a-z0-9-]+:[0-9]{12}:stream/.+|firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/.+|lambda:[a-z0-9-]+:[0-9]{12}:function:.+|logs:[a-z0-9-]+:[0-9]{12}:destination:.+)$", filter.destination_arn))
    ])
    error_message = "subscription_filters[*].destination_arn must be a Kinesis stream (...:kinesis:...:stream/...), Firehose stream (...:firehose:...:deliverystream/...), Lambda function (...:lambda:...:function:...) or Logs destination (...:logs:...:destination:...) ARN. Invalid: ${join(", ", [for key, filter in var.subscription_filters : "${key}=${filter.destination_arn}" if !can(regex("^arn:aws[a-z-]*:(kinesis:[a-z0-9-]+:[0-9]{12}:stream/.+|firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/.+|lambda:[a-z0-9-]+:[0-9]{12}:function:.+|logs:[a-z0-9-]+:[0-9]{12}:destination:.+)$", filter.destination_arn))])}."
  }

  validation {
    condition     = alltrue([for filter in values(var.subscription_filters) : length(filter.filter_pattern) <= 1024])
    error_message = "subscription_filters[*].filter_pattern must be at most 1024 characters. Too long: ${join(", ", [for key, filter in var.subscription_filters : key if length(filter.filter_pattern) > 1024])}."
  }

  validation {
    condition     = alltrue([for filter in values(var.subscription_filters) : filter.distribution == null ? true : contains(["Random", "ByLogStream"], filter.distribution)])
    error_message = "subscription_filters[*].distribution must be null, Random or ByLogStream. Invalid: ${join(", ", [for key, filter in var.subscription_filters : "${key}=${filter.distribution}" if filter.distribution != null && !contains(["Random", "ByLogStream"], coalesce(filter.distribution, "Random"))])}."
  }

  validation {
    condition = alltrue(flatten([
      for filter in values(var.subscription_filters) :
      [for field in(filter.emit_system_fields == null ? [] : filter.emit_system_fields) : contains(["@aws.account", "@aws.region", "@source.log"], field)]
    ]))
    error_message = "subscription_filters[*].emit_system_fields entries must be @aws.account, @aws.region or @source.log. Invalid: ${join(", ", flatten([for key, filter in var.subscription_filters : [for field in(filter.emit_system_fields == null ? [] : filter.emit_system_fields) : "${key}=${field}" if !contains(["@aws.account", "@aws.region", "@source.log"], field)]]))}."
  }

  validation {
    condition     = alltrue([for filter in values(var.subscription_filters) : filter.role_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", filter.role_arn))])
    error_message = "subscription_filters[*].role_arn must be null or an IAM role ARN (arn:<partition>:iam::<account>:role/<name>). Invalid: ${join(", ", [for key, filter in var.subscription_filters : key if filter.role_arn != null && !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", filter.role_arn))])}."
  }

  validation {
    condition = alltrue([
      for filter in values(var.subscription_filters) :
      can(regex("^arn:aws[a-z-]*:(kinesis|firehose):", filter.destination_arn)) ? filter.role_arn != null : filter.role_arn == null
    ])
    error_message = "subscription_filters[*].role_arn is required for Kinesis and Firehose destinations and must be null for Lambda and Logs destinations. Wrong on: ${join(", ", [for key, filter in var.subscription_filters : "${key} (${try(split(":", filter.destination_arn)[2], "unrecognised")} destination, role_arn ${filter.role_arn == null ? "not given" : "given"})" if(can(regex("^arn:aws[a-z-]*:(kinesis|firehose):", filter.destination_arn)) ? filter.role_arn == null : filter.role_arn != null)])}."
  }

  validation {
    condition     = length(var.subscription_filters) == 0 || var.log_group_class == "STANDARD"
    error_message = "subscription_filters needs log_group_class = \"STANDARD\". Got log_group_class = \"${var.log_group_class}\" with ${length(var.subscription_filters)} subscription filter(s)."
  }
}

variable "data_protection" {
  description = "Data protection (masking) policy, off by default. data_identifiers lists managed identifier ARNs (arn:aws:dataprotection::aws:data-identifier/<Name>) or keys of custom_data_identifiers (name => regex). The module renders an audit and a deidentify statement over the same identifiers. Masks only events ingested after the policy exists."
  type = object({
    create           = optional(bool, false)
    description      = optional(string, null)
    data_identifiers = optional(list(string), [])
    audit_destinations = optional(object({
      cloudwatch_logs_log_group = optional(string, null)
      firehose_delivery_stream  = optional(string, null)
      s3_bucket                 = optional(string, null)
    }), {})
    custom_data_identifiers = optional(map(string), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.data_protection.create || length(var.data_protection.data_identifiers) >= 1
    error_message = "data_protection.data_identifiers needs at least one entry when data_protection.create is true."
  }

  validation {
    condition = alltrue([
      for identifier in var.data_protection.data_identifiers :
      contains(keys(var.data_protection.custom_data_identifiers), identifier) || can(regex("^arn:aws[a-z-]*:dataprotection::aws:data-identifier/.+$", identifier))
    ])
    error_message = "data_protection.data_identifiers entries must be a managed identifier ARN (arn:aws:dataprotection::aws:data-identifier/<Name>) or a key of custom_data_identifiers. Invalid: ${join(", ", [for identifier in var.data_protection.data_identifiers : identifier if !(contains(keys(var.data_protection.custom_data_identifiers), identifier) || can(regex("^arn:aws[a-z-]*:dataprotection::aws:data-identifier/.+$", identifier)))])}."
  }

  validation {
    condition     = length(var.data_protection.custom_data_identifiers) <= 10
    error_message = "data_protection.custom_data_identifiers allows at most 10 entries. Got ${length(var.data_protection.custom_data_identifiers)}."
  }

  validation {
    condition     = alltrue([for key, pattern in var.data_protection.custom_data_identifiers : can(regex("^[a-z][a-z0-9_]{0,63}$", key)) && length(pattern) >= 1 && length(pattern) <= 200])
    error_message = "data_protection.custom_data_identifiers keys must match ^[a-z][a-z0-9_]{0,63}$ and each regex must be 1 to 200 characters. Invalid: ${join(", ", [for key, pattern in var.data_protection.custom_data_identifiers : key if !(can(regex("^[a-z][a-z0-9_]{0,63}$", key)) && length(pattern) >= 1 && length(pattern) <= 200)])}."
  }
}

variable "index_policy" {
  description = "Field index policy, off by default. fields maps a log field name (at most 100 characters) to its type, FIELD_INDEX or FACET. 1 to 20 fields. Needs log_group_class STANDARD."
  type = object({
    create = optional(bool, false)
    fields = optional(map(object({
      type = optional(string, "FIELD_INDEX")
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.index_policy.create || (length(var.index_policy.fields) >= 1 && length(var.index_policy.fields) <= 20)
    error_message = "index_policy.fields needs 1 to 20 entries when index_policy.create is true. Got ${length(var.index_policy.fields)}."
  }

  validation {
    condition     = alltrue([for field in keys(var.index_policy.fields) : length(field) >= 1 && length(field) <= 100])
    error_message = "index_policy.fields names must be 1 to 100 characters. Invalid length: ${join(", ", [for field in keys(var.index_policy.fields) : "${jsonencode(substr(field, 0, 40))} (${length(field)})" if length(field) < 1 || length(field) > 100])}."
  }

  validation {
    condition     = alltrue([for field in values(var.index_policy.fields) : contains(["FIELD_INDEX", "FACET"], field.type)])
    error_message = "index_policy.fields[*].type must be FIELD_INDEX or FACET. Invalid: ${join(", ", [for name, field in var.index_policy.fields : "${name}=${field.type}" if !contains(["FIELD_INDEX", "FACET"], field.type)])}."
  }

  validation {
    condition     = !var.index_policy.create || var.log_group_class == "STANDARD"
    error_message = "index_policy needs log_group_class = \"STANDARD\". Got log_group_class = \"${var.log_group_class}\"."
  }
}

variable "anomaly_detector" {
  description = "Log anomaly detector, off by default. Encrypted with kms_key_arn; the key cannot change later without replacing the detector. Its key policy statements are listed in the README. Needs log_group_class STANDARD."
  type = object({
    create               = optional(bool, false)
    enabled              = optional(bool, true)
    visibility_days      = optional(number, null)
    evaluation_frequency = optional(string, null)
    filter_pattern       = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.anomaly_detector.visibility_days == null ? true : (var.anomaly_detector.visibility_days >= 7 && var.anomaly_detector.visibility_days <= 90 && floor(var.anomaly_detector.visibility_days) == var.anomaly_detector.visibility_days)
    error_message = "anomaly_detector.visibility_days must be null or a whole number from 7 to 90. Got ${coalesce(var.anomaly_detector.visibility_days, 0)}."
  }

  validation {
    condition     = var.anomaly_detector.evaluation_frequency == null ? true : contains(["ONE_MIN", "FIVE_MIN", "TEN_MIN", "FIFTEEN_MIN", "THIRTY_MIN", "ONE_HOUR"], var.anomaly_detector.evaluation_frequency)
    error_message = "anomaly_detector.evaluation_frequency must be null or one of ONE_MIN, FIVE_MIN, TEN_MIN, FIFTEEN_MIN, THIRTY_MIN, ONE_HOUR. Got \"${coalesce(var.anomaly_detector.evaluation_frequency, "null")}\"."
  }

  validation {
    condition     = var.anomaly_detector.filter_pattern == null ? true : length(var.anomaly_detector.filter_pattern) <= 1024
    error_message = "anomaly_detector.filter_pattern must be at most 1024 characters. Got ${var.anomaly_detector.filter_pattern == null ? 0 : length(var.anomaly_detector.filter_pattern)}."
  }

  validation {
    condition     = !var.anomaly_detector.create || length("${var.application}-${var.environment}-${var.name}") <= 248
    error_message = "With anomaly_detector.create the rendered name <application>-<environment>-<name> may be at most 248 characters, because -anomaly is appended for the detector name and Name tag (limit 256). Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }

  validation {
    condition     = !var.anomaly_detector.create || var.log_group_class == "STANDARD"
    error_message = "anomaly_detector needs log_group_class = \"STANDARD\". Got log_group_class = \"${var.log_group_class}\"."
  }
}
