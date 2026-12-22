variable "application" {
  description = "Application name. First part of every rendered name and the Application tag. Letters, digits, hyphen and underscore (SQS queue name characters)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, hyphens or underscores (^[A-Za-z0-9_-]+$)."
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
  description = "Name of the queue this DLQ serves. The DLQ is named <application>-<environment>-<name>-dlq, plus .fifo for FIFO. The rendered <application>-<environment>-<name> is at most 76 characters for a standard DLQ and 71 for a FIFO DLQ, so the queue name stays within the 80-character SQS limit."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores (^[A-Za-z0-9_-]+$)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= (var.queue.fifo ? 71 : 76)
    error_message = "The rendered name \"${var.application}-${var.environment}-${var.name}\" is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most ${var.queue.fifo ? 71 : 76} for a ${var.queue.fifo ? "FIFO" : "standard"} DLQ, because \"${var.queue.fifo ? "-dlq.fifo" : "-dlq"}\" is appended and SQS names are at most 80 characters."
  }
}

variable "tags" {
  description = "Caller tags merged under the four governance tags (Application, Environment, Name, ManagedBy), which always win. At most 46 entries: AWS allows 50 per resource and the module adds 4. Provider default_tags count against the same limit."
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
  description = "ARN (or key ID, where the service accepts only that form) of the customer managed KMS key that encrypts every resource this module creates. Required. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "source_queue_arns" {
  description = "ARNs of the source queues allowed to use this queue as their dead-letter queue (redrive allow policy byQueue). 1 to 10 distinct SQS queue ARNs in this queue's account and Region. A .fifo source needs queue.fifo = true, a standard source needs queue.fifo = false. The redrive policy itself is set on each source queue (integration/sqs dead_letter_queue_arn)."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.source_queue_arns) >= 1 && length(var.source_queue_arns) <= 10
    error_message = "source_queue_arns has ${length(var.source_queue_arns)} entries. Allowed: 1 to 10 (AWS allows up to 10 source queues for redrivePermission byQueue; an empty list is rejected)."
  }

  validation {
    condition     = length(distinct(var.source_queue_arns)) == length(var.source_queue_arns)
    error_message = "source_queue_arns has duplicate entries: ${jsonencode(var.source_queue_arns)}. Allowed: distinct SQS queue ARNs."
  }

  validation {
    condition     = alltrue([for arn in var.source_queue_arns : can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:([A-Za-z0-9_-]{1,80}|[A-Za-z0-9_-]{1,75}\\.fifo)$", arn))])
    error_message = "source_queue_arns entries ${jsonencode([for arn in var.source_queue_arns : arn if !can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:([A-Za-z0-9_-]{1,80}|[A-Za-z0-9_-]{1,75}\\.fifo)$", arn))])} are not SQS queue ARNs. Allowed: arn:<partition>:sqs:<region>:<12-digit account>:<queue name>, where the queue name is at most 80 characters including any .fifo suffix."
  }

  validation {
    condition     = alltrue([for arn in var.source_queue_arns : endswith(arn, ".fifo") == var.queue.fifo])
    error_message = "source_queue_arns entries ${jsonencode([for arn in var.source_queue_arns : arn if endswith(arn, ".fifo") != var.queue.fifo])} do not match queue.fifo = ${var.queue.fifo}. Allowed: ${var.queue.fifo ? "only FIFO source queues (ending in .fifo)" : "only standard source queues (not ending in .fifo)"}; a DLQ must have the same queue type as its sources."
  }
}

variable "queue" {
  description = "DLQ settings. fifo (ForceNew) must match every source queue. content_based_deduplication is FIFO only. message_retention_seconds 60 to 1209600 (default 1209600, 14 days; keep it longer than every source queue's retention). visibility_timeout_seconds 0 to 43200. max_message_size 1024 to 1048576 bytes (default 1048576; keep it at least every source queue's maximum). receive_wait_time_seconds 0 to 20. kms_data_key_reuse_period_seconds 60 to 86400. All numbers are integers."
  type = object({
    fifo                              = optional(bool, false)
    content_based_deduplication       = optional(bool, false)
    message_retention_seconds         = optional(number, 1209600)
    visibility_timeout_seconds        = optional(number, 30)
    max_message_size                  = optional(number, 1048576)
    receive_wait_time_seconds         = optional(number, 20)
    kms_data_key_reuse_period_seconds = optional(number, 300)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.queue.fifo || !var.queue.content_based_deduplication
    error_message = "queue.content_based_deduplication is true with queue.fifo = false. Allowed: content_based_deduplication = true only when fifo = true."
  }

  validation {
    condition     = floor(var.queue.message_retention_seconds) == var.queue.message_retention_seconds && var.queue.message_retention_seconds >= 60 && var.queue.message_retention_seconds <= 1209600
    error_message = "queue.message_retention_seconds is ${var.queue.message_retention_seconds}. Allowed: an integer from 60 to 1209600."
  }

  validation {
    condition     = floor(var.queue.visibility_timeout_seconds) == var.queue.visibility_timeout_seconds && var.queue.visibility_timeout_seconds >= 0 && var.queue.visibility_timeout_seconds <= 43200
    error_message = "queue.visibility_timeout_seconds is ${var.queue.visibility_timeout_seconds}. Allowed: an integer from 0 to 43200."
  }

  validation {
    condition     = floor(var.queue.max_message_size) == var.queue.max_message_size && var.queue.max_message_size >= 1024 && var.queue.max_message_size <= 1048576
    error_message = "queue.max_message_size is ${var.queue.max_message_size}. Allowed: an integer from 1024 to 1048576 bytes."
  }

  validation {
    condition     = floor(var.queue.receive_wait_time_seconds) == var.queue.receive_wait_time_seconds && var.queue.receive_wait_time_seconds >= 0 && var.queue.receive_wait_time_seconds <= 20
    error_message = "queue.receive_wait_time_seconds is ${var.queue.receive_wait_time_seconds}. Allowed: an integer from 0 to 20."
  }

  validation {
    condition     = floor(var.queue.kms_data_key_reuse_period_seconds) == var.queue.kms_data_key_reuse_period_seconds && var.queue.kms_data_key_reuse_period_seconds >= 60 && var.queue.kms_data_key_reuse_period_seconds <= 86400
    error_message = "queue.kms_data_key_reuse_period_seconds is ${var.queue.kms_data_key_reuse_period_seconds}. Allowed: an integer from 60 to 86400."
  }
}

variable "producers" {
  description = "Senders that write to this DLQ directly, as a map of statement key to ARN. The type comes from the ARN: an SNS topic (subscription DLQ), an EventBridge rule (target DLQ), an S3 bucket or an IAM role (for example a Lambda execution role for async failures). Each gets one statement Producer<key> that allows only sqs:SendMessage. Keys match ^[A-Za-z][A-Za-z0-9]{0,63}$. The whole queue policy allows 20 statements, 50 principals and 10 conditions; an SNS, S3 or EventBridge producer uses two conditions, so at most 4 fit beside the TLS deny."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.producers) : can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])
    error_message = "producers keys ${jsonencode([for key in keys(var.producers) : key if !can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])} are invalid. Allowed: ^[A-Za-z][A-Za-z0-9]{0,63}$ (the key becomes part of the statement Sid)."
  }

  validation {
    condition     = alltrue([for arn in values(var.producers) : anytrue([for pattern in values(local.producer_arn_patterns) : can(regex(pattern, arn))])])
    error_message = "producers entries ${jsonencode({ for key, arn in var.producers : key => arn if !anytrue([for pattern in values(local.producer_arn_patterns) : can(regex(pattern, arn))]) })} match no producer type. Allowed: an SNS topic ARN (arn:<partition>:sns:<region>:<account>:<topic>), an S3 bucket ARN (arn:<partition>:s3:::<bucket>), an EventBridge rule ARN (arn:<partition>:events:<region>:<account>:rule/[<bus>/]<rule>) or an IAM role ARN (arn:<partition>:iam::<account>:role/<path><name>)."
  }

  validation {
    condition     = !var.queue.fifo || !anytrue([for arn in values(var.producers) : can(regex(local.producer_arn_patterns.s3, arn))])
    error_message = "producers ${jsonencode([for key, arn in var.producers : key if can(regex(local.producer_arn_patterns.s3, arn))])} are S3 buckets and queue.fifo is true. Allowed: S3 producers only on a standard queue (S3 event notifications do not support FIFO queues)."
  }

  validation {
    condition     = var.queue.max_message_size >= 65536 || !anytrue([for arn in values(var.producers) : can(regex(local.producer_arn_patterns.s3, arn))])
    error_message = "producers ${jsonencode([for key, arn in var.producers : key if can(regex(local.producer_arn_patterns.s3, arn))])} are S3 buckets and queue.max_message_size is ${var.queue.max_message_size}. Allowed: queue.max_message_size of at least 65536 bytes with an S3 producer."
  }

  validation {
    condition     = !var.queue.fifo || !anytrue([for arn in values(var.producers) : can(regex(local.producer_arn_patterns.eventbridge, arn))])
    error_message = "producers ${jsonencode([for key, arn in var.producers : key if can(regex(local.producer_arn_patterns.eventbridge, arn))])} are EventBridge rules and queue.fifo is true. Allowed: EventBridge producers only on a standard queue (EventBridge does not support a FIFO queue as a DLQ)."
  }

  validation {
    condition     = alltrue([for arn in values(var.producers) : endswith(arn, ".fifo") == var.queue.fifo if can(regex(local.producer_arn_patterns.sns, arn))])
    error_message = "SNS producers ${jsonencode([for key, arn in var.producers : key if can(regex(local.producer_arn_patterns.sns, arn)) && endswith(arn, ".fifo") != var.queue.fifo])} do not match queue.fifo = ${var.queue.fifo}. Allowed: FIFO topics (.fifo) with a FIFO DLQ and standard topics with a standard DLQ."
  }

  validation {
    condition     = 1 + length(var.producers) + length(var.queue_policy_statements) <= 20
    error_message = "The queue policy would have ${1 + length(var.producers) + length(var.queue_policy_statements)} statements (1 TLS deny + ${length(var.producers)} producers + ${length(var.queue_policy_statements)} queue_policy_statements). Allowed: at most 20 statements in an SQS queue policy."
  }

  # SQS counts principals and conditions per queue policy, across all statements, not per
  # statement (AWS General Reference, SQS quotas: "Principals per Queue Policy" 50, "Conditions per
  # Queue Policy" 10). The TLS deny's * principal and its one condition are counted.
  validation {
    condition     = 1 + length(var.producers) + sum(concat([0], [for statement in values(var.queue_policy_statements) : length(flatten([for principal in statement.principals : principal.identifiers]))])) <= 50
    error_message = "The queue policy would name ${1 + length(var.producers) + sum(concat([0], [for statement in values(var.queue_policy_statements) : length(flatten([for principal in statement.principals : principal.identifiers]))]))} principals (1 TLS deny + ${length(var.producers)} producers + ${sum(concat([0], [for statement in values(var.queue_policy_statements) : length(flatten([for principal in statement.principals : principal.identifiers]))]))} queue_policy_statements identifiers). Allowed: at most 50 principals per SQS queue policy, counted across all statements."
  }

  # A condition is counted as one operator and key pair. An SNS, S3 or EventBridge producer adds
  # two (aws:SourceArn and aws:SourceAccount); an IAM role producer adds none.
  validation {
    condition     = 1 + 2 * length([for arn in values(var.producers) : arn if !can(regex(local.producer_arn_patterns.iam_role, arn))]) + sum(concat([0], [for statement in values(var.queue_policy_statements) : length(statement.conditions)])) <= 10
    error_message = "The queue policy would have ${1 + 2 * length([for arn in values(var.producers) : arn if !can(regex(local.producer_arn_patterns.iam_role, arn))]) + sum(concat([0], [for statement in values(var.queue_policy_statements) : length(statement.conditions)]))} conditions (1 TLS deny + 2 for each of the ${length([for arn in values(var.producers) : arn if !can(regex(local.producer_arn_patterns.iam_role, arn))])} SNS, S3 or EventBridge producers + ${sum(concat([0], [for statement in values(var.queue_policy_statements) : length(statement.conditions)]))} queue_policy_statements conditions). Allowed: at most 10 conditions per SQS queue policy, counted across all statements; at most 4 service producers when no other condition is set."
  }
}

variable "queue_policy_statements" {
  description = "Extra queue policy statements keyed by Sid (^[A-Za-z][A-Za-z0-9]{0,63}$), for senders that are not producers (for example an EventBridge event bus DLQ, whose aws:SourceArn is the bus ARN). Keys must not be DenyInsecureTransport or start with Producer. effect is Allow or Deny. 1 to 7 actions with no *. principals type is AWS, Service, Federated or CanonicalUser, 1 to 50 identifiers in total and no *. At most 10 conditions. Identifiers and conditions also count toward the whole queue policy: at most 50 principals and 10 conditions across all statements. The resource is always this queue's ARN, and the TLS-only deny always stays."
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
    condition     = alltrue([for key in keys(var.queue_policy_statements) : key != "DenyInsecureTransport" && !startswith(key, "Producer")])
    error_message = "queue_policy_statements keys ${jsonencode([for key in keys(var.queue_policy_statements) : key if key == "DenyInsecureTransport" || startswith(key, "Producer")])} are reserved. Allowed: any key except DenyInsecureTransport and keys starting with Producer."
  }

  validation {
    condition     = alltrue([for statement in values(var.queue_policy_statements) : contains(["Allow", "Deny"], statement.effect)])
    error_message = "queue_policy_statements effects ${jsonencode({ for key, statement in var.queue_policy_statements : key => statement.effect if !contains(["Allow", "Deny"], statement.effect) })} are invalid. Allowed: Allow or Deny."
  }

  validation {
    condition     = alltrue([for statement in values(var.queue_policy_statements) : length(statement.actions) >= 1 && length(statement.actions) <= 7])
    error_message = "queue_policy_statements ${jsonencode({ for key, statement in var.queue_policy_statements : key => length(statement.actions) if length(statement.actions) < 1 || length(statement.actions) > 7 })} have an invalid number of actions. Allowed: 1 to 7 actions per statement."
  }

  validation {
    condition     = alltrue(flatten([for statement in values(var.queue_policy_statements) : [for action in statement.actions : !strcontains(action, "*")]]))
    error_message = "queue_policy_statements ${jsonencode({ for key, statement in var.queue_policy_statements : key => [for action in statement.actions : action if strcontains(action, "*")] if anytrue([for action in statement.actions : strcontains(action, "*")]) })} use a wildcard action. Allowed: explicit SQS actions without * (for example sqs:SendMessage)."
  }

  validation {
    condition     = alltrue(flatten([for statement in values(var.queue_policy_statements) : [for principal in statement.principals : contains(["AWS", "Service", "Federated", "CanonicalUser"], principal.type)]]))
    error_message = "queue_policy_statements ${jsonencode({ for key, statement in var.queue_policy_statements : key => [for principal in statement.principals : principal.type if !contains(["AWS", "Service", "Federated", "CanonicalUser"], principal.type)] if anytrue([for principal in statement.principals : !contains(["AWS", "Service", "Federated", "CanonicalUser"], principal.type)]) })} use an invalid principal type. Allowed: AWS, Service, Federated or CanonicalUser."
  }

  validation {
    condition     = alltrue(flatten([for statement in values(var.queue_policy_statements) : [for principal in statement.principals : !contains(principal.identifiers, "*")]]))
    error_message = "queue_policy_statements ${jsonencode([for key, statement in var.queue_policy_statements : key if anytrue([for principal in statement.principals : contains(principal.identifiers, "*")])])} use a * principal. Allowed: named principals only; public access is not offered."
  }

  validation {
    condition     = alltrue([for statement in values(var.queue_policy_statements) : length(flatten([for principal in statement.principals : principal.identifiers])) >= 1 && length(flatten([for principal in statement.principals : principal.identifiers])) <= 50])
    error_message = "queue_policy_statements ${jsonencode({ for key, statement in var.queue_policy_statements : key => length(flatten([for principal in statement.principals : principal.identifiers])) if length(flatten([for principal in statement.principals : principal.identifiers])) < 1 || length(flatten([for principal in statement.principals : principal.identifiers])) > 50 })} have an invalid number of principal identifiers. Allowed: 1 to 50 per statement."
  }

  validation {
    condition     = alltrue([for statement in values(var.queue_policy_statements) : length(statement.conditions) <= 10])
    error_message = "queue_policy_statements ${jsonencode({ for key, statement in var.queue_policy_statements : key => length(statement.conditions) if length(statement.conditions) > 10 })} have too many conditions. Allowed: at most 10 per statement."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. Keys: dlq_visible_messages (default threshold 1 message) and dlq_oldest_message_age (default threshold floor(queue.message_retention_seconds / 2) seconds). thresholds overrides a default by key; every threshold is greater than 0."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(["dlq_visible_messages", "dlq_oldest_message_age"], key)])
    error_message = "alarms.disabled has unknown keys ${jsonencode([for key in var.alarms.disabled : key if !contains(["dlq_visible_messages", "dlq_oldest_message_age"], key)])}. Allowed: dlq_visible_messages, dlq_oldest_message_age."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(["dlq_visible_messages", "dlq_oldest_message_age"], key)])
    error_message = "alarms.thresholds has unknown keys ${jsonencode([for key in keys(var.alarms.thresholds) : key if !contains(["dlq_visible_messages", "dlq_oldest_message_age"], key)])}. Allowed: dlq_visible_messages, dlq_oldest_message_age."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : value > 0])
    error_message = "alarms.thresholds ${jsonencode({ for key, value in var.alarms.thresholds : key => value if value <= 0 })} are not greater than 0. Allowed: thresholds greater than 0."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN matching ^arn:aws[a-z-]*:sns:<region>:<12-digit account>:<topic>(.fifo)?$."
  }
}
