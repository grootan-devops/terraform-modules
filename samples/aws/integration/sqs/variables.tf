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
  description = "Deployment environment. Labels the resources. It does not change any default, so promotion is a change to this value."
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
  description = "Queue name suffix. The queue is named {application}-{environment}-{name} and the dead-letter queue {application}-{environment}-{name}-dlq."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.name))
    error_message = "name must contain only lowercase letters, digits and hyphens."
  }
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
    message_retention_seconds         = optional(number, 604800)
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
  description = "Dead-letter queue. Always created, because redrive is the recovery path. Builds a DLQ with the same FIFO setting and KMS key as the source queue, attaches it through aws_sqs_queue_redrive_policy and restricts it to this source queue through aws_sqs_queue_redrive_allow_policy (byQueue). message_retention_seconds is the recovery window: failed messages stay there and can be redriven. Default 604800 (7 days), maximum 1209600 (14 days). It must be at least queue.message_retention_seconds."
  type = object({
    max_receive_count         = optional(number, 5)
    message_retention_seconds = optional(number, 604800)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.dlq.max_receive_count >= 3 && var.dlq.max_receive_count <= 1000 && floor(var.dlq.max_receive_count) == var.dlq.max_receive_count
    error_message = "dlq.max_receive_count must be a whole number between 3 (the standard's minimum) and 1000 (the SQS maximum)."
  }

  validation {
    condition     = var.dlq.message_retention_seconds >= 60 && var.dlq.message_retention_seconds <= 1209600
    error_message = "dlq.message_retention_seconds must be between 60 and 1209600 (14 days)."
  }
}

###############################################################################
# Integration contracts (standard 8.2)
###############################################################################

variable "producers" {
  description = "Who may send to the queue, as a map of stable name to ARN. The type is read from the ARN: an SNS topic (sns), an EventBridge rule (eventbridge), an S3 bucket (s3) or an IAM role (iam_role). The module writes the queue policy (sqs:SendMessage only) and, when it creates the KMS key, the key policy statements each producer needs."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    # Same patterns as producer_patterns in locals.tf.
    condition = alltrue([
      for arn in values(var.producers) : anytrue([
        can(regex("^arn:[^:]+:sns:[^:]+:[0-9]{12}:[A-Za-z0-9_.-]+$", arn)),
        can(regex("^arn:[^:]+:events:[^:]+:[0-9]{12}:rule/.+$", arn)),
        can(regex("^arn:[^:]+:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", arn)),
        can(regex("^arn:[^:]+:iam::[0-9]{12}:role/.+$", arn)),
      ])
    ])
    error_message = "producers must be SNS topic, EventBridge rule, S3 bucket or IAM role ARNs."
  }
}

variable "queue_policy_statements" {
  description = "Extra statements appended to the queue policy, for services or accounts not covered by producers and event_sources (for example Lambda or another account). The TLS-only deny is always present and cannot be replaced. condition is optional and passed through as written."
  type = list(object({
    sid    = string
    effect = optional(string, "Allow")
    principal = object({
      type        = string
      identifiers = list(string)
    })
    actions   = list(string)
    condition = optional(any)
  }))
  default  = []
  nullable = false

  validation {
    condition     = alltrue([for s in var.queue_policy_statements : contains(["Allow", "Deny"], s.effect)])
    error_message = "queue_policy_statements[*].effect must be \"Allow\" or \"Deny\"."
  }

  validation {
    condition     = alltrue([for s in var.queue_policy_statements : contains(["AWS", "Service"], s.principal.type) && length(s.principal.identifiers) > 0 && length(s.actions) > 0])
    error_message = "queue_policy_statements[*].principal.type must be \"AWS\" or \"Service\", with at least one identifier and one action."
  }
}

variable "event_sources" {
  description = "Consumers of the queue, as a map of stable name to IAM role ARN (Lambda or ECS task roles). The module creates a least-privilege policy for each (sqs:ReceiveMessage, sqs:DeleteMessage, sqs:GetQueueAttributes, sqs:ChangeMessageVisibility on this queue, plus kms:Decrypt on the queue's key). It attaches the policy to roles in this account. For roles in another account, attach consumer_policy_arns[key] there yourself."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.event_sources) : can(regex("^arn:[^:]+:iam::[0-9]{12}:role/.+$", arn))])
    error_message = "event_sources must be IAM role ARNs (arn:<partition>:iam::<account-id>:role/<name>)."
  }
}

###############################################################################
# Baseline objects (standard section 3)
###############################################################################

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. Keys: dlq_visible_messages, queue_oldest_message_age. thresholds overrides a default threshold by key. sns_topic_arn receives ALARM and OK notifications; without it the alarms record state only."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  # The key list is repeated here because it must be checkable at plan time from the
  # variable alone. Keep it in step with the keys of local.alarms and local.alarm_thresholds.
  validation {
    condition     = alltrue([for k in keys(var.alarms.thresholds) : contains(["dlq_visible_messages", "queue_oldest_message_age"], k)])
    error_message = "alarms.thresholds contains an unknown key. Valid keys: dlq_visible_messages, queue_oldest_message_age."
  }

  validation {
    condition     = alltrue([for k in var.alarms.disabled : contains(["dlq_visible_messages", "queue_oldest_message_age"], k)])
    error_message = "alarms.disabled contains an unknown key. Valid keys: dlq_visible_messages, queue_oldest_message_age."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:[^:]+:sns:[^:]+:[0-9]{12}:[A-Za-z0-9_.-]+$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be an SNS topic ARN."
  }
}

variable "kms" {
  description = <<-EOT
    Encryption for both queues.
    - create = true (default): encrypt with a customer managed key.
    - create = false: no customer managed key. Both queues use SQS-owned encryption, and key_id must be unset.
    - Leave key_id null (default): the module creates a customer managed key with rotation, a
      least-privilege key policy, and an alias.
    - Set key_id to an existing customer managed symmetric key, given as a key ID or a key ARN.
      The module reads it at plan time and does not change its policy. The caller grants the
      producers and consumers on that key.
    administrator_arns and deletion_window_in_days (7 to 30, default 30) apply to a created key only.
  EOT
  type = object({
    create                  = optional(bool, true)
    key_id                  = optional(string, null)
    administrator_arns      = optional(list(string), [])
    deletion_window_in_days = optional(number, 30)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.kms.deletion_window_in_days >= 7 && var.kms.deletion_window_in_days <= 30
    error_message = "kms.deletion_window_in_days must be between 7 and 30."
  }

  validation {
    condition     = var.kms.create || var.kms.key_id == null
    error_message = "kms.key_id cannot be set when kms.create = false. Set create = true to use the key, or unset key_id to use SQS-owned encryption."
  }
}

variable "tags" {
  description = "Extra tags for every taggable resource. Application, Environment, Name and ManagedBy are governance tags and always win over a key of the same name here. Organization tags belong in the calling stack's provider default_tags."
  type        = map(string)
  default     = {}
  nullable    = false
}
