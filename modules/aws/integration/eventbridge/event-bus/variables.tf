variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the bus, and its events are lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces the bus, and its events are lost."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the bus, and its events are lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 90
    error_message = "The name <application>-<environment>-<name> must be at most 90 characters, because it is also part of other names. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the bus, the subscribers, the event sources, the role and the logs. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "description" {
  description = "What the bus is for. At most 512 characters."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) >= 1 && length(var.description) <= 512 && !can(regex("[[:cntrl:]]", var.description))
    error_message = "description must be 1 to 512 characters without line breaks. Got ${length(coalesce(var.description, " "))} characters."
  }
}

variable "existing_bus" {
  description = "Use a bus that exists already, such as one that another account shares with you: { arn }. The module then creates no bus, only the subscribers and event sources of this account."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.existing_bus == null ? true : can(regex("^arn:aws[a-z-]*:events:[a-z0-9-]+:[0-9]{12}:event-busv2/[A-Za-z0-9][A-Za-z0-9._-]{0,255}/[a-z0-9]{25}$", var.existing_bus.arn))
    error_message = "existing_bus.arn must be the whole ARN of a Custom Event Bus, with the 25 characters of AWS at the end: arn:aws:events:<region>:<account>:event-busv2/<name>/<id>. Got \"${try(coalesce(var.existing_bus.arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.existing_bus == null || var.description == null && var.retention_in_days == null && length(var.shared_with) + length(var.policy_statements) == 0
    error_message = "description, retention_in_days, shared_with and policy_statements belong to the bus. Leave them out with existing_bus: only the owner of the bus sets them."
  }
}

variable "retention_in_days" {
  description = "Days that the bus keeps every event, 1 to 365. Null is 1 day, as in AWS. Subscribers can read these events again. More days cost more storage."
  type        = number
  default     = null

  validation {
    condition     = var.retention_in_days == null ? true : var.retention_in_days >= 1 && var.retention_in_days <= 365 && floor(var.retention_in_days) == var.retention_in_days
    error_message = "retention_in_days must be a whole number from 1 to 365. Got ${coalesce(var.retention_in_days, 1)}."
  }
}

variable "encryption" {
  description = "Encryption of the events and of the log group: customer_key uses kms_key_arn, aws_key uses a key of AWS. AWS always encrypts, so there is no off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key in the same account and Region. Needed with customer_key, not allowed with aws_key."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "shared_with" {
  description = "Other accounts that may use the bus, by your own label (letters and digits). principal is an account ID, or an organization ID such as o-a1b2c3d4e5 for all its accounts. access: publish, subscribe, event_sources."
  type = map(object({
    principal = string
    access    = set(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, share in var.shared_with : share != null && can(regex("^[A-Za-z0-9]{1,64}$", key))])
    error_message = "shared_with labels are 1 to 64 letters and digits, and entries must not be null. Got ${join(", ", keys(var.shared_with))}."
  }

  validation {
    condition     = alltrue([for share in values(var.shared_with) : can(regex("^([0-9]{12}|o-[a-z0-9]{10,32})$", share.principal))])
    error_message = "shared_with[*].principal must be a 12-digit account ID or an organization ID such as o-a1b2c3d4e5. Got ${jsonencode({ for key, share in var.shared_with : key => try(share.principal, null) })}."
  }

  validation {
    condition     = alltrue([for share in values(var.shared_with) : try(length(share.access) > 0 && length(setsubtract(share.access, ["publish", "subscribe", "event_sources"])) == 0, false)])
    error_message = "shared_with[*].access needs at least one of publish, subscribe and event_sources. Got ${jsonencode({ for key, share in var.shared_with : key => try(share.access, null) })}."
  }
}

variable "policy_statements" {
  description = "More statements for the policy of the bus, by Sid, when shared_with is not enough: a Deny, a single role or a condition. principals are ARNs of accounts (:root), roles and users, or [\"*\"]."
  type = map(object({
    effect     = optional(string, "Allow")
    actions    = list(string)
    principals = list(string)
    conditions = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for sid, statement in var.policy_statements : statement != null && can(regex("^[A-Za-z0-9]{1,64}$", sid)) && !can(regex("^Share", sid))])
    error_message = "policy_statements keys are 1 to 64 letters and digits and do not start with Share, and entries must not be null. Got ${join(", ", keys(var.policy_statements))}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(contains(["Allow", "Deny"], statement.effect), false)])
    error_message = "policy_statements[*].effect must be Allow or Deny. Got ${jsonencode({ for sid, statement in var.policy_statements : sid => try(statement.effect, null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(length(statement.actions) > 0 && alltrue([for action in statement.actions : contains(["events:DescribeEventBus", "events:PutEvents", "events:PutRawEvents", "events:CreateSubscriber", "events:UpdateSubscriber", "events:CreateEventSource", "events:UpdateEventSource", "events:PutWebhookEvents"], action) || statement.effect == "Deny" && action == "events:*"]), false)])
    error_message = "policy_statements[*].actions must be actions that a bus can give to others: events:DescribeEventBus, PutEvents, PutRawEvents, CreateSubscriber, UpdateSubscriber, CreateEventSource, UpdateEventSource, PutWebhookEvents, or events:* in a Deny. Got ${jsonencode({ for sid, statement in var.policy_statements : sid => try(statement.actions, null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(length(statement.principals) > 0 && alltrue([for principal in statement.principals : principal == "*" || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", principal))]), false)])
    error_message = "policy_statements[*].principals must be ARNs of accounts (arn:aws:iam::<account>:root), roles or users, or *. Got ${jsonencode({ for sid, statement in var.policy_statements : sid => try(statement.principals, null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : "${condition.test} ${lower(condition.variable)}"])) == length(statement.conditions), false)])
    error_message = "policy_statements[*].conditions need at least one value each, and each pair of test and variable only once. Wrong for: ${join(", ", [for sid, statement in var.policy_statements : sid if !try(alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : "${condition.test} ${lower(condition.variable)}"])) == length(statement.conditions), false)])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(statement.effect == "Deny" || !contains(statement.principals, "*") || anytrue([for condition in statement.conditions : condition.test == "StringEquals" && contains(["aws:principalorgid", "aws:principalaccount"], lower(condition.variable)) && !contains(condition.values, "*")]), false)])
    error_message = "policy_statements that allow * need StringEquals on aws:PrincipalOrgID or aws:PrincipalAccount: a bus is never public, and AWS refuses it. Wrong for: ${join(", ", [for sid, statement in var.policy_statements : sid if !try(statement.effect == "Deny" || !contains(statement.principals, "*") || anytrue([for condition in statement.conditions : condition.test == "StringEquals" && contains(["aws:principalorgid", "aws:principalaccount"], lower(condition.variable)) && !contains(condition.values, "*")]), false)])}."
  }
}

variable "event_sources" {
  description = "Events of AWS services of this account and Region that come to the bus, by your own label. service is one source such as aws.s3. pattern (JSON) lets only some events in, null takes all. dead_letter_queue = { arn } is a standard SQS queue for events that did not reach the bus. EventBridge itself sends there, not the role, so the policy of the queue and its key must allow events.amazonaws.com, see the README."
  type = map(object({
    service           = string
    pattern           = optional(string, null)
    description       = optional(string, null)
    dead_letter_queue = optional(object({ arn = string }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, source in var.event_sources : source != null && can(regex("^[a-z][a-z0-9-]{0,63}$", label))])
    error_message = "event_sources labels start with a lowercase letter and have at most 64 lowercase letters, digits and -, and entries must not be null. Got ${join(", ", keys(var.event_sources))}."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : can(regex("^aws\\.[a-z0-9-]+$", source.service))])
    error_message = "event_sources[*].service must be one AWS service, such as aws.s3 or aws.ec2. Got ${jsonencode({ for label, source in var.event_sources : label => try(source.service, null) })}."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : try(source.pattern == null, true) || try(length(source.pattern) <= 3753 && length(keys(jsondecode(source.pattern))) > 0 && length(setintersection(keys(jsondecode(source.pattern)), ["source", "account", "region"])) == 0, false)])
    error_message = "event_sources[*].pattern must be a JSON object of at most 3,753 characters, without source, account and region: AWS adds these itself. Wrong for: ${join(", ", [for label, source in var.event_sources : label if !(try(source.pattern == null, true) || try(length(source.pattern) <= 3753 && length(keys(jsondecode(source.pattern))) > 0 && length(setintersection(keys(jsondecode(source.pattern)), ["source", "account", "region"])) == 0, false))])}."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : try(source.description == null, true) || try(length(source.description) >= 1 && length(source.description) <= 512 && !can(regex("[[:cntrl:]]", source.description)), false)])
    error_message = "event_sources[*].description must be 1 to 512 characters without line breaks. Got ${jsonencode({ for label, source in var.event_sources : label => try(source.description, null) })}."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : try(source.dead_letter_queue == null, true) || can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}$", source.dead_letter_queue.arn))])
    error_message = "event_sources[*].dead_letter_queue.arn must be the ARN of a standard SQS queue: AWS takes no FIFO queue here. Got ${jsonencode({ for label, source in var.event_sources : label => try(source.dead_letter_queue.arn, null) })}."
  }
}

variable "subscribers" {
  description = "Who gets events, by your own label. Each one sends the events that match its filters to one target_arn. The README lists the targets, and which field belongs to which target."
  type = map(object({
    target_arn  = string
    description = optional(string, null)
    paused      = optional(bool, false)

    filters = optional(object({
      data            = optional(string, null)
      metadata        = optional(string, null)
      system_metadata = optional(string, null)
    }), null)

    transform            = optional(string, "RAW")
    batch_size           = optional(number, null)
    batch_window_seconds = optional(number, 0)
    fifo                 = optional(bool, false)

    replay = optional(object({
      from  = optional(number, null)
      until = optional(number, null)
    }), null)

    retry = optional(object({
      max_attempts    = optional(number, 5)
      max_age_seconds = optional(number, 300)
    }), {})

    dead_letter_queue        = optional(object({ arn = string }), null)
    message_group_id         = optional(string, null)
    message_deduplication_id = optional(string, null)
    message_attributes       = optional(map(string), {})
    partition_key            = optional(string, null)
    wait_for_result          = optional(bool, false)
    timeout_seconds          = optional(number, null)

    http = optional(object({
      path_values = optional(list(string), [])
      headers     = optional(map(string), {})
      query       = optional(map(string), {})
    }), null)

    api_call = optional(object({
      input = string
      permissions = optional(map(object({
        actions   = list(string)
        resources = list(string)
      })), {})
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, subscriber in var.subscribers : subscriber != null && can(regex("^[a-z][a-z0-9-]{0,63}$", label))])
    error_message = "subscribers labels start with a lowercase letter and have at most 64 lowercase letters, digits and -, and entries must not be null. Got ${join(", ", keys(var.subscribers))}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : can(regex("^arn:aws[a-z-]*:(sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}(\\.fifo)?|sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?|lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9$_-]{1,128})?|kinesis:[a-z0-9-]+:[0-9]{12}:stream/[A-Za-z0-9_.-]{1,128}|firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/[A-Za-z0-9_.-]{1,64}|states:[a-z0-9-]+:[0-9]{12}:stateMachine:[A-Za-z0-9_-]{1,80}(:[A-Za-z0-9_-]{1,80})?|execute-api:[a-z0-9-]+:[0-9]{12}:[a-z0-9]+/.+|events:[a-z0-9-]+:[0-9]{12}:(api-destination/[A-Za-z0-9._-]+/[a-z0-9-]+|event-bus/[A-Za-z0-9._/-]+|event-busv2/[A-Za-z0-9._-]+/[a-z0-9]{25})|events:::aws-sdk:[a-z0-9]+:[a-z][A-Za-z0-9]+)$", subscriber.target_arn))])
    error_message = "subscribers[*].target_arn must be the ARN of an SQS queue, SNS topic, Lambda function, Kinesis stream, Firehose stream, state machine, API Gateway method, API destination or event bus, or arn:aws:events:::aws-sdk:<service>:<action> for an AWS API call. Got ${jsonencode({ for label, subscriber in var.subscribers : label => try(subscriber.target_arn, null) })}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(subscriber.description == null, true) || try(length(subscriber.description) >= 1 && length(subscriber.description) <= 512 && !can(regex("[[:cntrl:]]", subscriber.description)), false)])
    error_message = "subscribers[*].description must be 1 to 512 characters without line breaks. Got ${jsonencode({ for label, subscriber in var.subscribers : label => try(subscriber.description, null) })}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(subscriber.filters == null, true) || try(length([for pattern in values(subscriber.filters) : pattern if pattern != null]) > 0 && alltrue([for pattern in values(subscriber.filters) : pattern == null || can(jsondecode(pattern))]) && alltrue([for pattern in [subscriber.filters.metadata, subscriber.filters.system_metadata] : pattern == null || can(keys(jsondecode(pattern)))]) && length(join("", [for pattern in values(subscriber.filters) : pattern if pattern != null])) <= 4096, false)])
    error_message = "subscribers[*].filters needs at least one of data, metadata and system_metadata, each a JSON event pattern, together at most 4,096 characters. Use jsonencode({...}). Wrong for: ${join(", ", [for label, subscriber in var.subscribers : label if !(try(subscriber.filters == null, true) || try(length([for pattern in values(subscriber.filters) : pattern if pattern != null]) > 0 && alltrue([for pattern in values(subscriber.filters) : pattern == null || can(jsondecode(pattern))]) && alltrue([for pattern in [subscriber.filters.metadata, subscriber.filters.system_metadata] : pattern == null || can(keys(jsondecode(pattern)))]) && length(join("", [for pattern in values(subscriber.filters) : pattern if pattern != null])) <= 4096, false))])}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(subscriber.filters == null, true) || !anytrue([for pattern in values(subscriber.filters) : can(regex("\"wildcard\"\\s*:", pattern))])])
    error_message = "subscribers[*].filters cannot use wildcard: this bus does not support it. Use prefix or suffix. Wrong for: ${join(", ", [for label, subscriber in var.subscribers : label if !(try(subscriber.filters == null, true) || !anytrue([for pattern in values(subscriber.filters) : can(regex("\"wildcard\"\\s*:", pattern))]))])}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(contains(["RAW", "WITH_METADATA"], subscriber.transform) || startswith(subscriber.transform, "{%") && endswith(subscriber.transform, "%}") && length(subscriber.transform) >= 5 && length(subscriber.transform) <= 8192, false)])
    error_message = "subscribers[*].transform must be RAW, WITH_METADATA or one JSONata expression between {% and %}, at most 8,192 characters. Wrong for: ${join(", ", [for label, subscriber in var.subscribers : label if !try(contains(["RAW", "WITH_METADATA"], subscriber.transform) || startswith(subscriber.transform, "{%") && endswith(subscriber.transform, "%}") && length(subscriber.transform) >= 5 && length(subscriber.transform) <= 8192, false)])}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(subscriber.transform == "RAW" || !can(regex(":(event-bus/|aws-sdk:)", subscriber.target_arn)), true)])
    error_message = "subscribers[*].transform must stay RAW for a Classic event bus, and for an AWS API call, which has its expression in api_call.input. Wrong for: ${join(", ", [for label, subscriber in var.subscribers : label if !try(subscriber.transform == "RAW" || !can(regex(":(event-bus/|aws-sdk:)", subscriber.target_arn)), true)])}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(subscriber.batch_window_seconds >= 0 && subscriber.batch_window_seconds <= 300 && floor(subscriber.batch_window_seconds) == subscriber.batch_window_seconds && (subscriber.batch_size == null ? true : subscriber.batch_size >= 1 && subscriber.batch_size <= 500 && floor(subscriber.batch_size) == subscriber.batch_size), false)])
    error_message = "subscribers[*].batch_size must be a whole number from 1 to 500, with a lower maximum for most targets, and batch_window_seconds from 0 to 300. Got ${jsonencode({ for label, subscriber in var.subscribers : label => [try(subscriber.batch_size, null), try(subscriber.batch_window_seconds, null)] })}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(subscriber.replay == null, true) || try((subscriber.replay.from == null ? subscriber.replay.until == null : subscriber.replay.from > 0 && floor(subscriber.replay.from) == subscriber.replay.from) && (subscriber.replay.until == null ? true : subscriber.replay.until > subscriber.replay.from && floor(subscriber.replay.until) == subscriber.replay.until), false)])
    error_message = "subscribers[*].replay takes from and until in whole seconds since 1970 (date +%s). until needs from and must be later. Use {} for the oldest event. Got ${jsonencode({ for label, subscriber in var.subscribers : label => try(subscriber.replay, null) })}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(subscriber.retry.max_attempts >= 0 && subscriber.retry.max_attempts <= 185 && floor(subscriber.retry.max_attempts) == subscriber.retry.max_attempts && subscriber.retry.max_age_seconds >= 60 && subscriber.retry.max_age_seconds <= 86400 && floor(subscriber.retry.max_age_seconds) == subscriber.retry.max_age_seconds, false)])
    error_message = "subscribers[*].retry needs max_attempts from 0 to 185 and max_age_seconds from 60 to 86400, both whole numbers. Got ${jsonencode({ for label, subscriber in var.subscribers : label => try(subscriber.retry, null) })}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(subscriber.dead_letter_queue == null, true) || can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:([A-Za-z0-9_-]{1,80}|[A-Za-z0-9_-]{1,75}\\.fifo)$", subscriber.dead_letter_queue.arn))])
    error_message = "subscribers[*].dead_letter_queue.arn must be the ARN of an SQS queue. Got ${jsonencode({ for label, subscriber in var.subscribers : label => try(subscriber.dead_letter_queue.arn, null) })}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(can(regex(":(sqs|sns):.*\\.fifo$", subscriber.target_arn)) ? subscriber.message_group_id != null : subscriber.message_group_id == null && subscriber.message_deduplication_id == null, true)])
    error_message = "subscribers[*].message_group_id is needed for a FIFO queue or topic, such as {% $events.SystemMetadata.EventGroupId %}. message_group_id and message_deduplication_id do not fit any other target. Wrong for: ${join(", ", [for label, subscriber in var.subscribers : label if !try(can(regex(":(sqs|sns):.*\\.fifo$", subscriber.target_arn)) ? subscriber.message_group_id != null : subscriber.message_group_id == null && subscriber.message_deduplication_id == null, true)])}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(length(subscriber.message_attributes) == 0 || can(regex("^arn:aws[a-z-]*:(sqs|sns):", subscriber.target_arn)) && length(subscriber.message_attributes) <= 10, false)])
    error_message = "subscribers[*].message_attributes fits only an SQS queue or SNS topic, with at most 10 entries. Wrong for: ${join(", ", [for label, subscriber in var.subscribers : label if !try(length(subscriber.message_attributes) == 0 || can(regex("^arn:aws[a-z-]*:(sqs|sns):", subscriber.target_arn)) && length(subscriber.message_attributes) <= 10, false)])}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try((subscriber.partition_key != null) == can(regex("^arn:aws[a-z-]*:kinesis:", subscriber.target_arn)), true)])
    error_message = "subscribers[*].partition_key is needed for a Kinesis stream and fits no other target. Wrong for: ${join(", ", [for label, subscriber in var.subscribers : label if !try((subscriber.partition_key != null) == can(regex("^arn:aws[a-z-]*:kinesis:", subscriber.target_arn)), true)])}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(!subscriber.wait_for_result || can(regex("^arn:aws[a-z-]*:(lambda|states):", subscriber.target_arn)), false)])
    error_message = "subscribers[*].wait_for_result fits only a Lambda function or an Express state machine. Wrong for: ${join(", ", [for label, subscriber in var.subscribers : label if !try(!subscriber.wait_for_result || can(regex("^arn:aws[a-z-]*:(lambda|states):", subscriber.target_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(subscriber.timeout_seconds == null, true) || try(subscriber.timeout_seconds >= 1 && subscriber.timeout_seconds <= 30 && floor(subscriber.timeout_seconds) == subscriber.timeout_seconds && can(regex("^arn:aws[a-z-]*:(lambda|states|execute-api|events:::aws-sdk):", subscriber.target_arn)), false)])
    error_message = "subscribers[*].timeout_seconds must be 1 to 30, only for a Lambda function, a state machine, API Gateway or an AWS API call. Got ${jsonencode({ for label, subscriber in var.subscribers : label => try(subscriber.timeout_seconds, null) })}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(subscriber.http == null, true) || try(can(regex(":(execute-api:|events:[a-z0-9-]+:[0-9]{12}:api-destination/)", subscriber.target_arn)) && !anytrue([for header in keys(subscriber.http.headers) : can(regex("^(authorization$|host$|x-amz)", lower(header)))]), false)])
    error_message = "subscribers[*].http fits only API Gateway and API destinations, and headers cannot have Authorization, Host or X-Amz names: AWS sets them. Wrong for: ${join(", ", [for label, subscriber in var.subscribers : label if !(try(subscriber.http == null, true) || try(can(regex(":(execute-api:|events:[a-z0-9-]+:[0-9]{12}:api-destination/)", subscriber.target_arn)) && !anytrue([for header in keys(subscriber.http.headers) : can(regex("^(authorization$|host$|x-amz)", lower(header)))]), false))])}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try((subscriber.api_call != null) == can(regex(":aws-sdk:", subscriber.target_arn)), true)])
    error_message = "subscribers[*].api_call is needed for a target_arn with aws-sdk and fits no other target. Wrong for: ${join(", ", [for label, subscriber in var.subscribers : label if !try((subscriber.api_call != null) == can(regex(":aws-sdk:", subscriber.target_arn)), true)])}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(subscriber.api_call == null, true) || try((startswith(subscriber.api_call.input, "{%") && endswith(subscriber.api_call.input, "%}") || can(keys(jsondecode(subscriber.api_call.input)))) && length(subscriber.api_call.input) <= 262144, false)])
    error_message = "subscribers[*].api_call.input must be the request as a JSON object, or one JSONata expression between {% and %}, at most 262,144 characters. Wrong for: ${join(", ", [for label, subscriber in var.subscribers : label if !(try(subscriber.api_call == null, true) || try((startswith(subscriber.api_call.input, "{%") && endswith(subscriber.api_call.input, "%}") || can(keys(jsondecode(subscriber.api_call.input)))) && length(subscriber.api_call.input) <= 262144, false))])}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(subscriber.api_call == null, true) || try((length(subscriber.api_call.permissions) > 0) == (var.role == null) && alltrue([for permission in values(subscriber.api_call.permissions) : length(permission.actions) > 0 && length(permission.resources) > 0 && alltrue([for action in permission.actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9]+$", action))]) && alltrue([for resource in permission.resources : resource == "*" || can(regex("^arn:aws[a-z-]*:", resource))])]), false)])
    error_message = "subscribers[*].api_call.permissions says what the role of the module may do: exact actions such as ecs:RunTask, and ARNs. It is needed without role, and not allowed with it. Wrong for: ${join(", ", [for label, subscriber in var.subscribers : label if !(try(subscriber.api_call == null, true) || try((length(subscriber.api_call.permissions) > 0) == (var.role == null) && alltrue([for permission in values(subscriber.api_call.permissions) : length(permission.actions) > 0 && length(permission.resources) > 0 && alltrue([for action in permission.actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9]+$", action))]) && alltrue([for resource in permission.resources : resource == "*" || can(regex("^arn:aws[a-z-]*:", resource))])]), false))])}."
  }
}

variable "target_kms_key_arns" {
  description = "KMS keys of encrypted targets and dead-letter queues, by your own label. The role may then use them. Each key policy must allow the role too."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.target_kms_key_arns) : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", arn))])
    error_message = "target_kms_key_arns must be ARNs of KMS keys, not aliases. Got ${jsonencode(var.target_kms_key_arns)}."
  }

  validation {
    condition     = length(var.target_kms_key_arns) == 0 || var.role == null && length(var.subscribers) > 0
    error_message = "target_kms_key_arns gives rights to the role of the module. Leave it out with role or without subscribers."
  }
}

variable "role" {
  description = "Your own role that delivers events, as { arn }. It must trust events.amazonaws.com. By default the module makes one role with rights only for the targets and dead-letter queues."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role. Got \"${try(coalesce(var.role.arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.role == null || length(var.managed_policy_arns) == 0 && var.permissions_boundary_arn == null
    error_message = "managed_policy_arns and permissions_boundary_arn belong to the role of the module. Leave them out together with role."
  }
}

variable "managed_policy_arns" {
  description = "More policies for the role of the module, as ARNs."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies. Got ${jsonencode(var.managed_policy_arns)}."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of a policy that limits what the role of the module can do."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "subscriber_logs" {
  description = "Log of each delivery in CloudWatch Logs, off by default. level: ERROR or INFO (also the deliveries that worked). include_payload: ON_ERROR_ONLY or FULL, which writes every event into the log. disabled turns off single subscribers by label."
  type = object({
    create            = optional(bool, false)
    level             = optional(string, "ERROR")
    include_payload   = optional(string, "ON_ERROR_ONLY")
    disabled          = optional(set(string), [])
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["ERROR", "INFO"], var.subscriber_logs.level) && contains(["ON_ERROR_ONLY", "FULL"], var.subscriber_logs.include_payload)
    error_message = "subscriber_logs.level must be ERROR or INFO, and include_payload ON_ERROR_ONLY or FULL. Got \"${var.subscriber_logs.level}\" and \"${var.subscriber_logs.include_payload}\"."
  }

  validation {
    condition     = length(setsubtract(var.subscriber_logs.disabled, keys(var.subscribers))) == 0
    error_message = "subscriber_logs.disabled takes labels of subscribers: ${join(", ", keys(var.subscribers))}. Got ${join(", ", var.subscriber_logs.disabled)}."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.subscriber_logs.retention_in_days)
    error_message = "subscriber_logs.retention_in_days must be 0 (forever), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.subscriber_logs.retention_in_days}."
  }

  validation {
    condition     = !var.subscriber_logs.create || length(var.subscribers) > 0 && alltrue([for label in keys(var.subscribers) : length("${var.application}-${var.environment}-${var.name}-event-bus-${label}") <= 60])
    error_message = "subscriber_logs needs at least one subscriber, and <application>-<environment>-<name>-event-bus-<label> of at most 60 characters, the limit for a log delivery. Too long: ${join(", ", [for label in keys(var.subscribers) : label if length("${var.application}-${var.environment}-${var.name}-event-bus-${label}") > 60])}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Keys: publish_throttled and publish_failed for the bus, and <label>_dropped, <label>_dead_letters, <label>_dead_letters_failed and <label>_backlog_age for each subscriber. backlog_age exists only with an entry in thresholds, in milliseconds. disabled skips single keys."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), concat(var.existing_bus == null ? ["publish_throttled", "publish_failed"] : [], flatten([for label in keys(var.subscribers) : [for key in ["dropped", "dead_letters", "dead_letters_failed", "backlog_age"] : "${label}_${key}"]])))) == 0 && alltrue([for threshold in values(var.alarms.thresholds) : try(threshold >= 0, false)])
    error_message = "alarms.disabled and thresholds take these keys: ${join(", ", concat(var.existing_bus == null ? ["publish_throttled", "publish_failed"] : [], flatten([for label in keys(var.subscribers) : [for key in ["dropped", "dead_letters", "dead_letters_failed", "backlog_age"] : "${label}_${key}"]])))}. Thresholds are 0 or more. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }
}
