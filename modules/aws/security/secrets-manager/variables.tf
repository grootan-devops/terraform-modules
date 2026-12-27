variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the secret, and its value is lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces the secret, and its value is lost."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the secret, and its value is lost."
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
  description = "Additional tags of the secret and the alert rules. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "secret_name" {
  description = "Own name of the secret in place of <application>-<environment>-<name>, for services that want a fixed start, such as AmazonMSK_ or ecr-pullthroughcache/. A change replaces the secret, and its value is lost."
  type        = string
  default     = null

  validation {
    condition     = var.secret_name == null || can(regex("^[A-Za-z0-9/_+=.@-]{1,512}$", var.secret_name))
    error_message = "secret_name must be 1 to 512 letters, digits and / _ + = . @ -. Got \"${coalesce(var.secret_name, "null")}\"."
  }
}

variable "description" {
  description = "What the secret is for. AWS does not encrypt this text, so never write the value here."
  type        = string
  default     = null

  validation {
    condition     = length(coalesce(var.description, "-")) <= 2048
    error_message = "description must be at most 2048 characters. Got ${length(coalesce(var.description, "-"))}."
  }
}

variable "encryption" {
  description = "Encryption of the value: customer_key uses kms_key_arn, aws_key uses the key aws/secretsmanager. Other accounts cannot read a secret with aws_key. AWS always encrypts, so there is no off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. A change encrypts the current value again."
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

variable "recovery_window_in_days" {
  description = "Days in which you can restore the secret after it is deleted: 7 (default, the shortest that AWS allows) to 30. 0 deletes it at once and for good. A new value works only after an apply."
  type        = number
  default     = 7
  nullable    = false

  validation {
    condition     = contains(concat([0], range(7, 31)), var.recovery_window_in_days)
    error_message = "recovery_window_in_days must be 0 or a whole number from 7 to 30. Got ${var.recovery_window_in_days}."
  }
}

variable "reader_arns" {
  description = "Who may read the value, by your own label: IAM ARNs of roles, users or accounts (arn:aws:iam::<account>:root), also of other accounts. Written into the policy of the secret. Everybody here also needs kms:Decrypt on your key, and another account its own IAM policy."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.reader_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", arn))])
    error_message = "reader_arns must be IAM ARNs of accounts (:root), roles or users. * is not accepted: a secret is never public. Invalid labels: ${join(", ", [for label, arn in var.reader_arns : label if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", arn))])}."
  }
}

variable "writer_arns" {
  description = "Who may store a new value, but not read it, by your own label: IAM ARNs of roles, users or accounts, also of other accounts. They also need kms:GenerateDataKey and kms:Decrypt on your key."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.writer_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", arn))])
    error_message = "writer_arns must be IAM ARNs of accounts (:root), roles or users. * is not accepted. Invalid labels: ${join(", ", [for label, arn in var.writer_arns : label if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", arn))])}."
  }
}

variable "policy_statements" {
  description = "Own statements of the policy of the secret, by label (letters and digits), for what reader_arns and writer_arns cannot say. principals is a list of { type, identifiers }, with type AWS or Service. Allow with * needs a condition on the organization or account of the caller. A wrong Deny can lock you out."
  type = map(object({
    effect     = optional(string, "Allow")
    actions    = list(string)
    principals = list(object({ type = string, identifiers = list(string) }))
    conditions = optional(list(object({ test = string, variable = string, values = list(string) })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, statement in var.policy_statements : can(regex("^[A-Za-z0-9]{1,64}$", label)) && !contains(["ReadSecret", "WriteSecret"], label) && try(contains(["Allow", "Deny"], statement.effect), false)])
    error_message = "policy_statements need labels of 1 to 64 letters and digits, not ReadSecret or WriteSecret, and an effect of Allow or Deny. Got ${jsonencode({ for label, statement in var.policy_statements : label => try(statement.effect, null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex("^secretsmanager:[A-Za-z*]+$", action)) && (statement.effect == "Deny" || !strcontains(action, "*"))]), false)])
    error_message = "policy_statements[*].actions must be Secrets Manager actions such as secretsmanager:GetSecretValue. Only Deny takes *. Got ${jsonencode({ for label, statement in var.policy_statements : label => try(statement.actions, null) })}."
  }

  validation {
    condition = alltrue([for statement in values(var.policy_statements) : try(length(statement.principals) > 0 && alltrue([
      for principal in statement.principals : length(principal.identifiers) > 0 && alltrue([
        for identifier in principal.identifiers :
        principal.type == "AWS" ? identifier == "*" || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", identifier)) : principal.type == "Service" && can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", identifier))
      ])
    ]), false)])
    error_message = "policy_statements[*].principals need type AWS with IAM ARNs or *, or type Service with names such as appflow.amazonaws.com. Got ${jsonencode({ for label, statement in var.policy_statements : label => try(statement.principals, null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : "${condition.test} ${lower(condition.variable)}"])) == length(statement.conditions), false)])
    error_message = "policy_statements[*].conditions need values, and each pair of test and variable only once. Got ${jsonencode({ for label, statement in var.policy_statements : label => try([for condition in statement.conditions : "${condition.test} ${condition.variable}"], null) })}."
  }

  validation {
    condition = alltrue([for statement in values(var.policy_statements) : try(!anytrue([for principal in statement.principals : contains(principal.identifiers, "*")]) || (statement.effect == "Deny" ? length(statement.conditions) > 0 : anytrue([
      for condition in statement.conditions : contains(["aws:principalorgid", "aws:principalorgpaths", "aws:principalaccount"], lower(condition.variable)) && alltrue([for value in condition.values : can(regex("^([0-9]{12}$|o-[a-z0-9]{10,32}($|/))", value))]) && can(regex("^(ForAnyValue:)?String(Equals|EqualsIgnoreCase|Like)$", condition.test))
    ])), false)])
    error_message = "policy_statements with the principal * need a condition. For Allow it must be a String test on aws:PrincipalOrgID, aws:PrincipalOrgPaths or aws:PrincipalAccount: a secret is never public. Deny without a condition would lock out everybody, also you. Got ${jsonencode({ for label, statement in var.policy_statements : label => try([for condition in statement.conditions : "${condition.test} ${condition.variable}"], null) })}."
  }

  validation {
    condition = alltrue([for statement in values(var.policy_statements) : try(statement.effect == "Deny" || !contains(statement.principals[*].type, "Service") || anytrue([
      for condition in statement.conditions :
      contains(["aws:sourcearn", "aws:sourceaccount", "aws:sourceorgid"], lower(condition.variable)) &&
      !can(regex("(?i)(Not|Null|IfExists)", condition.test)) && alltrue([for value in condition.values : can(regex({
        "aws:sourceaccount" = "^[0-9]{12}$"
        "aws:sourceorgid"   = "^o-[a-z0-9]{10,32}$"
        "aws:sourcearn"     = "^arn:[a-z-]+:[a-z0-9-]+:[^:]*:([0-9]{12}:.+|:[^*?:].*)$"
      }[lower(condition.variable)], value))])
    ]), false)])
    error_message = "policy_statements that allow an AWS service need a condition on aws:SourceArn, aws:SourceAccount or aws:SourceOrgID that names an account, an ARN with an account, or an organization, or the service could act for somebody else. Got ${jsonencode({ for label, statement in var.policy_statements : label => try([for condition in statement.conditions : condition.variable], null) })}."
  }
}

variable "replicas" {
  description = "Read-only copies in other Regions, by Region name, off by default. Each one costs as much as a secret. kms_key_arn is a key of that Region, needed exactly when encryption is customer_key. Value, tags and policy are copied by AWS. A removed Region, or a new key for it, deletes the copy at once."
  type        = map(object({ kms_key_arn = optional(string, null) }))
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for region, replica in var.replicas : replica != null && can(regex("^[a-z]{2,}(-[a-z]+)+-[0-9]+$", region))])
    error_message = "replicas need Region names as keys, such as eu-west-1 = { kms_key_arn = \"...\" }, and no null. Got ${join(", ", keys(var.replicas))}."
  }

  validation {
    condition     = alltrue([for replica in values(var.replicas) : (var.encryption == "customer_key") == (try(replica.kms_key_arn, null) != null)])
    error_message = "replicas[*].kms_key_arn is needed exactly when encryption is customer_key. Wrong for: ${join(", ", [for region, replica in var.replicas : region if(var.encryption == "customer_key") != (try(replica.kms_key_arn, null) != null)])}."
  }

  validation {
    condition     = alltrue([for region, replica in var.replicas : try(replica.kms_key_arn, null) == null || can(regex("^arn:aws[a-z-]*:kms:${region}:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", replica.kms_key_arn))])
    error_message = "replicas[*].kms_key_arn must be the ARN of a KMS key in the Region of the replica. Got ${jsonencode({ for region, replica in var.replicas : region => try(replica.kms_key_arn, null) })}."
  }
}

variable "overwrite_replicas" {
  description = "true lets a new replica replace a secret that has the same name in that Region. That secret is lost."
  type        = bool
  default     = false
  nullable    = false
}

variable "rotation" {
  description = "Regular change of the value by a Lambda function of yours, off by default. lambda_arn, and either every_days (1 to 1000) or schedule, in UTC: rate(4 hours) or longer, or cron(0 <hours> <day> <month> <weekday> *). window_hours (1 to 24) is how long AWS may take, at most until midnight UTC. rotate_immediately = true also changes the value at apply. The secret must have a value first."
  type = object({
    lambda_arn         = string
    every_days         = optional(number, null)
    schedule           = optional(string, null)
    window_hours       = optional(number, null)
    rotate_immediately = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.rotation == null || can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_-]{1,128})?$", var.rotation.lambda_arn))
    error_message = "rotation.lambda_arn must be the ARN of a Lambda function, with or without a version or alias. Got \"${try(coalesce(var.rotation.lambda_arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.rotation == null || (try(var.rotation.every_days, null) == null) != (try(var.rotation.schedule, null) == null)
    error_message = "rotation needs exactly one of every_days and schedule."
  }

  validation {
    condition     = try(var.rotation.every_days, null) == null || try(var.rotation.every_days >= 1 && var.rotation.every_days <= 1000 && floor(var.rotation.every_days) == var.rotation.every_days, false)
    error_message = "rotation.every_days must be a whole number from 1 to 1000. Got ${try(coalesce(var.rotation.every_days, "null"), "null")}."
  }

  validation {
    condition = try(var.rotation.schedule, null) == null || anytrue([
      can(regex("^rate\\(([4-9]|[1-9][0-9]+) hours\\)$", var.rotation.schedule)),
      can(regex("^rate\\((1 day|([2-9]|[1-9][0-9]{1,2}) days)\\)$", var.rotation.schedule)),
      can(regex("^cron\\(0 [0-9,/*-]+ (\\? [0-9A-Z,/*-]+ [0-9A-Z,/*#-]+|[0-9A-Z,/*-]+ [0-9A-Z,/*-]+ \\?) \\*\\)$", var.rotation.schedule)) && !can(regex("^cron\\(0 (\\*|[0-9*]*/[1-3]) ", var.rotation.schedule)),
    ])
    error_message = "rotation.schedule must be rate(<4 or more> hours), rate(1 day), rate(<2 to 999> days) or cron(0 <hours> <day> <month> <weekday> *), with ? for either day or weekday, and at least 4 hours between two rotations. Got \"${try(coalesce(var.rotation.schedule, "null"), "null")}\"."
  }

  validation {
    condition     = try(var.rotation.window_hours, null) == null || contains(range(1, 25), try(var.rotation.window_hours, 0)) && try(var.rotation.window_hours <= tonumber(regex("^rate\\(([0-9]+) hours\\)$", var.rotation.schedule)[0]), true) && try(tonumber(regex("^cron\\(0 ([0-9]+) ", var.rotation.schedule)[0]) + var.rotation.window_hours <= 24, true)
    error_message = "rotation.window_hours must be a whole number from 1 to 24, not longer than the time between two rotations, and the window must end before midnight UTC. Got ${try(coalesce(var.rotation.window_hours, "null"), "null")}."
  }
}

variable "alerts" {
  description = "Messages about this secret to an SNS topic, by your own label, off by default. events: value_changed, rotation_failed, replication_failed, deleted, policy_changed; default all but value_changed. enabled = false pauses it. All but value_changed need a CloudTrail trail in this Region. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["deleted", "policy_changed", "replication_failed", "rotation_failed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-secrets-manager-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-secrets-manager-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["deleted", "policy_changed", "replication_failed", "rotation_failed", "value_changed"])) == 0, false)])
    error_message = "alerts[*].events takes value_changed, rotation_failed, replication_failed, deleted and policy_changed, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }
}
