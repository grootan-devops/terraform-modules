variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the queue, and its messages are lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces the queue, and its messages are lost."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the queue, and its messages are lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 71
    error_message = "The name <application>-<environment>-<name> must be at most 71 characters: a queue name has 80, and -dlq and .fifo are added. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the queues and alarms. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "encryption" {
  description = "Encryption of the messages: customer_key uses kms_key_arn, aws_key uses a key that SQS owns, without KMS cost. With aws_key nobody needs a right on a key, but EventBridge cannot send. There is no off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region, for the queue and its dead-letter queue. Needed with customer_key, not allowed with aws_key. After a change keep the old key until the old messages are gone."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "fifo" {
  description = "true makes a FIFO queue: messages stay in order inside a message group, and each is delivered once. .fifo is added to the name. A change replaces the queues, and their messages are lost."
  type        = bool
  default     = false
  nullable    = false
}

variable "content_based_deduplication" {
  description = "Only with fifo. true finds duplicates by the text of the message, so the sender needs no deduplication ID."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = var.fifo || !var.content_based_deduplication
    error_message = "content_based_deduplication needs fifo = true."
  }
}

variable "deduplication_scope" {
  description = "Only with fifo. queue (default) looks for duplicates in the whole queue, messageGroup only inside each message group."
  type        = string
  default     = null

  validation {
    condition     = var.deduplication_scope == null || (var.fifo && contains(["queue", "messageGroup"], coalesce(var.deduplication_scope, "queue")))
    error_message = "deduplication_scope must be queue or messageGroup, and needs fifo = true. Got \"${coalesce(var.deduplication_scope, "null")}\"."
  }
}

variable "fifo_throughput_limit" {
  description = "Only with fifo. perQueue (default) allows 300 calls a second for the queue. perMessageGroupId turns on high throughput, and needs deduplication_scope = messageGroup."
  type        = string
  default     = null

  validation {
    condition     = var.fifo_throughput_limit == null || (var.fifo && contains(["perQueue", "perMessageGroupId"], coalesce(var.fifo_throughput_limit, "perQueue")))
    error_message = "fifo_throughput_limit must be perQueue or perMessageGroupId, and needs fifo = true. Got \"${coalesce(var.fifo_throughput_limit, "null")}\"."
  }

  validation {
    condition     = coalesce(var.fifo_throughput_limit, "perQueue") != "perMessageGroupId" || coalesce(var.deduplication_scope, "queue") == "messageGroup"
    error_message = "fifo_throughput_limit = perMessageGroupId needs deduplication_scope = messageGroup. Got \"${coalesce(var.deduplication_scope, "null")}\"."
  }
}

variable "visibility_timeout_seconds" {
  description = "Seconds in which a received message is hidden from other consumers, 0 to 43200. Longer than the work on one message takes. For Lambda 6 times the timeout of the function."
  type        = number
  default     = 30
  nullable    = false

  validation {
    condition     = var.visibility_timeout_seconds >= 0 && var.visibility_timeout_seconds <= 43200 && floor(var.visibility_timeout_seconds) == var.visibility_timeout_seconds
    error_message = "visibility_timeout_seconds must be a whole number from 0 to 43200. Got ${var.visibility_timeout_seconds}."
  }
}

variable "message_retention_seconds" {
  description = "Seconds until AWS deletes a message that nobody took, 60 to 1209600 (14 days). Default 4 days. A shorter time can delete waiting messages at once."
  type        = number
  default     = 345600
  nullable    = false

  validation {
    condition     = var.message_retention_seconds >= 60 && var.message_retention_seconds <= 1209600 && floor(var.message_retention_seconds) == var.message_retention_seconds
    error_message = "message_retention_seconds must be a whole number from 60 to 1209600. Got ${var.message_retention_seconds}."
  }
}

variable "delay_seconds" {
  description = "Seconds until a new message can be received, 0 to 900. The dead-letter queue has no delay."
  type        = number
  default     = 0
  nullable    = false

  validation {
    condition     = var.delay_seconds >= 0 && var.delay_seconds <= 900 && floor(var.delay_seconds) == var.delay_seconds
    error_message = "delay_seconds must be a whole number from 0 to 900. Got ${var.delay_seconds}."
  }
}

variable "max_message_size" {
  description = "Largest message in bytes, 1024 to 1048576 (1 MiB, the most that AWS allows). Also for the dead-letter queue."
  type        = number
  default     = 1048576
  nullable    = false

  validation {
    condition     = var.max_message_size >= 1024 && var.max_message_size <= 1048576 && floor(var.max_message_size) == var.max_message_size
    error_message = "max_message_size must be a whole number from 1024 to 1048576. Got ${var.max_message_size}."
  }
}

variable "receive_wait_time_seconds" {
  description = "Long polling: seconds that a receive call waits for a message, 0 to 20. 20 gives the fewest empty calls and the lowest cost."
  type        = number
  default     = 20
  nullable    = false

  validation {
    condition     = var.receive_wait_time_seconds >= 0 && var.receive_wait_time_seconds <= 20 && floor(var.receive_wait_time_seconds) == var.receive_wait_time_seconds
    error_message = "receive_wait_time_seconds must be a whole number from 0 to 20. Got ${var.receive_wait_time_seconds}."
  }
}

variable "kms_data_key_reuse_period_seconds" {
  description = "Seconds in which SQS uses one data key again before it calls KMS, 60 to 86400. null is 300. Longer costs less for KMS. Only with customer_key."
  type        = number
  default     = null

  validation {
    condition     = var.kms_data_key_reuse_period_seconds == null || try(var.kms_data_key_reuse_period_seconds >= 60 && var.kms_data_key_reuse_period_seconds <= 86400 && floor(var.kms_data_key_reuse_period_seconds) == var.kms_data_key_reuse_period_seconds, false)
    error_message = "kms_data_key_reuse_period_seconds must be a whole number from 60 to 86400. Got ${coalesce(var.kms_data_key_reuse_period_seconds, 0)}."
  }

  validation {
    condition     = var.kms_data_key_reuse_period_seconds == null || var.encryption == "customer_key"
    error_message = "kms_data_key_reuse_period_seconds needs encryption customer_key: with aws_key SQS does not call KMS."
  }
}

variable "dead_letter_queue" {
  description = "Where messages go that failed max_receive_count times (default 5, 1 to 1000). By default the module creates <name>-dlq, which keeps them for message_retention_seconds (default 14 days, the longest). existing = { arn } uses a queue of yours in the same account and Region, and none is created. create = false without existing: no dead-letter queue."
  type = object({
    create                    = optional(bool, true)
    existing                  = optional(object({ arn = string }), null)
    max_receive_count         = optional(number, 5)
    message_retention_seconds = optional(number, 1209600)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.dead_letter_queue.existing == null || can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}(\\.fifo)?$", var.dead_letter_queue.existing.arn))
    error_message = "dead_letter_queue.existing.arn must be the ARN of an SQS queue. Got \"${try(coalesce(var.dead_letter_queue.existing.arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.dead_letter_queue.existing == null || try(endswith(var.dead_letter_queue.existing.arn, ".fifo") == var.fifo, true)
    error_message = "dead_letter_queue.existing must be a FIFO queue exactly when fifo is true. Got fifo ${var.fifo} and \"${try(coalesce(var.dead_letter_queue.existing.arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.dead_letter_queue.max_receive_count >= 1 && var.dead_letter_queue.max_receive_count <= 1000 && floor(var.dead_letter_queue.max_receive_count) == var.dead_letter_queue.max_receive_count
    error_message = "dead_letter_queue.max_receive_count must be a whole number from 1 to 1000. Got ${var.dead_letter_queue.max_receive_count}."
  }

  validation {
    condition     = var.dead_letter_queue.message_retention_seconds >= 60 && var.dead_letter_queue.message_retention_seconds <= 1209600 && floor(var.dead_letter_queue.message_retention_seconds) == var.dead_letter_queue.message_retention_seconds
    error_message = "dead_letter_queue.message_retention_seconds must be a whole number from 60 to 1209600. Got ${var.dead_letter_queue.message_retention_seconds}."
  }
}

variable "redrive_sources" {
  description = "Queues that may use this queue as their dead-letter queue, by your own label: up to 10 queue ARNs of this account and Region, or one entry with * for every queue there. Empty (default): none may. The dead-letter queue that the module creates needs no entry."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.redrive_sources) : try(arn == "*", false) || can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}(\\.fifo)?$", arn))])
    error_message = "redrive_sources must be ARNs of SQS queues, or *. Invalid labels: ${join(", ", [for label, arn in var.redrive_sources : label if !(try(arn == "*", false) || can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}(\\.fifo)?$", arn)))])}."
  }

  validation {
    condition     = length(var.redrive_sources) <= 10
    error_message = "redrive_sources takes at most 10 queues. Got ${length(var.redrive_sources)}. For more use one entry with *."
  }

  validation {
    condition     = length(var.redrive_sources) <= 1 || !anytrue([for arn in values(var.redrive_sources) : try(arn == "*", false)])
    error_message = "redrive_sources with * must have no other entry."
  }

  validation {
    condition     = alltrue([for arn in values(var.redrive_sources) : try(arn == "*" || endswith(arn, ".fifo") == var.fifo, true)])
    error_message = "redrive_sources must be FIFO queues exactly when fifo is true. Wrong labels: ${join(", ", [for label, arn in var.redrive_sources : label if !try(arn == "*" || endswith(arn, ".fifo") == var.fifo, true)])}."
  }
}

variable "producers" {
  description = "Who may send, by your own label: ARN of an SNS topic, S3 bucket of this account, EventBridge rule or event bus, or an IAM ARN of a role, user or account (:root), also of other accounts. Names of topics, rules and buses can have *. EventBridge needs customer_key. The module finds the service in the ARN. A role of this account can use producer_policy_json in place of an entry."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.producers) : can(regex("^(arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)|arn:aws[a-z-]*:(sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_*-]{1,256}(\\.fifo)?|s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]|events:[a-z0-9-]+:[0-9]{12}:(rule|event-bus)/[A-Za-z0-9._/*-]+))$", arn))])
    error_message = "producers must be ARNs of SNS topics, S3 buckets, EventBridge rules or event buses, or IAM ARNs of accounts (:root), roles or users. For other services use policy_statements. Invalid labels: ${join(", ", [for label, arn in var.producers : label if !can(regex("^(arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)|arn:aws[a-z-]*:(sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_*-]{1,256}(\\.fifo)?|s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]|events:[a-z0-9-]+:[0-9]{12}:(rule|event-bus)/[A-Za-z0-9._/*-]+))$", arn))])}."
  }

  validation {
    condition     = !var.fifo || !anytrue([for arn in values(var.producers) : can(regex("^arn:aws[a-z-]*:s3:", arn))])
    error_message = "producers must have no S3 bucket when fifo is true: S3 sends only to standard queues. Use an EventBridge rule. Wrong labels: ${join(", ", [for label, arn in var.producers : label if can(regex("^arn:aws[a-z-]*:s3:", arn))])}."
  }

  validation {
    condition     = var.encryption == "customer_key" || !anytrue([for arn in values(var.producers) : can(regex("^arn:aws[a-z-]*:events:", arn))])
    error_message = "producers must have no EventBridge rule or bus when encryption is aws_key: EventBridge does not support queues with a key that AWS owns. Use customer_key. Wrong labels: ${join(", ", [for label, arn in var.producers : label if can(regex("^arn:aws[a-z-]*:events:", arn))])}."
  }
}

variable "consumers" {
  description = "Who may receive and delete messages, by your own label: IAM ARNs of roles, users or accounts (:root), also of other accounts. A role of this account can use consumer_policy_json in place of an entry. Another account needs both, and kms:Decrypt on your key."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.consumers) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", arn))])
    error_message = "consumers must be IAM ARNs of accounts (:root), roles or users. * is not accepted. Invalid labels: ${join(", ", [for label, arn in var.consumers : label if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", arn))])}."
  }
}

variable "policy_statements" {
  description = "Own statements of the queue policy, by label (letters and digits), for what producers and consumers cannot say, such as a whole organization, another AWS service, or a Deny. effect is Allow or Deny. Allow for * needs a condition on the organization or account of the caller, and Allow for a service one on its source. A wrong Deny can lock you out."
  type = map(object({
    effect             = optional(string, "Allow")
    actions            = list(string)
    service_principals = optional(list(string), [])
    aws_principals     = optional(list(string), [])
    conditions         = optional(list(object({ test = string, variable = string, values = list(string) })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, statement in var.policy_statements : can(regex("^[A-Za-z0-9]{1,64}$", label)) && !contains(["DenyWithoutTls", "Consumers", "ProducerSns", "ProducerS3", "ProducerEvents", "ProducerIam"], label) && try(contains(["Allow", "Deny"], statement.effect), false)])
    error_message = "policy_statements need labels of 1 to 64 letters and digits, not DenyWithoutTls, Consumers, ProducerSns, ProducerS3, ProducerEvents or ProducerIam, and an effect of Allow or Deny. Got ${jsonencode({ for label, statement in var.policy_statements : label => try(statement.effect, null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(length(statement.actions) > 0 && length(statement.actions) <= 7 && alltrue([for action in statement.actions : can(regex("^sqs:[A-Za-z*]+$", action)) && (statement.effect == "Deny" || !strcontains(action, "*"))]), false)])
    error_message = "policy_statements[*].actions must be 1 to 7 SQS actions such as sqs:SendMessage. Only Deny takes *. Got ${jsonencode({ for label, statement in var.policy_statements : label => try(statement.actions, null) })}."
  }

  validation {
    condition = alltrue([for statement in values(var.policy_statements) : try(length(statement.service_principals) + length(statement.aws_principals) > 0 && alltrue(concat(
      [for principal in statement.service_principals : can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", principal))],
      [for principal in statement.aws_principals : principal == "*" || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", principal))],
    )), false)])
    error_message = "policy_statements need service_principals such as scheduler.amazonaws.com, or aws_principals with IAM ARNs or *. Got ${jsonencode({ for label, statement in var.policy_statements : label => try(concat(statement.service_principals, statement.aws_principals), null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : "${condition.test} ${lower(condition.variable)}"])) == length(statement.conditions), false)])
    error_message = "policy_statements[*].conditions need values, and each pair of test and variable only once. Got ${jsonencode({ for label, statement in var.policy_statements : label => try([for condition in statement.conditions : "${condition.test} ${condition.variable}"], null) })}."
  }

  validation {
    condition = alltrue([for statement in values(var.policy_statements) : try(!contains(statement.aws_principals, "*") || (statement.effect == "Deny" ? length(statement.conditions) > 0 : anytrue([
      for condition in statement.conditions :
      (condition.test == "StringEquals" && contains(["aws:principalorgid", "aws:principalaccount"], lower(condition.variable))) ||
      (contains(["ForAnyValue:StringEquals", "ForAnyValue:StringLike"], condition.test) && lower(condition.variable) == "aws:principalorgpaths" && alltrue([for value in condition.values : can(regex("^o-[a-z0-9]{10,32}/", value))]))
    ])), false)])
    error_message = "policy_statements for * need a condition. For Allow it must be StringEquals on aws:PrincipalOrgID or aws:PrincipalAccount, or ForAnyValue:StringEquals or ForAnyValue:StringLike on aws:PrincipalOrgPaths with values that start with <organization ID>/: a queue is never public. Deny without a condition would lock out everybody, also you. Got ${jsonencode({ for label, statement in var.policy_statements : label => try([for condition in statement.conditions : "${condition.test} ${condition.variable}"], null) })}."
  }

  validation {
    condition = alltrue([for statement in values(var.policy_statements) : try(statement.effect == "Deny" || length(statement.service_principals) == 0 || anytrue([
      for condition in statement.conditions :
      contains(["aws:sourcearn", "aws:sourceaccount", "aws:sourceorgid", "aws:sourceorgpaths"], lower(condition.variable)) &&
      !can(regex("(?i)(Not|Null|IfExists)", condition.test)) && alltrue([for value in condition.values : can(regex({
        "aws:sourceaccount"  = "^[0-9]{12}$"
        "aws:sourceorgid"    = "^o-[a-z0-9]{10,32}$"
        "aws:sourceorgpaths" = "^o-[a-z0-9]{10,32}/"
        "aws:sourcearn"      = "^arn:[a-z-]+:[a-z0-9-]+:[^:]*:([0-9]{12}:.+|:[^*?:].*)$"
      }[lower(condition.variable)], value))])
    ]), false)])
    error_message = "policy_statements that allow an AWS service need a condition on aws:SourceArn, aws:SourceAccount, aws:SourceOrgID or aws:SourceOrgPaths, or the service could act for somebody else. The test must not have Not, Null or IfExists. The value must name an account, an organization, or an ARN with an account or bucket. Got ${jsonencode({ for label, statement in var.policy_statements : label => try([for condition in statement.conditions : "${condition.test} ${condition.variable}"], null) })}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: dead_letter_messages (default 1 message, only with the dead-letter queue of the module), oldest_message_age (seconds, default half of message_retention_seconds) and backlog (messages that wait, only with an entry in thresholds). disabled skips single keys."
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
    condition     = length(setsubtract(concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds)), ["dead_letter_messages", "oldest_message_age", "backlog"])) == 0
    error_message = "alarms.disabled and alarms.thresholds take dead_letter_messages, oldest_message_age and backlog. Got ${join(", ", distinct(concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds))))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold > 0, false)])
    error_message = "alarms.thresholds must be above 0. Got ${jsonencode(var.alarms.thresholds)}."
  }

  validation {
    condition     = !contains(keys(var.alarms.thresholds), "dead_letter_messages") || (var.dead_letter_queue.create && var.dead_letter_queue.existing == null)
    error_message = "alarms.thresholds has dead_letter_messages, but this module creates no dead-letter queue. Set backlog in the call that creates it."
  }
}
