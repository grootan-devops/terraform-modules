variable "application" {
  description = "Application name. First part of the queue name <application>-<environment>-<name> and the Application tag. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, hyphens or underscores (SQS queue name characters)."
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
  description = "Queue name part. The queue is named <application>-<environment>-<name>, plus .fifo on a FIFO queue. Letters, digits, hyphens and underscores. The rendered name is validated, not truncated: at most 80 characters for a standard queue and 75 for a FIFO queue (.fifo makes 80)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores (SQS queue name characters)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= (var.queue.fifo ? 75 : 80)
    error_message = "The rendered queue name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters and queue.fifo is ${var.queue.fifo}. Allowed: at most 80 characters for a standard queue, or at most 75 for a FIFO queue (the module appends .fifo, which counts toward the 80-character SQS limit). Shorten name."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the queue and passed to the alarm child. At most 46. Provider default_tags count against the same 50-tag AWS limit."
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
  description = "ARN or key ID of the customer managed KMS key that encrypts the queue (SQS kms_master_key_id). Required. Create the key with security/kms at the root of your stack and pass its arn. The module resolves a key ID to the key ARN; aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "dead_letter_queue_arn" {
  description = "ARN of the dead-letter queue (created with integration/dlq) that receives a message after max_receive_count failed receives. Required. It must be in the same account and Region as this queue, and must be a FIFO queue exactly when queue.fifo is true."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:([A-Za-z0-9_-]{1,80}|[A-Za-z0-9_-]{1,75}\\.fifo)$", var.dead_letter_queue_arn))
    error_message = "dead_letter_queue_arn is \"${var.dead_letter_queue_arn}\". Allowed: an SQS queue ARN arn:<partition>:sqs:<region>:<12-digit account>:<queue name>, where the queue name is at most 80 characters including any .fifo suffix."
  }

  validation {
    condition     = endswith(var.dead_letter_queue_arn, ".fifo") == var.queue.fifo
    error_message = "dead_letter_queue_arn \"${var.dead_letter_queue_arn}\" is a ${endswith(var.dead_letter_queue_arn, ".fifo") ? "FIFO" : "standard"} queue, but queue.fifo is ${var.queue.fifo}. Allowed: a FIFO dead-letter queue (name ending in .fifo) for a FIFO queue, and a standard dead-letter queue for a standard queue."
  }
}

variable "max_receive_count" {
  description = "Number of receives after which SQS moves a message to the dead-letter queue (redrive maxReceiveCount). Integer from 1 to 1000."
  type        = number
  default     = 5
  nullable    = false

  validation {
    condition     = var.max_receive_count >= 1 && var.max_receive_count <= 1000 && floor(var.max_receive_count) == var.max_receive_count
    error_message = "max_receive_count is ${var.max_receive_count}. Allowed: a whole number from 1 to 1000."
  }
}

variable "queue" {
  description = "Queue settings. fifo (default false) and the FIFO-only fields content_based_deduplication (false), deduplication_scope (messageGroup or queue) and fifo_throughput_limit (perQueue or perMessageGroupId); visibility_timeout_seconds (30, 0 to 43200), message_retention_seconds (604800, 60 to 1209600), delay_seconds (0, 0 to 900), max_message_size (1048576, 1024 to 1048576 bytes), receive_wait_time_seconds (20, 0 to 20) and kms_data_key_reuse_period_seconds (300, 60 to 86400). Changing fifo recreates the queue."
  type = object({
    fifo                              = optional(bool, false)
    content_based_deduplication       = optional(bool, false)
    deduplication_scope               = optional(string)
    fifo_throughput_limit             = optional(string)
    visibility_timeout_seconds        = optional(number, 30)
    message_retention_seconds         = optional(number, 604800)
    delay_seconds                     = optional(number, 0)
    max_message_size                  = optional(number, 1048576)
    receive_wait_time_seconds         = optional(number, 20)
    kms_data_key_reuse_period_seconds = optional(number, 300)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.queue.visibility_timeout_seconds >= 0 && var.queue.visibility_timeout_seconds <= 43200 && floor(var.queue.visibility_timeout_seconds) == var.queue.visibility_timeout_seconds
    error_message = "queue.visibility_timeout_seconds is ${var.queue.visibility_timeout_seconds}. Allowed: a whole number from 0 to 43200."
  }

  validation {
    condition     = var.queue.message_retention_seconds >= 60 && var.queue.message_retention_seconds <= 1209600 && floor(var.queue.message_retention_seconds) == var.queue.message_retention_seconds
    error_message = "queue.message_retention_seconds is ${var.queue.message_retention_seconds}. Allowed: a whole number from 60 to 1209600 (14 days)."
  }

  validation {
    condition     = var.queue.delay_seconds >= 0 && var.queue.delay_seconds <= 900 && floor(var.queue.delay_seconds) == var.queue.delay_seconds
    error_message = "queue.delay_seconds is ${var.queue.delay_seconds}. Allowed: a whole number from 0 to 900."
  }

  validation {
    condition     = var.queue.max_message_size >= 1024 && var.queue.max_message_size <= 1048576 && floor(var.queue.max_message_size) == var.queue.max_message_size
    error_message = "queue.max_message_size is ${var.queue.max_message_size}. Allowed: a whole number of bytes from 1024 to 1048576."
  }

  validation {
    condition     = var.queue.receive_wait_time_seconds >= 0 && var.queue.receive_wait_time_seconds <= 20 && floor(var.queue.receive_wait_time_seconds) == var.queue.receive_wait_time_seconds
    error_message = "queue.receive_wait_time_seconds is ${var.queue.receive_wait_time_seconds}. Allowed: a whole number from 0 to 20."
  }

  validation {
    condition     = var.queue.kms_data_key_reuse_period_seconds >= 60 && var.queue.kms_data_key_reuse_period_seconds <= 86400 && floor(var.queue.kms_data_key_reuse_period_seconds) == var.queue.kms_data_key_reuse_period_seconds
    error_message = "queue.kms_data_key_reuse_period_seconds is ${var.queue.kms_data_key_reuse_period_seconds}. Allowed: a whole number from 60 to 86400."
  }

  validation {
    condition     = var.queue.deduplication_scope == null || contains(["messageGroup", "queue"], coalesce(var.queue.deduplication_scope, "null"))
    error_message = "queue.deduplication_scope is \"${coalesce(var.queue.deduplication_scope, "null")}\". Allowed: null, messageGroup or queue."
  }

  validation {
    condition     = var.queue.fifo_throughput_limit == null || contains(["perQueue", "perMessageGroupId"], coalesce(var.queue.fifo_throughput_limit, "null"))
    error_message = "queue.fifo_throughput_limit is \"${coalesce(var.queue.fifo_throughput_limit, "null")}\". Allowed: null, perQueue or perMessageGroupId."
  }

  validation {
    condition     = var.queue.fifo || !var.queue.content_based_deduplication
    error_message = "queue.content_based_deduplication is true but queue.fifo is false. Allowed: content_based_deduplication = true only on a FIFO queue."
  }

  validation {
    condition     = var.queue.fifo || (var.queue.deduplication_scope == null && var.queue.fifo_throughput_limit == null)
    error_message = "queue.deduplication_scope is \"${coalesce(var.queue.deduplication_scope, "null")}\" and queue.fifo_throughput_limit is \"${coalesce(var.queue.fifo_throughput_limit, "null")}\" but queue.fifo is false. Allowed: both null on a standard queue; they apply only to FIFO queues."
  }

  validation {
    condition     = var.queue.fifo_throughput_limit != "perMessageGroupId" || var.queue.deduplication_scope == "messageGroup"
    error_message = "queue.fifo_throughput_limit is perMessageGroupId but queue.deduplication_scope is \"${coalesce(var.queue.deduplication_scope, "null")}\". Allowed: fifo_throughput_limit = perMessageGroupId only with deduplication_scope = messageGroup (high-throughput FIFO)."
  }
}

variable "producers" {
  description = "Map of statement key to producer ARN. The type comes from the ARN: SNS topic, S3 bucket, EventBridge rule or IAM role. Each producer gets one queue-policy statement (Sid Producer<key>) that allows only sqs:SendMessage. Keys: a letter, then letters or digits, at most 64. The whole queue policy allows 20 statements, 50 principals and 10 conditions; an SNS, S3 or EventBridge producer uses two conditions, so at most 4 fit beside the TLS deny."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.producers) : can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])
    error_message = "producers keys ${jsonencode([for key in keys(var.producers) : key if !can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])} are invalid. Allowed: ^[A-Za-z][A-Za-z0-9]{0,63}$ (the key becomes part of the statement Sid)."
  }

  validation {
    condition     = alltrue([for arn in values(var.producers) : can(regex("^arn:aws[a-z-]*:(sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?|s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]|events:[a-z0-9-]+:[0-9]{12}:rule/([A-Za-z0-9._-]{1,256}/)?[A-Za-z0-9._-]{1,64}|iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+)$", arn))])
    error_message = "producers entries ${jsonencode({ for key, arn in var.producers : key => arn if !can(regex("^arn:aws[a-z-]*:(sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?|s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]|events:[a-z0-9-]+:[0-9]{12}:rule/([A-Za-z0-9._-]{1,256}/)?[A-Za-z0-9._-]{1,64}|iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+)$", arn)) })} are not a supported producer ARN. Allowed: an SNS topic, S3 bucket, EventBridge rule or IAM role ARN. Queues are not producers."
  }

  validation {
    condition     = !var.queue.fifo || !anytrue([for arn in values(var.producers) : can(regex("^arn:aws[a-z-]*:s3:::", arn))])
    error_message = "producers ${jsonencode([for key, arn in var.producers : key if can(regex("^arn:aws[a-z-]*:s3:::", arn))])} are S3 buckets but queue.fifo is true. Allowed: S3 producers only on a standard queue (S3 event notifications cannot target FIFO queues)."
  }

  validation {
    condition     = var.queue.max_message_size >= 65536 || !anytrue([for arn in values(var.producers) : can(regex("^arn:aws[a-z-]*:s3:::", arn))])
    error_message = "producers ${jsonencode([for key, arn in var.producers : key if can(regex("^arn:aws[a-z-]*:s3:::", arn))])} are S3 buckets but queue.max_message_size is ${var.queue.max_message_size}. Allowed: queue.max_message_size of at least 65536 with an S3 producer (S3 event messages can be up to 64 KB)."
  }

  validation {
    condition     = 1 + length(var.producers) + (length(var.event_sources) > 0 ? 1 : 0) + length(var.queue_policy_statements) <= 20
    error_message = "The queue policy would have ${1 + length(var.producers) + (length(var.event_sources) > 0 ? 1 : 0) + length(var.queue_policy_statements)} statements (1 TLS deny + ${length(var.producers)} producers + ${length(var.event_sources) > 0 ? 1 : 0} ConsumerRoles + ${length(var.queue_policy_statements)} queue_policy_statements). Allowed: at most 20 statements per SQS policy."
  }

  # SQS counts principals and conditions per queue policy, across all statements, not per
  # statement (AWS General Reference, SQS quotas: "Principals per Queue Policy" 50, "Conditions per
  # Queue Policy" 10). The TLS deny's * principal and its one condition are counted.
  validation {
    condition     = 1 + length(var.producers) + length(var.event_sources) + sum(concat([0], [for statement in values(var.queue_policy_statements) : length(flatten([for principal in statement.principals : principal.identifiers]))])) <= 50
    error_message = "The queue policy would name ${1 + length(var.producers) + length(var.event_sources) + sum(concat([0], [for statement in values(var.queue_policy_statements) : length(flatten([for principal in statement.principals : principal.identifiers]))]))} principals (1 TLS deny + ${length(var.producers)} producers + ${length(var.event_sources)} event_sources roles + ${sum(concat([0], [for statement in values(var.queue_policy_statements) : length(flatten([for principal in statement.principals : principal.identifiers]))]))} queue_policy_statements identifiers). Allowed: at most 50 principals per SQS queue policy, counted across all statements."
  }

  # A condition is counted as one operator and key pair. An SNS, S3 or EventBridge producer adds
  # two (aws:SourceArn and aws:SourceAccount); an IAM role producer adds none.
  validation {
    condition     = 1 + 2 * length([for arn in values(var.producers) : arn if !can(regex("^arn:aws[a-z-]*:iam::", arn))]) + sum(concat([0], [for statement in values(var.queue_policy_statements) : length(statement.conditions)])) <= 10
    error_message = "The queue policy would have ${1 + 2 * length([for arn in values(var.producers) : arn if !can(regex("^arn:aws[a-z-]*:iam::", arn))]) + sum(concat([0], [for statement in values(var.queue_policy_statements) : length(statement.conditions)]))} conditions (1 TLS deny + 2 for each of the ${length([for arn in values(var.producers) : arn if !can(regex("^arn:aws[a-z-]*:iam::", arn))])} SNS, S3 or EventBridge producers + ${sum(concat([0], [for statement in values(var.queue_policy_statements) : length(statement.conditions)]))} queue_policy_statements conditions). Allowed: at most 10 conditions per SQS queue policy, counted across all statements; at most 4 service producers when no other condition is set."
  }
}

variable "event_sources" {
  description = "Map of key to consumer IAM role ARN (for example a Lambda or ECS task role). The roles share one ConsumerRoles queue-policy statement. The module attaches nothing to the roles: attach the consumer_policy_json output to each role. At most 50 roles, and every role counts toward the 50 principals the whole queue policy allows."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.event_sources) : can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])
    error_message = "event_sources keys ${jsonencode([for key in keys(var.event_sources) : key if !can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])} are invalid. Allowed: ^[A-Za-z][A-Za-z0-9]{0,63}$."
  }

  validation {
    condition     = alltrue([for arn in values(var.event_sources) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])
    error_message = "event_sources entries ${jsonencode({ for key, arn in var.event_sources : key => arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn)) })} are not IAM role ARNs. Allowed: ^arn:aws[a-z-]*:iam::<12-digit account>:role/<path and name>$."
  }

  validation {
    condition     = length(var.event_sources) <= 50
    error_message = "event_sources has ${length(var.event_sources)} roles. Allowed: at most 50 (the principal limit of the single ConsumerRoles statement)."
  }
}

variable "queue_policy_statements" {
  description = "Extra queue-policy statements keyed by Sid, for principals that are neither producers nor consumers. Each has effect (Allow or Deny, default Allow), actions (1 to 7, no wildcard such as *, sqs:* or sqs:Send*), principals (list of {type, identifiers}, 1 to 50 identifiers, no *) and conditions (list of {test, variable, values}, at most 10). Identifiers and conditions also count toward the whole queue policy: at most 50 principals and 10 conditions across all statements. Keys DenyInsecureTransport, ConsumerRoles and Producer* are reserved. The TLS-only deny is always present."
  type = map(object({
    effect  = optional(string, "Allow")
    actions = list(string)
    principals = list(object({
      type        = string
      identifiers = list(string)
    }))
    conditions = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.queue_policy_statements) : can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])
    error_message = "queue_policy_statements keys ${jsonencode([for key in keys(var.queue_policy_statements) : key if !can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])} are invalid. Allowed: ^[A-Za-z][A-Za-z0-9]{0,63}$ (the key is the statement Sid)."
  }

  validation {
    condition     = alltrue([for key in keys(var.queue_policy_statements) : !contains(["DenyInsecureTransport", "ConsumerRoles"], key) && !startswith(key, "Producer")])
    error_message = "queue_policy_statements keys ${jsonencode([for key in keys(var.queue_policy_statements) : key if contains(["DenyInsecureTransport", "ConsumerRoles"], key) || startswith(key, "Producer")])} are reserved. Allowed: any key except DenyInsecureTransport, ConsumerRoles and keys starting with Producer."
  }

  validation {
    condition     = alltrue([for statement in values(var.queue_policy_statements) : contains(["Allow", "Deny"], statement.effect)])
    error_message = "queue_policy_statements with an invalid effect: ${jsonencode({ for key, statement in var.queue_policy_statements : key => statement.effect if !contains(["Allow", "Deny"], statement.effect) })}. Allowed: Allow or Deny."
  }

  validation {
    condition     = alltrue([for statement in values(var.queue_policy_statements) : length(statement.actions) >= 1 && length(statement.actions) <= 7])
    error_message = "queue_policy_statements with an invalid number of actions: ${jsonencode({ for key, statement in var.queue_policy_statements : key => length(statement.actions) if length(statement.actions) < 1 || length(statement.actions) > 7 })}. Allowed: 1 to 7 actions per statement."
  }

  validation {
    condition     = alltrue([for statement in values(var.queue_policy_statements) : !anytrue([for action in statement.actions : strcontains(action, "*")])])
    error_message = "queue_policy_statements ${jsonencode({ for key, statement in var.queue_policy_statements : key => [for action in statement.actions : action if strcontains(action, "*")] if anytrue([for action in statement.actions : strcontains(action, "*")]) })} use a wildcard action. Allowed: named SQS actions without * (for example sqs:SendMessage); *, sqs:* and partial wildcards such as sqs:Send* are rejected."
  }

  validation {
    condition     = alltrue([for statement in values(var.queue_policy_statements) : alltrue([for principal in statement.principals : contains(["AWS", "Service", "Federated", "CanonicalUser"], principal.type)])])
    error_message = "queue_policy_statements with an invalid principal type: ${jsonencode({ for key, statement in var.queue_policy_statements : key => [for principal in statement.principals : principal.type] if !alltrue([for principal in statement.principals : contains(["AWS", "Service", "Federated", "CanonicalUser"], principal.type)]) })}. Allowed: AWS, Service, Federated or CanonicalUser."
  }

  validation {
    condition     = alltrue([for statement in values(var.queue_policy_statements) : !anytrue([for principal in statement.principals : contains(principal.identifiers, "*")])])
    error_message = "queue_policy_statements ${jsonencode([for key, statement in var.queue_policy_statements : key if anytrue([for principal in statement.principals : contains(principal.identifiers, "*")])])} use a * principal. Allowed: named principals only; public access is not supported."
  }

  validation {
    condition     = alltrue([for statement in values(var.queue_policy_statements) : length(flatten([for principal in statement.principals : principal.identifiers])) >= 1 && length(flatten([for principal in statement.principals : principal.identifiers])) <= 50])
    error_message = "queue_policy_statements with an invalid number of principals: ${jsonencode({ for key, statement in var.queue_policy_statements : key => length(flatten([for principal in statement.principals : principal.identifiers])) if length(flatten([for principal in statement.principals : principal.identifiers])) < 1 || length(flatten([for principal in statement.principals : principal.identifiers])) > 50 })}. Allowed: 1 to 50 principal identifiers per statement."
  }

  validation {
    condition     = alltrue([for statement in values(var.queue_policy_statements) : length(statement.conditions) <= 10])
    error_message = "queue_policy_statements with too many conditions: ${jsonencode({ for key, statement in var.queue_policy_statements : key => length(statement.conditions) if length(statement.conditions) > 10 })}. Allowed: at most 10 conditions per statement."
  }

  validation {
    condition     = alltrue([for statement in values(var.queue_policy_statements) : length(statement.conditions) == length(distinct([for condition in statement.conditions : "${condition.test} ${condition.variable}"]))])
    error_message = "queue_policy_statements ${jsonencode([for key, statement in var.queue_policy_statements : key if length(statement.conditions) != length(distinct([for condition in statement.conditions : "${condition.test} ${condition.variable}"]))])} repeat a condition test and variable pair. Allowed: each test and variable pair once per statement; list every value in its values."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. The only key is queue_oldest_message_age; its default threshold is half of queue.message_retention_seconds, in seconds."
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
    condition     = alltrue([for key in var.alarms.disabled : contains(["queue_oldest_message_age"], key)])
    error_message = "alarms.disabled has unknown keys ${jsonencode([for key in var.alarms.disabled : key if !contains(["queue_oldest_message_age"], key)])}. Allowed: queue_oldest_message_age."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(["queue_oldest_message_age"], key)])
    error_message = "alarms.thresholds has unknown keys ${jsonencode([for key in keys(var.alarms.thresholds) : key if !contains(["queue_oldest_message_age"], key)])}. Allowed: queue_oldest_message_age."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : threshold > 0])
    error_message = "alarms.thresholds ${jsonencode({ for key, threshold in var.alarms.thresholds : key => threshold if threshold <= 0 })} are not positive. Allowed: a threshold greater than 0 (seconds)."
  }
}
