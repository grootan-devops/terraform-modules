###############################################################################
# Identity (flat variables are for the primary identity only, standard section 2)
###############################################################################

variable "application" {
  description = "Application that owns the queue. First segment of every resource name ({application}-{environment}-{name}) and the value of the Application tag."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.application))
    error_message = "application must contain only lowercase letters, digits and hyphens."
  }
}

variable "environment" {
  description = "Deployment environment. Selects the environment-driven defaults and the prod preconditions (alarm SNS topic, DLQ, 14-day DLQ retention). Promotion to prod is a change to this value."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.environment))
    error_message = "environment must contain only lowercase letters, digits and hyphens."
  }

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod."
  }
}

variable "name" {
  description = "Queue name suffix. The queue is named {application}-{environment}-{name} and the dead-letter queue {application}-{environment}-{name}-dlq (plus .fifo for FIFO queues)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.name))
    error_message = "name must contain only lowercase letters, digits and hyphens."
  }
}

variable "create" {
  description = "Set to false to create nothing: no queue, DLQ, policies, KMS key, alarms or IAM attachments. Outputs are null or empty."
  type        = bool
  default     = true
  nullable    = false
}

###############################################################################
# Queue settings
###############################################################################

variable "queue" {
  description = "Source queue settings. Ranges follow the aws_sqs_queue argument reference. FIFO-only settings (content_based_deduplication, deduplication_scope, fifo_throughput_limit) require fifo_queue = true. receive_wait_time_seconds defaults to 20 (long polling) to reduce empty receives."
  type = object({
    fifo_queue                        = optional(bool, false)
    content_based_deduplication       = optional(bool, false)
    deduplication_scope               = optional(string, null)
    fifo_throughput_limit             = optional(string, null)
    visibility_timeout_seconds        = optional(number, 30)
    message_retention_seconds         = optional(number, 345600)
    max_message_size                  = optional(number, 262144)
    delay_seconds                     = optional(number, 0)
    receive_wait_time_seconds         = optional(number, 20)
    kms_data_key_reuse_period_seconds = optional(number, 300)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.queue.visibility_timeout_seconds >= 0 && var.queue.visibility_timeout_seconds <= 43200
    error_message = "queue.visibility_timeout_seconds must be between 0 and 43200. Set it above the consumer's worst-case processing time."
  }

  validation {
    condition     = var.queue.message_retention_seconds >= 60 && var.queue.message_retention_seconds <= 1209600
    error_message = "queue.message_retention_seconds must be between 60 and 1209600 (14 days)."
  }

  validation {
    condition     = var.queue.max_message_size >= 1024 && var.queue.max_message_size <= 1048576
    error_message = "queue.max_message_size must be between 1024 and 1048576 bytes."
  }

  validation {
    condition     = var.queue.delay_seconds >= 0 && var.queue.delay_seconds <= 900
    error_message = "queue.delay_seconds must be between 0 and 900."
  }

  validation {
    condition     = var.queue.receive_wait_time_seconds >= 0 && var.queue.receive_wait_time_seconds <= 20
    error_message = "queue.receive_wait_time_seconds must be between 0 and 20."
  }

  validation {
    condition     = var.queue.kms_data_key_reuse_period_seconds >= 60 && var.queue.kms_data_key_reuse_period_seconds <= 86400
    error_message = "queue.kms_data_key_reuse_period_seconds must be between 60 and 86400."
  }

  validation {
    condition     = contains(["messageGroup", "queue"], coalesce(var.queue.deduplication_scope, "queue"))
    error_message = "queue.deduplication_scope must be \"messageGroup\" or \"queue\"."
  }

  validation {
    condition     = contains(["perQueue", "perMessageGroupId"], coalesce(var.queue.fifo_throughput_limit, "perQueue"))
    error_message = "queue.fifo_throughput_limit must be \"perQueue\" or \"perMessageGroupId\"."
  }

  validation {
    condition = var.queue.fifo_queue || (
      !var.queue.content_based_deduplication &&
      var.queue.deduplication_scope == null &&
      var.queue.fifo_throughput_limit == null
    )
    error_message = "content_based_deduplication, deduplication_scope and fifo_throughput_limit are FIFO-only. Set queue.fifo_queue = true or remove them."
  }
}

variable "dlq" {
  description = "Dead-letter queue. create = true (default) builds a DLQ with the same FIFO setting and KMS key as the source queue, attaches it through aws_sqs_queue_redrive_policy and restricts it to this source queue through aws_sqs_queue_redrive_allow_policy (byQueue). prod requires create = true."
  type = object({
    create            = optional(bool, true)
    max_receive_count = optional(number, 5)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.dlq.max_receive_count >= 3 && var.dlq.max_receive_count <= 1000 && floor(var.dlq.max_receive_count) == var.dlq.max_receive_count
    error_message = "dlq.max_receive_count must be a whole number between 3 (the standard's minimum) and 1000 (the SQS maximum)."
  }
}

###############################################################################
# Integration contracts (standard 8.2)
###############################################################################

variable "producers" {
  description = "Who may send to the queue, keyed by a stable name. type = \"sns\" (arn is the topic ARN), \"eventbridge\" (arn is the rule ARN) or \"iam_role\" (arn is the producer role ARN). The module writes the queue policy (sqs:SendMessage only) and, when it creates the KMS key, the key policy statements each producer needs."
  type = map(object({
    type = string
    arn  = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for p in values(var.producers) : contains(["sns", "eventbridge", "iam_role"], p.type)])
    error_message = "producers[*].type must be \"sns\", \"eventbridge\" or \"iam_role\"."
  }

  validation {
    condition = alltrue([
      for p in values(var.producers) : (
        p.type == "sns" ? can(regex("^arn:[^:]+:sns:[^:]+:[0-9]{12}:[A-Za-z0-9_.-]+$", p.arn)) :
        p.type == "eventbridge" ? can(regex("^arn:[^:]+:events:[^:]+:[0-9]{12}:rule/.+$", p.arn)) :
        can(regex("^arn:[^:]+:iam::[0-9]{12}:role/.+$", p.arn))
      )
    ])
    error_message = "producers[*].arn must match its type: an SNS topic ARN, an EventBridge rule ARN, or an IAM role ARN."
  }
}

variable "event_sources" {
  description = "Consumers of the queue (Lambda or ECS task roles), keyed by a stable name. For each, the module creates a least-privilege IAM policy (sqs:ReceiveMessage, sqs:DeleteMessage, sqs:GetQueueAttributes, sqs:ChangeMessageVisibility on this queue, plus kms:Decrypt on the queue's key) and attaches it to the role unless attach_policy = false (use false for roles in another account; attach the output policy there instead)."
  type = map(object({
    role_arn      = string
    attach_policy = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for c in values(var.event_sources) : can(regex("^arn:[^:]+:iam::[0-9]{12}:role/.+$", c.role_arn))])
    error_message = "event_sources[*].role_arn must be an IAM role ARN (arn:<partition>:iam::<account-id>:role/<name>)."
  }
}

###############################################################################
# Baseline objects (standard section 3)
###############################################################################

variable "alarms" {
  description = "CloudWatch alarms. Set create = false to skip them all, or list alarm keys in disabled to skip single ones. Keys: dlq_visible_messages, queue_oldest_message_age. thresholds overrides a default threshold by key. prod requires sns_topic_arn."
  type = object({
    create        = optional(bool, true)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  # The key list is repeated here because it must be checkable at plan time from the
  # variable alone. Keep it in step with local.alarm_threshold_defaults.
  validation {
    condition     = alltrue([for k in var.alarms.disabled : contains(["dlq_visible_messages", "queue_oldest_message_age"], k)])
    error_message = "alarms.disabled contains an unknown key. Valid keys: dlq_visible_messages, queue_oldest_message_age."
  }

  validation {
    condition     = alltrue([for k in keys(var.alarms.thresholds) : contains(["dlq_visible_messages", "queue_oldest_message_age"], k)])
    error_message = "alarms.thresholds contains an unknown key. Valid keys: dlq_visible_messages, queue_oldest_message_age."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:[^:]+:sns:[^:]+:[0-9]{12}:[A-Za-z0-9_.-]+$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be an SNS topic ARN."
  }
}

variable "kms" {
  description = "Encryption key. mode = \"create\" makes a dedicated key with rotation and a least-privilege key policy; mode = \"existing\" uses key_arn and does not change that key's policy. administrator_arns replaces the account root as key administrator (the Terraform role must be in the list or key creation fails the lockout check). deletion_window_in_days defaults to 7 in dev and staging and 30 in prod."
  type = object({
    mode                    = optional(string, "create")
    key_arn                 = optional(string, null)
    administrator_arns      = optional(list(string), [])
    deletion_window_in_days = optional(number, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["create", "existing"], var.kms.mode)
    error_message = "kms.mode must be \"create\" or \"existing\"."
  }

  validation {
    condition     = var.kms.mode == "create" ? var.kms.key_arn == null : var.kms.key_arn != null
    error_message = "kms.mode = \"existing\" requires kms.key_arn. kms.mode = \"create\" must not set kms.key_arn."
  }

  validation {
    condition     = var.kms.key_arn == null ? true : can(regex("^arn:[^:]+:kms:[^:]+:[0-9]{12}:key/.+$", var.kms.key_arn))
    error_message = "kms.key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account-id>:key/<key-id>), not an alias. The consumer IAM policy scopes kms:Decrypt to this ARN."
  }

  validation {
    condition     = var.kms.deletion_window_in_days == null ? true : (var.kms.deletion_window_in_days >= 7 && var.kms.deletion_window_in_days <= 30)
    error_message = "kms.deletion_window_in_days must be between 7 and 30."
  }
}

variable "backup" {
  description = "Message recovery window. SQS has no native backup and AWS Backup does not support SQS, so recovery is the DLQ: failed messages are kept there for dlq_message_retention_seconds and redriven to the source queue. Default 1209600 (14 days, the SQS maximum) in every environment; prod requires the maximum. Must be at least queue.message_retention_seconds."
  type = object({
    dlq_message_retention_seconds = optional(number, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.backup.dlq_message_retention_seconds == null ? true : (var.backup.dlq_message_retention_seconds >= 60 && var.backup.dlq_message_retention_seconds <= 1209600)
    error_message = "backup.dlq_message_retention_seconds must be between 60 and 1209600 (14 days)."
  }
}

variable "tags" {
  description = "Extra tags for every taggable resource. Application, Environment, Name and ManagedBy are governance tags and always win over a key of the same name here. Organization tags belong in the calling stack's provider default_tags."
  type        = map(string)
  default     = {}
  nullable    = false
}
