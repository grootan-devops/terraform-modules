variable "application" {
  description = "Application name. First part of the topic name and the Application tag. Letters, digits, hyphen and underscore only; a period is not valid in an SNS topic name."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9A-Za-z_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: a non-empty string of letters, digits, hyphen and underscore (^[0-9A-Za-z_-]+$)."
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
  description = "Topic name part. The topic is named <application>-<environment>-<name>, with .fifo appended for a FIFO topic. Letters, digits, hyphen and underscore only. The name is never truncated."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9A-Za-z_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: a non-empty string of letters, digits, hyphen and underscore (^[0-9A-Za-z_-]+$)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= (var.fifo.enabled ? 251 : 256)
    error_message = "The rendered topic name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters (fifo.enabled = ${var.fifo.enabled}). Allowed: at most 256 for a standard topic and 251 for a FIFO topic, which gets the 5-character .fifo suffix."
  }
}

variable "tags" {
  description = "Caller tags merged under the mandatory tags (Application, Environment, Name, ManagedBy), which always win. At most 46 entries; provider default_tags count against the same 50-tag limit."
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

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed, symmetric KMS key that encrypts the topic. Required. SNS itself accepts a key ID, key ARN, alias or alias ARN; this module accepts only the key ARN or key ID. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "topic" {
  description = "Topic settings. maximum_message_size in bytes (1024 to 1048576), signature_version (1 = SHA1, 2 = SHA256) and tracing_config (PassThrough, or Active on a standard topic only)."
  type = object({
    maximum_message_size = optional(number, 262144)
    signature_version    = optional(number, 2)
    tracing_config       = optional(string, "PassThrough")
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.topic.maximum_message_size >= 1024 && var.topic.maximum_message_size <= 1048576 && floor(var.topic.maximum_message_size) == var.topic.maximum_message_size
    error_message = "topic.maximum_message_size is ${var.topic.maximum_message_size}. Allowed: a whole number of bytes from 1024 to 1048576."
  }

  validation {
    condition     = contains([1, 2], var.topic.signature_version)
    error_message = "topic.signature_version is ${var.topic.signature_version}. Allowed values: 1, 2."
  }

  validation {
    condition     = contains(["PassThrough", "Active"], var.topic.tracing_config)
    error_message = "topic.tracing_config is \"${var.topic.tracing_config}\". Allowed values: PassThrough, Active."
  }

  validation {
    condition     = !(var.fifo.enabled && var.topic.tracing_config == "Active")
    error_message = "topic.tracing_config is \"${var.topic.tracing_config}\" with fifo.enabled = ${var.fifo.enabled}. Allowed: Active only on a standard topic; use PassThrough on a FIFO topic."
  }

  validation {
    condition     = var.topic.maximum_message_size <= 262144 || length(var.subscriptions) <= 100
    error_message = "topic.maximum_message_size is ${var.topic.maximum_message_size} with ${length(var.subscriptions)} subscriptions. Allowed: a size above 262144 only on a topic with at most 100 subscriptions."
  }
}

variable "fifo" {
  description = "FIFO topic switch and settings. enabled = true creates a FIFO topic named <rendered_name>.fifo; changing it recreates the topic. content_based_deduplication, throughput_scope (Topic or MessageGroup; MessageGroup cannot be reverted) and archive_retention_days (1 to 365) apply only to a FIFO topic."
  type = object({
    enabled                     = optional(bool, false)
    content_based_deduplication = optional(bool, false)
    throughput_scope            = optional(string, null)
    archive_retention_days      = optional(number, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.fifo.enabled || (!var.fifo.content_based_deduplication && var.fifo.throughput_scope == null && var.fifo.archive_retention_days == null)
    error_message = "fifo.enabled is false but FIFO-only settings are set: content_based_deduplication = ${var.fifo.content_based_deduplication}, throughput_scope = ${jsonencode(var.fifo.throughput_scope)}, archive_retention_days = ${jsonencode(var.fifo.archive_retention_days)}. Allowed on a standard topic: false, null and null."
  }

  validation {
    condition     = var.fifo.archive_retention_days == null ? true : var.fifo.archive_retention_days >= 1 && var.fifo.archive_retention_days <= 365 && floor(var.fifo.archive_retention_days) == var.fifo.archive_retention_days
    error_message = "fifo.archive_retention_days is ${jsonencode(var.fifo.archive_retention_days)}. Allowed: null or a whole number of days from 1 to 365."
  }

  validation {
    condition     = var.fifo.throughput_scope == null ? true : contains(["Topic", "MessageGroup"], var.fifo.throughput_scope)
    error_message = "fifo.throughput_scope is ${jsonencode(var.fifo.throughput_scope)}. Allowed values: null, Topic, MessageGroup."
  }
}

variable "publishers" {
  description = "Service publishers, keyed by a stable alphanumeric key (it becomes part of the statement Sid). Each value is an S3 bucket ARN, a CloudWatch alarm ARN (a trailing alarm:* is allowed) or an AWS Backup vault ARN; the type comes from the ARN. The module writes one Allow SNS:Publish statement per publisher. S3 and Backup cannot publish to a FIFO topic."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.publishers) : can(regex("^[a-z][a-z0-9]{0,63}$", key))])
    error_message = "publishers keys ${jsonencode([for key in keys(var.publishers) : key if !can(regex("^[a-z][a-z0-9]{0,63}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9]{0,63}$ (lowercase letters and digits)."
  }

  validation {
    condition = alltrue([
      for arn in values(var.publishers) : anytrue([
        can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", arn)),
        can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:.+$", arn)),
        can(regex("^arn:aws[a-z-]*:backup:[a-z0-9-]+:[0-9]{12}:backup-vault:[A-Za-z0-9_.-]{2,50}$", arn)),
      ])
    ])
    error_message = "publishers entries with an unsupported ARN: ${join(", ", [
      for key, arn in var.publishers : "${key} = ${jsonencode(arn)}" if !anytrue([
        can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", arn)),
        can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:.+$", arn)),
        can(regex("^arn:aws[a-z-]*:backup:[a-z0-9-]+:[0-9]{12}:backup-vault:[A-Za-z0-9_.-]{2,50}$", arn)),
      ])
    ])}. Allowed: an S3 bucket ARN (arn:aws:s3:::<bucket>), a CloudWatch alarm ARN (arn:aws:cloudwatch:<region>:<account>:alarm:<name or *>) or a Backup vault ARN (arn:aws:backup:<region>:<account>:backup-vault:<name>)."
  }

  validation {
    condition     = !var.fifo.enabled || !anytrue([for arn in values(var.publishers) : can(regex("^arn:aws[a-z-]*:s3:", arn))])
    error_message = "S3 publishers ${jsonencode([for key, arn in var.publishers : key if can(regex("^arn:aws[a-z-]*:s3:", arn))])} are set on a FIFO topic. Allowed: S3 publishers only when fifo.enabled = false (S3 event notifications cannot target an SNS FIFO topic)."
  }

  validation {
    condition     = !var.fifo.enabled || !anytrue([for arn in values(var.publishers) : can(regex("^arn:aws[a-z-]*:backup:", arn))])
    error_message = "Backup publishers ${jsonencode([for key, arn in var.publishers : key if can(regex("^arn:aws[a-z-]*:backup:", arn))])} are set on a FIFO topic. Allowed: Backup publishers only when fifo.enabled = false (AWS Backup cannot notify an SNS FIFO topic)."
  }
}

variable "subscriptions" {
  description = "Subscriptions keyed by a stable key. endpoint_arn is an SQS queue ARN (queue name at most 80 characters including .fifo) or a Lambda function ARN in this account and Region; the protocol comes from the ARN. dead_letter_queue_arn (an SQS queue ARN) is required for SQS and optional for Lambda. raw_message_delivery applies to SQS only. filter_policy is a JSON string; filter_policy_scope (MessageAttributes or MessageBody) needs filter_policy."
  type = map(object({
    endpoint_arn          = string
    dead_letter_queue_arn = optional(string)
    raw_message_delivery  = optional(bool, false)
    filter_policy         = optional(string)
    filter_policy_scope   = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.subscriptions) : can(regex("^[a-z][a-z0-9_]{0,63}$", key))])
    error_message = "subscriptions keys ${jsonencode([for key in keys(var.subscriptions) : key if !can(regex("^[a-z][a-z0-9_]{0,63}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,63}$."
  }

  validation {
    condition = alltrue([
      for subscription in values(var.subscriptions) : anytrue([
        can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:([A-Za-z0-9_-]{1,80}|[A-Za-z0-9_-]{1,75}\\.fifo)$", subscription.endpoint_arn)),
        can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_$-]{1,128})?$", subscription.endpoint_arn)),
      ])
    ])
    error_message = "subscriptions with an unsupported endpoint_arn: ${join(", ", [
      for key, subscription in var.subscriptions : "${key} = ${jsonencode(subscription.endpoint_arn)}" if !anytrue([
        can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:([A-Za-z0-9_-]{1,80}|[A-Za-z0-9_-]{1,75}\\.fifo)$", subscription.endpoint_arn)),
        can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_$-]{1,128})?$", subscription.endpoint_arn)),
      ])
    ])}. Allowed: an SQS queue ARN (arn:aws:sqs:<region>:<account>:<queue>, queue name at most 80 characters including .fifo) or a Lambda function ARN (arn:aws:lambda:<region>:<account>:function:<name>[:<qualifier>])."
  }

  validation {
    condition = alltrue([
      for subscription in values(var.subscriptions) : subscription.dead_letter_queue_arn == null ? true : can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:([A-Za-z0-9_-]{1,80}|[A-Za-z0-9_-]{1,75}\\.fifo)$", subscription.dead_letter_queue_arn))
    ])
    error_message = "subscriptions with an unsupported dead_letter_queue_arn: ${join(", ", [
      for key, subscription in var.subscriptions : "${key} = ${jsonencode(subscription.dead_letter_queue_arn)}"
      if subscription.dead_letter_queue_arn == null ? false : !can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:([A-Za-z0-9_-]{1,80}|[A-Za-z0-9_-]{1,75}\\.fifo)$", subscription.dead_letter_queue_arn))
    ])}. Allowed: null or an SQS queue ARN (arn:aws:sqs:<region>:<account>:<queue>, queue name at most 80 characters including .fifo)."
  }

  validation {
    condition = alltrue([
      for subscription in values(var.subscriptions) : can(regex("^arn:aws[a-z-]*:sqs:", subscription.endpoint_arn)) ? subscription.dead_letter_queue_arn != null : true
    ])
    error_message = "SQS subscriptions without dead_letter_queue_arn: ${jsonencode([for key, subscription in var.subscriptions : key if can(regex("^arn:aws[a-z-]*:sqs:", subscription.endpoint_arn)) && subscription.dead_letter_queue_arn == null])}. Allowed: every SQS subscription sets dead_letter_queue_arn."
  }

  validation {
    condition = var.fifo.enabled || !anytrue([
      for subscription in values(var.subscriptions) : can(regex("^arn:aws[a-z-]*:sqs:", subscription.endpoint_arn)) && endswith(coalesce(subscription.endpoint_arn, "-"), ".fifo")
    ])
    error_message = "FIFO queues subscribed to a standard topic: ${jsonencode([for key, subscription in var.subscriptions : key if can(regex("^arn:aws[a-z-]*:sqs:", subscription.endpoint_arn)) && endswith(coalesce(subscription.endpoint_arn, "-"), ".fifo")])}. Allowed: a .fifo queue only when fifo.enabled = true."
  }

  validation {
    condition = !var.fifo.enabled || !anytrue([
      for subscription in values(var.subscriptions) : can(regex("^arn:aws[a-z-]*:lambda:", subscription.endpoint_arn))
    ])
    error_message = "Lambda subscriptions on a FIFO topic: ${jsonencode([for key, subscription in var.subscriptions : key if can(regex("^arn:aws[a-z-]*:lambda:", subscription.endpoint_arn))])}. Allowed: Lambda subscribers only when fifo.enabled = false."
  }

  validation {
    condition = alltrue([
      for subscription in values(var.subscriptions) : subscription.dead_letter_queue_arn == null ? true : (
        can(regex("^arn:aws[a-z-]*:sqs:", subscription.endpoint_arn))
        ? endswith(subscription.dead_letter_queue_arn, ".fifo") == endswith(coalesce(subscription.endpoint_arn, "-"), ".fifo")
        : !endswith(subscription.dead_letter_queue_arn, ".fifo")
      )
    ])
    error_message = "Dead-letter queues of the wrong type: ${join(", ", [
      for key, subscription in var.subscriptions : "${key} (endpoint ${jsonencode(subscription.endpoint_arn)}, DLQ ${subscription.dead_letter_queue_arn})"
      if subscription.dead_letter_queue_arn == null ? false : !(
        can(regex("^arn:aws[a-z-]*:sqs:", subscription.endpoint_arn))
        ? endswith(subscription.dead_letter_queue_arn, ".fifo") == endswith(coalesce(subscription.endpoint_arn, "-"), ".fifo")
        : !endswith(subscription.dead_letter_queue_arn, ".fifo")
      )
    ])}. Allowed: a FIFO DLQ for a FIFO queue, a standard DLQ for a standard queue, and a standard DLQ for a Lambda function."
  }

  # Subscriptions per FIFO topic (100) and filter policies per topic (200) are adjustable SNS quotas,
  # so they are listed in the README and not checked here (standard 08 section 8.9).

  validation {
    condition = alltrue([
      for subscription in values(var.subscriptions) : subscription.raw_message_delivery ? can(regex("^arn:aws[a-z-]*:sqs:", subscription.endpoint_arn)) : true
    ])
    error_message = "raw_message_delivery = true on non-SQS subscriptions: ${jsonencode([for key, subscription in var.subscriptions : key if subscription.raw_message_delivery && !can(regex("^arn:aws[a-z-]*:sqs:", subscription.endpoint_arn))])}. Allowed: raw_message_delivery only on SQS subscriptions."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : subscription.filter_policy_scope == null || subscription.filter_policy != null])
    error_message = "filter_policy_scope without filter_policy: ${jsonencode([for key, subscription in var.subscriptions : key if subscription.filter_policy_scope != null && subscription.filter_policy == null])}. Allowed: filter_policy_scope only with filter_policy."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : subscription.filter_policy == null ? true : can(jsondecode(subscription.filter_policy))])
    error_message = "filter_policy is not valid JSON: ${jsonencode([for key, subscription in var.subscriptions : key if subscription.filter_policy == null ? false : !can(jsondecode(subscription.filter_policy))])}. Allowed: null or a JSON filter policy string, for example jsonencode({ eventType = [\"order_placed\"] })."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : subscription.filter_policy_scope == null ? true : contains(["MessageAttributes", "MessageBody"], subscription.filter_policy_scope)])
    error_message = "Invalid filter_policy_scope: ${join(", ", [for key, subscription in var.subscriptions : "${key} = ${subscription.filter_policy_scope}" if subscription.filter_policy_scope == null ? false : !contains(["MessageAttributes", "MessageBody"], subscription.filter_policy_scope)])}. Allowed values: null, MessageAttributes, MessageBody."
  }
}

variable "policy_statements" {
  description = "Extra Allow statements for the topic policy, keyed by Sid (letters and digits; DenyInsecureTransport and Publisher* are reserved). actions are SNS actions without wildcards; aws_principals are full IAM ARNs (no bare account IDs, no *); service_principals are service names such as events.amazonaws.com. Resource is always this topic."
  type = map(object({
    actions            = list(string)
    service_principals = optional(list(string), [])
    aws_principals     = optional(list(string), [])
    conditions = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for sid in keys(var.policy_statements) : can(regex("^[A-Za-z0-9]{1,100}$", sid))])
    error_message = "policy_statements keys ${jsonencode([for sid in keys(var.policy_statements) : sid if !can(regex("^[A-Za-z0-9]{1,100}$", sid))])} are invalid Sids. Allowed: ^[A-Za-z0-9]{1,100}$ (letters and digits)."
  }

  validation {
    condition     = alltrue([for sid in keys(var.policy_statements) : sid != "DenyInsecureTransport" && !startswith(sid, "Publisher")])
    error_message = "policy_statements keys ${jsonencode([for sid in keys(var.policy_statements) : sid if sid == "DenyInsecureTransport" || startswith(sid, "Publisher")])} use a reserved Sid. Allowed: any Sid except DenyInsecureTransport and Sids starting with Publisher."
  }

  validation {
    condition = alltrue([
      for statement in values(var.policy_statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex("^(?i)sns:[A-Za-z]+$", action))])
    ])
    error_message = "policy_statements with invalid actions: ${join(", ", [
      for sid, statement in var.policy_statements : "${sid} = ${jsonencode(statement.actions)}"
      if !(length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex("^(?i)sns:[A-Za-z]+$", action))]))
    ])}. Allowed: a non-empty list of SNS actions without wildcards, for example SNS:Publish."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : length(statement.service_principals) + length(statement.aws_principals) > 0])
    error_message = "policy_statements without a principal: ${jsonencode([for sid, statement in var.policy_statements : sid if length(statement.service_principals) + length(statement.aws_principals) == 0])}. Allowed: at least one entry in service_principals or aws_principals."
  }

  validation {
    condition = alltrue([
      for statement in values(var.policy_statements) : alltrue([
        for principal in statement.aws_principals : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/[A-Za-z0-9+=,.@_/-]+|user/[A-Za-z0-9+=,.@_/-]+)$", principal))
      ])
    ])
    error_message = "policy_statements with invalid aws_principals: ${join(", ", flatten([
      for sid, statement in var.policy_statements : [
        for principal in statement.aws_principals : "${sid} = ${jsonencode(principal)}"
        if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/[A-Za-z0-9+=,.@_/-]+|user/[A-Za-z0-9+=,.@_/-]+)$", principal))
      ]
    ]))}. Allowed: full IAM ARNs (arn:aws:iam::<account>:root, :role/<name> or :user/<name>). A bare account ID or * is not accepted."
  }

  validation {
    condition = alltrue([
      for statement in values(var.policy_statements) : alltrue([
        for principal in statement.service_principals : can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.amazonaws\\.com(\\.cn)?$", principal))
      ])
    ])
    error_message = "policy_statements with invalid service_principals: ${join(", ", flatten([
      for sid, statement in var.policy_statements : [
        for principal in statement.service_principals : "${sid} = ${jsonencode(principal)}"
        if !can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.amazonaws\\.com(\\.cn)?$", principal))
      ]
    ]))}. Allowed: AWS service principals such as events.amazonaws.com. * is not accepted."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. sns_topic_arn is null or an SNS topic ARN. disabled skips single alarm keys. thresholds overrides a default by key; every threshold is greater than 0. Alarm names are <application>-<environment>-<name>-<key>, at most 255 characters."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", coalesce(var.alarms.sns_topic_arn, "null")))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN matching ^arn:aws[a-z-]*:sns:<region>:<12-digit account>:<topic>(.fifo)?$."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : threshold > 0])
    error_message = "alarms.thresholds ${jsonencode({ for key, threshold in var.alarms.thresholds : key => threshold if threshold <= 0 })} are not positive. Allowed: a threshold greater than 0 (notifications per 5-minute period)."
  }

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(["notifications_failed", "redriven_to_dlq", "redrive_failed"], key)])
    error_message = "alarms.disabled has unknown keys ${jsonencode([for key in var.alarms.disabled : key if !contains(["notifications_failed", "redriven_to_dlq", "redrive_failed"], key)])}. Allowed keys: notifications_failed, redriven_to_dlq, redrive_failed."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(["notifications_failed", "redriven_to_dlq", "redrive_failed"], key)])
    error_message = "alarms.thresholds has unknown keys ${jsonencode([for key in keys(var.alarms.thresholds) : key if !contains(["notifications_failed", "redriven_to_dlq", "redrive_failed"], key)])}. Allowed keys: notifications_failed, redriven_to_dlq, redrive_failed."
  }

  # Alarm names are <application>-<environment>-<name>-<key>, and CloudWatch allows 255
  # characters. A topic name can be 256, so a long name fails here, on this module's input,
  # rather than inside the alarm child.
  validation {
    condition     = !var.alarms.create || alltrue([for key in setsubtract(["notifications_failed", "redriven_to_dlq", "redrive_failed"], var.alarms.disabled) : length("${var.application}-${var.environment}-${var.name}-${key}") <= 255])
    error_message = "alarms.create is true and these alarm names are over 255 characters: ${jsonencode({ for key in setsubtract(["notifications_failed", "redriven_to_dlq", "redrive_failed"], var.alarms.disabled) : key => length("${var.application}-${var.environment}-${var.name}-${key}") if length("${var.application}-${var.environment}-${var.name}-${key}") > 255 })}. Allowed: <application>-<environment>-<name>-<key> of at most 255 characters, so the rendered name is at most 234 characters with notifications_failed on (240 with only redrive_failed). Shorten name or disable the key."
  }
}

variable "data_protection" {
  description = "Opt-in SNS message data protection policy, off by default (create = false). AWS closed this feature to new customers on 2026-04-30; existing users keep it. statements: sid, direction (Inbound or Outbound), principals (default [\"*\"], data protection syntax for every principal), data_identifiers, operation (Audit, Deny or Deidentify) with an audit block for Audit or a deidentify block (mask_character or redact = true) for Deidentify."
  type = object({
    create      = optional(bool, false)
    name        = optional(string)
    description = optional(string)
    statements = optional(list(object({
      sid              = string
      direction        = string
      principals       = optional(list(string), ["*"])
      data_identifiers = list(string)
      operation        = string
      audit = optional(object({
        sample_rate = number
        findings_destination = optional(object({
          log_group       = optional(string)
          delivery_stream = optional(string)
          bucket          = optional(string)
        }), {})
        no_findings_destination = optional(object({
          log_group       = optional(string)
          delivery_stream = optional(string)
          bucket          = optional(string)
        }), {})
      }))
      deidentify = optional(object({
        mask_character = optional(string)
        redact         = optional(bool, false)
      }))
    })), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.data_protection.create || length(var.data_protection.statements) > 0
    error_message = "data_protection.create is true with ${length(var.data_protection.statements)} statements. Allowed: at least one statement when create = true."
  }

  validation {
    condition = alltrue([
      for statement in var.data_protection.statements : alltrue([
        length(trimspace(statement.sid)) > 0,
        contains(["Inbound", "Outbound"], statement.direction),
        contains(["Audit", "Deny", "Deidentify"], statement.operation),
        length(statement.data_identifiers) > 0,
        length(statement.principals) > 0,
      ])
    ])
    error_message = "Invalid data_protection statements: ${join(", ", [
      for statement in var.data_protection.statements : "${jsonencode(statement.sid)} (direction = ${jsonencode(statement.direction)}, operation = ${jsonencode(statement.operation)}, ${length(statement.data_identifiers)} data_identifiers, ${length(statement.principals)} principals)"
      if !alltrue([
        length(trimspace(statement.sid)) > 0,
        contains(["Inbound", "Outbound"], statement.direction),
        contains(["Audit", "Deny", "Deidentify"], statement.operation),
        length(statement.data_identifiers) > 0,
        length(statement.principals) > 0,
      ])
    ])}. Allowed: a non-empty sid, direction Inbound or Outbound, operation Audit, Deny or Deidentify, and non-empty data_identifiers and principals."
  }

  validation {
    condition     = length([for statement in var.data_protection.statements : statement if statement.operation == "Audit"]) <= 1
    error_message = "data_protection has ${length([for statement in var.data_protection.statements : statement if statement.operation == "Audit"])} Audit statements. Allowed: at most one Audit statement per policy."
  }

  validation {
    condition = alltrue([
      for statement in var.data_protection.statements : alltrue([
        (statement.audit != null) == (statement.operation == "Audit"),
        (statement.deidentify != null) == (statement.operation == "Deidentify"),
        statement.deidentify == null ? true : (statement.deidentify.redact ? statement.deidentify.mask_character == null : try(length(statement.deidentify.mask_character) == 1, false)),
      ])
    ])
    error_message = "data_protection statements with mismatched operation blocks: ${jsonencode([
      for statement in var.data_protection.statements : statement.sid
      if !alltrue([
        (statement.audit != null) == (statement.operation == "Audit"),
        (statement.deidentify != null) == (statement.operation == "Deidentify"),
        statement.deidentify == null ? true : (statement.deidentify.redact ? statement.deidentify.mask_character == null : try(length(statement.deidentify.mask_character) == 1, false)),
      ])
    ])}. Allowed: an audit block only and always with operation Audit; a deidentify block only and always with operation Deidentify, holding either one mask_character or redact = true."
  }

  validation {
    condition = alltrue([
      for statement in var.data_protection.statements : statement.audit == null ? true : (
        statement.audit.sample_rate >= 0 && statement.audit.sample_rate <= 99 && floor(statement.audit.sample_rate) == statement.audit.sample_rate
      )
    ])
    error_message = "Invalid audit sample_rate: ${join(", ", [
      for statement in var.data_protection.statements : "${statement.sid} = ${statement.audit.sample_rate}"
      if statement.audit == null ? false : !(statement.audit.sample_rate >= 0 && statement.audit.sample_rate <= 99 && floor(statement.audit.sample_rate) == statement.audit.sample_rate)
    ])}. Allowed: a whole number from 0 to 99."
  }

  validation {
    condition = alltrue(flatten([
      for statement in var.data_protection.statements : statement.audit == null ? [] : [
        for destination in [statement.audit.findings_destination, statement.audit.no_findings_destination] :
        destination.log_group == null ? true : startswith(destination.log_group, "/aws/vendedlogs/")
      ]
    ]))
    error_message = "Audit log groups not under /aws/vendedlogs/: ${jsonencode(flatten([
      for statement in var.data_protection.statements : statement.audit == null ? [] : [
        for destination in [statement.audit.findings_destination, statement.audit.no_findings_destination] :
        destination.log_group if destination.log_group == null ? false : !startswith(destination.log_group, "/aws/vendedlogs/")
      ]
    ]))}. Allowed: log group names starting with /aws/vendedlogs/."
  }
}
