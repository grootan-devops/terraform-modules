variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Letters, digits, - and _. A change replaces the topic."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9A-Za-z_-]+$", var.application))
    error_message = "application must have only letters, digits, - and _. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces the topic."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Letters, digits, - and _. A FIFO topic also gets .fifo at the end. A change replaces the topic."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9A-Za-z_-]+$", var.name))
    error_message = "name must have only letters, digits, - and _. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "The name <application>-<environment>-<name> must be at most 200 characters, because it is also part of other names. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the topic, roles, log groups and alarms. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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
  description = "Encryption of the messages: customer_key uses kms_key_arn, aws_key uses alias/aws/sns. With aws_key, AWS services such as CloudWatch alarms, EventBridge and S3 cannot send to the topic."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. Also encrypts the delivery logs. Each service that sends to the topic needs a statement in the policy of the key."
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

variable "display_name" {
  description = "Name of the sender in emails, and the start of each SMS. At most 100 characters."
  type        = string
  default     = null

  validation {
    condition     = var.display_name == null || try(length(var.display_name) >= 1 && length(var.display_name) <= 100, false)
    error_message = "display_name must be 1 to 100 characters. Got ${length(coalesce(var.display_name, "-"))}."
  }
}

variable "maximum_message_size" {
  description = "Largest message in bytes, 1024 to 1048576. Above 262144 (default), the topic can have at most 100 subscriptions, and only queues, functions and Firehose streams."
  type        = number
  default     = 262144
  nullable    = false

  validation {
    condition     = floor(var.maximum_message_size) == var.maximum_message_size && var.maximum_message_size >= 1024 && var.maximum_message_size <= 1048576
    error_message = "maximum_message_size must be a whole number from 1024 to 1048576. Got ${var.maximum_message_size}."
  }
}

variable "tracing" {
  description = "X-Ray: PassThrough (default) hands on the trace of the sender. Active also sends own trace data, which costs money and needs a resource policy in X-Ray, see the README."
  type        = string
  default     = "PassThrough"
  nullable    = false

  validation {
    condition     = contains(["PassThrough", "Active"], var.tracing)
    error_message = "tracing must be PassThrough or Active. Got \"${var.tracing}\"."
  }
}

variable "fifo" {
  description = "FIFO topic: messages in order and without copies, only to SQS queues. enabled replaces the topic when changed. content_based_deduplication finds copies by the text. throughput_scope: MessageGroup is faster, and can never go back to Topic. archive_retention_days (1 to 365) keeps the messages for a replay, costs money and blocks a delete of the topic."
  type = object({
    enabled                     = optional(bool, false)
    content_based_deduplication = optional(bool, false)
    throughput_scope            = optional(string, "Topic")
    archive_retention_days      = optional(number, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["Topic", "MessageGroup"], var.fifo.throughput_scope)
    error_message = "fifo.throughput_scope must be Topic or MessageGroup. Got \"${var.fifo.throughput_scope}\"."
  }

  validation {
    condition     = var.fifo.archive_retention_days == null || contains(range(1, 366), coalesce(var.fifo.archive_retention_days, 1))
    error_message = "fifo.archive_retention_days must be a whole number from 1 to 365. Got ${coalesce(var.fifo.archive_retention_days, 1)}."
  }

  validation {
    condition     = var.fifo.enabled || !var.fifo.content_based_deduplication && var.fifo.throughput_scope == "Topic" && var.fifo.archive_retention_days == null
    error_message = "content_based_deduplication, throughput_scope and archive_retention_days need fifo.enabled = true."
  }
}

variable "https_delivery" {
  description = "How SNS sends to HTTPS addresses, for all of them. Null uses the defaults of AWS. retries (0 to 100) is the sum of all: no_delay_retries at once, then min_delay_retries, then the rest with a growing delay (backoff: linear, arithmetic, geometric, exponential), then max_delay_retries. Delays are 1 to 3600 seconds, and all together at most 3600. max_per_second limits the speed. allow_overrides = false ignores https_delivery of a subscription."
  type = object({
    retries           = optional(number, 3)
    no_delay_retries  = optional(number, 0)
    min_delay_retries = optional(number, 0)
    max_delay_retries = optional(number, 0)
    min_delay_seconds = optional(number, 20)
    max_delay_seconds = optional(number, 20)
    backoff           = optional(string, "linear")
    max_per_second    = optional(number, null)
    content_type      = optional(string, null)
    allow_overrides   = optional(bool, true)
  })
  default = null

  validation {
    condition     = var.https_delivery == null || try(alltrue([for number in [var.https_delivery.retries, var.https_delivery.no_delay_retries, var.https_delivery.min_delay_retries, var.https_delivery.max_delay_retries] : number >= 0 && floor(number) == number]) && var.https_delivery.retries <= 100 && var.https_delivery.no_delay_retries + var.https_delivery.min_delay_retries + var.https_delivery.max_delay_retries <= var.https_delivery.retries, false)
    error_message = "https_delivery: retries must be a whole number from 0 to 100, and no_delay_retries, min_delay_retries and max_delay_retries together not more than retries. Got ${jsonencode(var.https_delivery)}."
  }

  validation {
    condition     = var.https_delivery == null || try(alltrue([for number in [var.https_delivery.min_delay_seconds, var.https_delivery.max_delay_seconds] : number >= 1 && number <= 3600 && floor(number) == number]) && var.https_delivery.min_delay_seconds <= var.https_delivery.max_delay_seconds && (var.https_delivery.retries - var.https_delivery.no_delay_retries - var.https_delivery.max_delay_retries) * var.https_delivery.min_delay_seconds + var.https_delivery.max_delay_retries * var.https_delivery.max_delay_seconds <= 3600, false)
    error_message = "https_delivery: min_delay_seconds and max_delay_seconds must be whole numbers from 1 to 3600, the smaller one first, and all delays together at most 3600 seconds. Got ${jsonencode(var.https_delivery)}."
  }

  validation {
    condition     = var.https_delivery == null || try(contains(["linear", "arithmetic", "geometric", "exponential"], var.https_delivery.backoff) && (var.https_delivery.max_per_second == null || try(var.https_delivery.max_per_second >= 1 && floor(var.https_delivery.max_per_second) == var.https_delivery.max_per_second, false)), false)
    error_message = "https_delivery: backoff must be linear, arithmetic, geometric or exponential, and max_per_second a whole number from 1. Got ${jsonencode(var.https_delivery)}."
  }

  validation {
    condition     = try(var.https_delivery.content_type, null) == null || contains(["application/json", "text/plain"], try(coalesce(var.https_delivery.content_type, "null"), "null"))
    error_message = "https_delivery.content_type must be application/json or text/plain. Other types work only in a subscription with raw_message_delivery."
  }
}

variable "publishers" {
  description = "AWS services that may send to the topic, by your own label (lowercase letters and digits): the ARN of an S3 bucket of this account, CloudWatch alarm, Backup vault, CloudTrail trail, RDS resource, SES configuration set (events of integration/ses/sending) or budget. * is allowed in the last part, such as alarm:*. For other services, such as EventBridge, use policy_statements. Needs customer_key."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for label in keys(var.publishers) : can(regex("^[a-z][a-z0-9]{0,63}$", label))])
    error_message = "publishers labels must start with a lowercase letter and have only lowercase letters and digits, because they are part of a Sid. Got ${join(", ", keys(var.publishers))}."
  }

  validation {
    condition     = alltrue([for arn in values(var.publishers) : can(regex(local.publisher_pattern, arn))])
    error_message = "publishers must be ARNs of an S3 bucket, CloudWatch alarm, Backup vault, CloudTrail trail, RDS resource, SES configuration set or identity, or budget. For other services use policy_statements. Invalid labels: ${join(", ", [for label, arn in var.publishers : label if !can(regex(local.publisher_pattern, arn))])}."
  }

  validation {
    condition     = !var.fifo.enabled || alltrue([for arn in values(var.publishers) : !can(regex("^arn:aws[a-z-]*:(backup|s3|ses):", arn))])
    error_message = "S3, Backup and SES cannot send to a FIFO topic. Invalid labels: ${join(", ", [for label, arn in var.publishers : label if can(regex("^arn:aws[a-z-]*:(backup|s3|ses):", arn))])}."
  }

  validation {
    condition     = length(var.publishers) == 0 || var.encryption == "customer_key"
    error_message = "publishers need encryption customer_key: AWS services cannot use alias/aws/sns, and their messages would not arrive."
  }
}

variable "policy_statements" {
  description = "More Allow statements of the topic policy, by Sid (letters and digits), for other accounts, your organization and other AWS services. actions such as SNS:Publish or SNS:Subscribe, service_principals, aws_principals (IAM ARNs, or * with a condition on the organization or account), conditions. A service needs a condition on aws:SourceArn, aws:SourceAccount or the source organization."
  type = map(object({
    actions            = list(string)
    service_principals = optional(list(string), [])
    aws_principals     = optional(list(string), [])
    conditions         = optional(list(object({ test = string, variable = string, values = list(string) })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for sid, statement in var.policy_statements : statement != null && can(regex("^[A-Za-z0-9]{1,100}$", sid)) && sid != "DenyInsecureTransport" && !startswith(sid, "Publisher")])
    error_message = "policy_statements need a Sid of 1 to 100 letters and digits as the key, not DenyInsecureTransport and not starting with Publisher, and must not be null. Got ${join(", ", keys(var.policy_statements))}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex("^(SNS|sns):[A-Za-z]+$", action))]), false)])
    error_message = "policy_statements[*].actions must be SNS actions such as SNS:Publish, without *. Got ${jsonencode({ for sid, statement in var.policy_statements : sid => try(statement.actions, null) })}."
  }

  validation {
    condition = alltrue([for statement in values(var.policy_statements) : try(
      length(statement.service_principals) + length(statement.aws_principals) > 0 &&
      alltrue([for principal in statement.service_principals : can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", principal))]) &&
      alltrue([for principal in statement.aws_principals : principal == "*" || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", principal))]),
    false)])
    error_message = "policy_statements need service_principals such as events.amazonaws.com, or aws_principals: IAM ARNs of accounts (:root), roles or users, or *. Got ${jsonencode({ for sid, statement in var.policy_statements : sid => try(concat(statement.service_principals, statement.aws_principals), null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : "${condition.test} ${lower(condition.variable)}"])) == length(statement.conditions), false)])
    error_message = "policy_statements[*].conditions need values, and each pair of test and variable only once. Got ${jsonencode({ for sid, statement in var.policy_statements : sid => try([for condition in statement.conditions : "${condition.test} ${condition.variable}"], null) })}."
  }

  validation {
    condition = alltrue([for statement in values(var.policy_statements) : try(!contains(statement.aws_principals, "*") || anytrue([
      for condition in statement.conditions :
      (condition.test == "StringEquals" && contains(["aws:principalorgid", "aws:principalaccount"], lower(condition.variable))) ||
      (contains(["ForAnyValue:StringEquals", "ForAnyValue:StringLike"], condition.test) && lower(condition.variable) == "aws:principalorgpaths" && alltrue([for value in condition.values : can(regex("^o-[a-z0-9]{10,32}/", value))]))
    ]), false)])
    error_message = "policy_statements with the principal * need StringEquals on aws:PrincipalOrgID or aws:PrincipalAccount, or ForAnyValue:StringLike on aws:PrincipalOrgPaths with paths that start with the ID of your organization, such as o-a1b2c3d4e5/*: a topic is never public. Got ${jsonencode({ for sid, statement in var.policy_statements : sid => try([for condition in statement.conditions : "${condition.test} ${condition.variable}"], null) })}."
  }

  validation {
    condition = alltrue([for statement in values(var.policy_statements) : try(length(statement.service_principals) == 0 || anytrue([
      for condition in statement.conditions :
      contains(["aws:sourcearn", "aws:sourceaccount", "aws:sourceorgid", "aws:sourceorgpaths"], lower(condition.variable)) &&
      !can(regex("(?i)(Not|Null|IfExists)", condition.test)) && alltrue([for value in condition.values : can(regex({
        "aws:sourceaccount"  = "^[0-9]{12}$"
        "aws:sourceorgid"    = "^o-[a-z0-9]{10,32}$"
        "aws:sourceorgpaths" = "^o-[a-z0-9]{10,32}/"
        "aws:sourcearn"      = "^arn:[a-z-]+:[a-z0-9-]+:[^:]*:([0-9]{12}:.+|:[^*?:].*)$"
      }[lower(condition.variable)], value))])
    ]), false)])
    error_message = "policy_statements that allow an AWS service need a condition on aws:SourceArn, aws:SourceAccount, aws:SourceOrgID or aws:SourceOrgPaths, without a Not, Null or IfExists test. The value must name an account, an organization, or an ARN with an account or bucket, or the service could act for somebody else. Got ${jsonencode({ for sid, statement in var.policy_statements : sid => try(statement.conditions, null) })}."
  }

  validation {
    condition     = var.encryption == "customer_key" || alltrue([for statement in values(var.policy_statements) : try(length(statement.service_principals) == 0, false)])
    error_message = "policy_statements with service_principals need encryption customer_key: AWS services cannot use alias/aws/sns, and their messages would not arrive."
  }
}

variable "subscriptions" {
  description = "Who gets the messages, by your own label. protocol: lambda (default), sqs, firehose, https, email, email-json or sms. endpoint_arn for the first three, endpoint (address or phone number) for the others. dead_letter_queue_arn keeps messages that fail. filter_policy is JSON, filter_policy_scope MessageAttributes or MessageBody. https_delivery, auto_confirm and confirm_timeout_in_minutes are for https, replay for a FIFO topic with an archive, sns_principal for a function in another Region. See the README."
  type = map(object({
    protocol                   = optional(string, "lambda")
    endpoint_arn               = optional(string, null)
    endpoint                   = optional(string, null)
    dead_letter_queue_arn      = optional(string, null)
    raw_message_delivery       = optional(bool, false)
    filter_policy              = optional(string, null)
    filter_policy_scope        = optional(string, null)
    auto_confirm               = optional(bool, false)
    confirm_timeout_in_minutes = optional(number, 1)
    sns_principal              = optional(string, "sns.amazonaws.com")
    replay                     = optional(object({ from = string, to = optional(string, null) }), null)
    https_delivery = optional(object({
      retries           = optional(number, 3)
      no_delay_retries  = optional(number, 0)
      min_delay_retries = optional(number, 0)
      max_delay_retries = optional(number, 0)
      min_delay_seconds = optional(number, 20)
      max_delay_seconds = optional(number, 20)
      backoff           = optional(string, "linear")
      max_per_second    = optional(number, null)
      content_type      = optional(string, null)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, subscription in var.subscriptions : subscription != null && can(regex("^[a-z][a-z0-9_-]{0,63}$", label))])
    error_message = "subscriptions must not be null, and labels start with a lowercase letter and have at most 64 lowercase letters, digits, - and _. Got ${join(", ", keys(var.subscriptions))}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(contains(keys(local.endpoint_patterns), subscription.protocol), false)])
    error_message = "subscriptions[*].protocol must be ${join(", ", keys(local.endpoint_patterns))}. http is not offered, because it is not encrypted. Got ${jsonencode({ for label, subscription in var.subscriptions : label => try(subscription.protocol, null) })}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(contains(["firehose", "lambda", "sqs"], subscription.protocol) ? subscription.endpoint == null && can(regex(local.endpoint_patterns[subscription.protocol], subscription.endpoint_arn)) : subscription.endpoint_arn == null && can(regex(local.endpoint_patterns[subscription.protocol], subscription.endpoint)), false)])
    error_message = "subscriptions need endpoint_arn for lambda (the default protocol), sqs and firehose, with the ARN of such a resource, and endpoint for https (https://...), email, email-json and sms (+14155550100). Set protocol = \"sqs\" for a queue. Got ${jsonencode({ for label, subscription in var.subscriptions : label => try("${subscription.protocol}: ${coalesce(subscription.endpoint_arn, subscription.endpoint, "null")}", null) })}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(subscription.dead_letter_queue_arn == null || can(regex(local.endpoint_patterns["sqs"], subscription.dead_letter_queue_arn)) && endswith(subscription.dead_letter_queue_arn, ".fifo") == var.fifo.enabled, false)])
    error_message = "subscriptions[*].dead_letter_queue_arn must be the ARN of a queue: a FIFO queue for a FIFO topic, else a standard queue. Got ${jsonencode({ for label, subscription in var.subscriptions : label => try(subscription.dead_letter_queue_arn, null) })}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(var.fifo.enabled ? subscription.protocol == "sqs" : subscription.protocol != "sqs" || !endswith(subscription.endpoint_arn, ".fifo"), false)])
    error_message = "A FIFO topic sends only to SQS queues, and a standard topic not to FIFO queues. Got ${jsonencode({ for label, subscription in var.subscriptions : label => try("${subscription.protocol}: ${coalesce(subscription.endpoint_arn, subscription.endpoint, "null")}", null) })}."
  }

  validation {
    condition     = var.maximum_message_size <= 262144 || length(var.subscriptions) <= 100 && alltrue([for subscription in values(var.subscriptions) : try(contains(["firehose", "lambda", "sqs"], subscription.protocol), false)])
    error_message = "maximum_message_size above 262144 allows at most 100 subscriptions, and only with protocol sqs, lambda or firehose. Got ${length(var.subscriptions)}: ${join(", ", distinct([for subscription in values(var.subscriptions) : try(subscription.protocol, "null")]))}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(!subscription.raw_message_delivery || contains(["firehose", "https", "sqs"], subscription.protocol), false)])
    error_message = "subscriptions[*].raw_message_delivery works only with sqs, firehose and https. Invalid labels: ${join(", ", [for label, subscription in var.subscriptions : label if !try(!subscription.raw_message_delivery || contains(["firehose", "https", "sqs"], subscription.protocol), false)])}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(subscription.filter_policy == null ? subscription.filter_policy_scope == null : length(keys(jsondecode(subscription.filter_policy))) > 0 && contains(["MessageAttributes", "MessageBody"], coalesce(subscription.filter_policy_scope, "MessageAttributes")), false)])
    error_message = "subscriptions[*].filter_policy must be a JSON object with at least one key, and filter_policy_scope MessageAttributes or MessageBody, only together with filter_policy. Invalid labels: ${join(", ", [for label, subscription in var.subscriptions : label if !try(subscription.filter_policy == null ? subscription.filter_policy_scope == null : length(keys(jsondecode(subscription.filter_policy))) > 0 && contains(["MessageAttributes", "MessageBody"], coalesce(subscription.filter_policy_scope, "MessageAttributes")), false)])}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(subscription.filter_policy == null || subscription.filter_policy_scope == "MessageBody" || length(keys(jsondecode(subscription.filter_policy))) <= 5 && alltrue([for key, value in jsondecode(subscription.filter_policy) : can(value[0])]), false)])
    error_message = "subscriptions[*].filter_policy for attributes allows at most 5 keys, each with a list, such as { event = [\"paid\"] }. For nested keys set filter_policy_scope = \"MessageBody\". Invalid labels: ${join(", ", [for label, subscription in var.subscriptions : label if !try(subscription.filter_policy == null || subscription.filter_policy_scope == "MessageBody" || length(keys(jsondecode(subscription.filter_policy))) <= 5 && alltrue([for key, value in jsondecode(subscription.filter_policy) : can(value[0])]), false)])}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(subscription.protocol == "https" || !subscription.auto_confirm && subscription.confirm_timeout_in_minutes == 1 && subscription.https_delivery == null, false)])
    error_message = "auto_confirm, confirm_timeout_in_minutes and https_delivery work only with protocol https. Invalid labels: ${join(", ", [for label, subscription in var.subscriptions : label if !try(subscription.protocol == "https" || !subscription.auto_confirm && subscription.confirm_timeout_in_minutes == 1 && subscription.https_delivery == null, false)])}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(contains(range(1, 61), subscription.confirm_timeout_in_minutes), false)])
    error_message = "subscriptions[*].confirm_timeout_in_minutes must be a whole number from 1 to 60. Got ${jsonencode({ for label, subscription in var.subscriptions : label => try(subscription.confirm_timeout_in_minutes, null) })}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(can(regex("^sns(\\.[a-z0-9-]+)?\\.amazonaws\\.com$", subscription.sns_principal)) && (subscription.protocol == "lambda" || subscription.sns_principal == "sns.amazonaws.com"), false)])
    error_message = "subscriptions[*].sns_principal must be sns.amazonaws.com or sns.<region>.amazonaws.com, and works only with protocol lambda. Got ${jsonencode({ for label, subscription in var.subscriptions : label => try(subscription.sns_principal, null) })}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(subscription.replay == null || var.fifo.archive_retention_days != null && alltrue([for time in compact([subscription.replay.from, subscription.replay.to]) : can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\\.[0-9]{3})?Z$", time)) && can(formatdate("YYYY", time))]) && (subscription.replay.to == null || timecmp(subscription.replay.from, coalesce(subscription.replay.to, subscription.replay.from)) < 0), false)])
    error_message = "subscriptions[*].replay needs fifo.archive_retention_days, and from and to as times in UTC such as 2026-10-01T10:00:00.000Z, with to after from. Got ${jsonencode({ for label, subscription in var.subscriptions : label => try(subscription.replay, null) })}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(subscription.https_delivery == null || alltrue([for number in [subscription.https_delivery.retries, subscription.https_delivery.no_delay_retries, subscription.https_delivery.min_delay_retries, subscription.https_delivery.max_delay_retries] : number >= 0 && floor(number) == number]) && subscription.https_delivery.retries <= 100 && subscription.https_delivery.no_delay_retries + subscription.https_delivery.min_delay_retries + subscription.https_delivery.max_delay_retries <= subscription.https_delivery.retries, false)])
    error_message = "subscriptions[*].https_delivery: retries must be a whole number from 0 to 100, and no_delay_retries, min_delay_retries and max_delay_retries together not more than retries. Got ${jsonencode({ for label, subscription in var.subscriptions : label => try(subscription.https_delivery, null) })}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(subscription.https_delivery == null || alltrue([for number in [subscription.https_delivery.min_delay_seconds, subscription.https_delivery.max_delay_seconds] : number >= 1 && number <= 3600 && floor(number) == number]) && subscription.https_delivery.min_delay_seconds <= subscription.https_delivery.max_delay_seconds && (subscription.https_delivery.retries - subscription.https_delivery.no_delay_retries - subscription.https_delivery.max_delay_retries) * subscription.https_delivery.min_delay_seconds + subscription.https_delivery.max_delay_retries * subscription.https_delivery.max_delay_seconds <= 3600, false)])
    error_message = "subscriptions[*].https_delivery: min_delay_seconds and max_delay_seconds must be whole numbers from 1 to 3600, the smaller one first, and all delays together at most 3600 seconds. Got ${jsonencode({ for label, subscription in var.subscriptions : label => try(subscription.https_delivery, null) })}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(subscription.https_delivery == null || contains(["linear", "arithmetic", "geometric", "exponential"], subscription.https_delivery.backoff) && (subscription.https_delivery.max_per_second == null || try(subscription.https_delivery.max_per_second >= 1 && floor(subscription.https_delivery.max_per_second) == subscription.https_delivery.max_per_second, false)), false)])
    error_message = "subscriptions[*].https_delivery: backoff must be linear, arithmetic, geometric or exponential, and max_per_second a whole number from 1. Got ${jsonencode({ for label, subscription in var.subscriptions : label => try(subscription.https_delivery, null) })}."
  }

  validation {
    condition     = alltrue([for subscription in values(var.subscriptions) : try(subscription.https_delivery.content_type, null) == null || try(contains(subscription.raw_message_delivery ? local.raw_content_types : ["application/json", "text/plain"], subscription.https_delivery.content_type), false)])
    error_message = "subscriptions[*].https_delivery.content_type must be application/json or text/plain, or with raw_message_delivery one of ${join(", ", local.raw_content_types)}."
  }
}

variable "firehose_role" {
  description = "Role that SNS uses for subscriptions with protocol firehose. The module creates one when it is needed. role = { arn } uses your own. managed_policy_arns and permissions_boundary_arn are for the created role."
  type = object({
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.firehose_role.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.firehose_role.role.arn)) && length(var.firehose_role.managed_policy_arns) == 0 && var.firehose_role.permissions_boundary_arn == null
    error_message = "firehose_role.role.arn must be the ARN of an IAM role, without managed_policy_arns and permissions_boundary_arn, which are for the role of the module."
  }

  validation {
    condition     = alltrue([for arn in concat(var.firehose_role.managed_policy_arns, compact([var.firehose_role.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "firehose_role.managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies. Got ${join(", ", concat(var.firehose_role.managed_policy_arns, compact([var.firehose_role.permissions_boundary_arn])))}."
  }
}

variable "delivery_logs" {
  description = "Logs about each delivery in CloudWatch, off by default. types: lambda, sqs, firehose, https. success_sample_rate is the percentage of successful deliveries to log; 0 (default) logs only failures. retention_in_days is 3 by default. The logs use the encryption of the topic. role = { arn } uses your own role; managed_policy_arns and permissions_boundary_arn are for the created one."
  type = object({
    create                   = optional(bool, false)
    types                    = optional(set(string), ["firehose", "https", "lambda", "sqs"])
    success_sample_rate      = optional(number, 0)
    retention_in_days        = optional(number, 3)
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(var.delivery_logs.types) > 0 && length(setsubtract(var.delivery_logs.types, ["firehose", "https", "lambda", "sqs"])) == 0
    error_message = "delivery_logs.types takes firehose, https, lambda and sqs, at least one. Got ${join(", ", var.delivery_logs.types)}. AWS has no such logs for email, and SMS logs are in account-settings/sns."
  }

  validation {
    condition     = contains(range(0, 101), var.delivery_logs.success_sample_rate)
    error_message = "delivery_logs.success_sample_rate must be a whole number from 0 to 100. Got ${var.delivery_logs.success_sample_rate}."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.delivery_logs.retention_in_days)
    error_message = "delivery_logs.retention_in_days must be 0 (forever), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.delivery_logs.retention_in_days}."
  }

  validation {
    condition     = var.delivery_logs.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.delivery_logs.role.arn)) && length(var.delivery_logs.managed_policy_arns) == 0 && var.delivery_logs.permissions_boundary_arn == null
    error_message = "delivery_logs.role.arn must be the ARN of an IAM role, without managed_policy_arns and permissions_boundary_arn, which are for the role of the module."
  }

  validation {
    condition     = alltrue([for arn in concat(var.delivery_logs.managed_policy_arns, compact([var.delivery_logs.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "delivery_logs.managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies. Got ${join(", ", concat(var.delivery_logs.managed_policy_arns, compact([var.delivery_logs.permissions_boundary_arn])))}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. disabled skips single alarms and thresholds changes them. Keys: notifications_failed, redriven_to_dlq, redrive_failed, invalid_attributes, invalid_message_body, and messages_published, which exists only with a threshold. sns_topic_arn must be another topic."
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
    error_message = "alarms.sns_topic_arn must be the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds take ${join(", ", local.alarm_keys)}. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold > 0, false)])
    error_message = "alarms.thresholds must be above 0. Got ${jsonencode(var.alarms.thresholds)}."
  }
}
