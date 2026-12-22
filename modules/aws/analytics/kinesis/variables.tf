variable "application" {
  description = "Application label. First part of the stream name <application>-<environment>-<name> and the Application tag."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, underscores, periods or hyphens (^[A-Za-z0-9_.-]+$), the Kinesis stream name character set."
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
  description = "Stream name suffix. The stream is named <application>-<environment>-<name>, at most 128 characters, never truncated. Changing it replaces the stream and loses its data."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, underscores, periods or hyphens (^[A-Za-z0-9_.-]+$), the Kinesis stream name character set."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 128
    error_message = "The stream name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 128 characters for <application>-<environment>-<name>; the module does not truncate it."
  }
}

variable "tags" {
  description = "Caller tags merged under the mandatory tags (Application, Environment, Name, ManagedBy), which always win. At most 46 distinct keys counting the 4 governance tags; provider default_tags count against the same 50-tag limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} distinct keys with the 4 governance tags. Allowed: at most 46 (AWS allows 50 tags per resource; leave room for the stack's default_tags)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed KMS key that encrypts the stream (encryption_type KMS). Required. Create the key with security/kms at the root of your stack and pass its arn. Aliases are not accepted. The key must be enabled, customer managed, SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT and in the caller's account; the module checks this at plan."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "capacity" {
  description = "Capacity mode. mode = on_demand (default) scales automatically and takes no shard_count. mode = provisioned needs shard_count, a whole number >= 1; changing shard_count reshards the stream. AWS allows two mode switches per stream per 24 hours."
  type = object({
    mode        = optional(string, "on_demand")
    shard_count = optional(number, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["on_demand", "provisioned"], var.capacity.mode)
    error_message = "capacity.mode is \"${var.capacity.mode}\". Allowed values: on_demand, provisioned."
  }

  validation {
    condition     = var.capacity.mode == "on_demand" ? var.capacity.shard_count == null : true
    error_message = "capacity.shard_count is ${var.capacity.shard_count == null ? "null" : var.capacity.shard_count} with capacity.mode = \"${var.capacity.mode}\". Allowed: shard_count = null when mode is on_demand; set mode = \"provisioned\" to fix the shard count."
  }

  validation {
    condition     = var.capacity.mode == "provisioned" ? (var.capacity.shard_count == null ? false : var.capacity.shard_count >= 1 && floor(var.capacity.shard_count) == var.capacity.shard_count) : true
    error_message = "capacity.shard_count is ${var.capacity.shard_count == null ? "null" : var.capacity.shard_count} with capacity.mode = \"${var.capacity.mode}\". Allowed: a whole number >= 1 when mode is provisioned."
  }
}

variable "stream" {
  description = "Stream settings. Retention is fixed at 24 hours and is not an input (extended retention is a paid option the module does not offer). max_record_size_in_kib: null (AWS default, 1024) or 1024 to 10240. shard_level_metrics: subset of the seven Kinesis shard-level metrics (ALL is rejected). enforce_consumer_deletion: deregister every consumer, including ones this module does not own, when the stream is destroyed."
  type = object({
    max_record_size_in_kib    = optional(number, null)
    shard_level_metrics       = optional(set(string), [])
    enforce_consumer_deletion = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.stream.max_record_size_in_kib == null ? true : var.stream.max_record_size_in_kib >= 1024 && var.stream.max_record_size_in_kib <= 10240 && floor(var.stream.max_record_size_in_kib) == var.stream.max_record_size_in_kib
    error_message = "stream.max_record_size_in_kib is ${var.stream.max_record_size_in_kib == null ? "null" : var.stream.max_record_size_in_kib}. Allowed: null or a whole number from 1024 to 10240."
  }

  validation {
    condition = alltrue([
      for metric in var.stream.shard_level_metrics : contains([
        "IncomingBytes", "IncomingRecords", "OutgoingBytes", "OutgoingRecords",
        "WriteProvisionedThroughputExceeded", "ReadProvisionedThroughputExceeded", "IteratorAgeMilliseconds",
      ], metric)
    ])
    error_message = "stream.shard_level_metrics has invalid entries ${jsonencode([
      for metric in var.stream.shard_level_metrics : metric if !contains([
        "IncomingBytes", "IncomingRecords", "OutgoingBytes", "OutgoingRecords",
        "WriteProvisionedThroughputExceeded", "ReadProvisionedThroughputExceeded", "IteratorAgeMilliseconds",
      ], metric)
    ])}. Allowed: IncomingBytes, IncomingRecords, OutgoingBytes, OutgoingRecords, WriteProvisionedThroughputExceeded, ReadProvisionedThroughputExceeded, IteratorAgeMilliseconds (ALL is not accepted)."
  }
}

variable "producer_role_arns" {
  description = "Map of stable label to IAM role ARN in this account and partition. Each role gets the Producers statement of the stream resource policy (DescribeStreamSummary, ListShards, PutRecord, PutRecords). Attach producer_policy_json to the role for the kms:GenerateDataKey it needs."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.producer_role_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([A-Za-z0-9+=,.@_-]+/)*[A-Za-z0-9+=,.@_-]{1,64}$", arn))])
    error_message = "producer_role_arns has values that are not IAM role ARNs: ${jsonencode([for key, arn in var.producer_role_arns : "${key} = ${coalesce(arn, "null")}" if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([A-Za-z0-9+=,.@_-]+/)*[A-Za-z0-9+=,.@_-]{1,64}$", arn))])}. Allowed: arn:<partition>:iam::<12-digit account>:role/<optional path/><name>."
  }
}

variable "consumer_role_arns" {
  description = "Map of stable label to IAM role ARN in this account and partition. Each role gets the Consumers statement of the stream resource policy (DescribeStreamSummary, ListShards, GetRecords, GetShardIterator), for shared-throughput readers. Attach consumer_policy_json to the role for the kms:Decrypt it needs."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.consumer_role_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([A-Za-z0-9+=,.@_-]+/)*[A-Za-z0-9+=,.@_-]{1,64}$", arn))])
    error_message = "consumer_role_arns has values that are not IAM role ARNs: ${jsonencode([for key, arn in var.consumer_role_arns : "${key} = ${coalesce(arn, "null")}" if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([A-Za-z0-9+=,.@_-]+/)*[A-Za-z0-9+=,.@_-]{1,64}$", arn))])}. Allowed: arn:<partition>:iam::<12-digit account>:role/<optional path/><name>."
  }
}

variable "consumers" {
  description = "Enhanced fan-out consumers owned by the module. The map key (^[a-z][a-z0-9_]{0,39}$) is the suffix of the consumer name <application>-<environment>-<name>-<key>, which must be at most 128 characters; at most 20. role_arns maps a stable label to an IAM role ARN in this account; those roles get a consumer resource policy (DescribeStreamConsumer, SubscribeToShard) and the EnhancedFanOutConsumers statement of the stream policy. All role maps together hold at most 100 entries."
  type = map(object({
    role_arns = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.consumers) : can(regex("^[a-z][a-z0-9_]{0,39}$", key))])
    error_message = "consumers keys ${jsonencode([for key in keys(var.consumers) : key if !can(regex("^[a-z][a-z0-9_]{0,39}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,39}$ (the key is the suffix of the consumer name)."
  }

  validation {
    condition     = alltrue([for key in keys(var.consumers) : length("${var.application}-${var.environment}-${var.name}-${key}") <= 128])
    error_message = "Consumer names ${jsonencode([for key in keys(var.consumers) : "${var.application}-${var.environment}-${var.name}-${key}" if length("${var.application}-${var.environment}-${var.name}-${key}") > 128])} are longer than 128 characters. Allowed: <application>-<environment>-<name>-<key> at most 128 characters; the module does not truncate it. Use a shorter consumers key or stream name."
  }

  validation {
    condition     = length(var.consumers) <= 20
    error_message = "consumers has ${length(var.consumers)} entries. Allowed: at most 20 enhanced fan-out consumers per stream."
  }

  validation {
    condition = alltrue(flatten([
      for consumer in values(var.consumers) : [
        for arn in values(consumer.role_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([A-Za-z0-9+=,.@_-]+/)*[A-Za-z0-9+=,.@_-]{1,64}$", arn))
      ]
    ]))
    error_message = "consumers role_arns has values that are not IAM role ARNs: ${jsonencode(flatten([
      for name, consumer in var.consumers : [
        for key, arn in consumer.role_arns : "${name}.${key} = ${coalesce(arn, "null")}" if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([A-Za-z0-9+=,.@_-]+/)*[A-Za-z0-9+=,.@_-]{1,64}$", arn))
      ]
    ]))}. Allowed: arn:<partition>:iam::<12-digit account>:role/<optional path/><name>."
  }

  validation {
    condition     = length(var.producer_role_arns) + length(var.consumer_role_arns) + sum(concat([0], [for consumer in values(var.consumers) : length(consumer.role_arns)])) <= 100
    error_message = "The role maps hold ${length(var.producer_role_arns) + length(var.consumer_role_arns) + sum(concat([0], [for consumer in values(var.consumers) : length(consumer.role_arns)]))} entries (producer_role_arns ${length(var.producer_role_arns)}, consumer_role_arns ${length(var.consumer_role_arns)}, consumers role_arns ${sum(concat([0], [for consumer in values(var.consumers) : length(consumer.role_arns)]))}). Allowed: at most 100 in total."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. thresholds overrides a default by key; iterator_age and <consumer>_millis_behind_latest are milliseconds, the *_success keys are ratios from 0 to 1. See the README for the keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN (arn:<partition>:sns:<region>:<12-digit account>:<topic>)."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(local.alarm_keys, key)])
    error_message = "alarms.thresholds has unknown keys ${jsonencode([for key in keys(var.alarms.thresholds) : key if !contains(local.alarm_keys, key)])}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(local.alarm_keys, key)])
    error_message = "alarms.disabled has unknown keys ${jsonencode([for key in var.alarms.disabled : key if !contains(local.alarm_keys, key)])}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition = alltrue([
      for key, value in var.alarms.thresholds : value == null ? false : (endswith(key, "_success") ? value >= 0 && value <= 1 : value >= 0)
    ])
    error_message = "alarms.thresholds has invalid values: ${join(", ", [
      for key, value in var.alarms.thresholds : "${key} = ${value == null ? "null" : value}"
      if value == null ? true : !(endswith(key, "_success") ? value >= 0 && value <= 1 : value >= 0)
    ])}. Allowed: a number >= 0; for put_record_success, put_records_success and get_records_success a ratio from 0 to 1."
  }
}
