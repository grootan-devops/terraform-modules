variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. The cluster itself has no name in AWS, only this tag."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change keeps the cluster, but makes the role, streams, alarms and alerts again."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 100
    error_message = "The name <application>-<environment>-<name> must be at most 100 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the cluster, the streams, the role, the alarms and the alerts. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries, because AWS allows 50 and the module adds 4. Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags must not use keys that start with aws:. Got ${join(", ", keys(var.tags))}."
  }
}

variable "encryption" {
  description = "Encryption of the cluster and its streams inside DSQL: customer_key uses kms_key_arn, aws_key uses the key that AWS owns, at no cost. AWS always encrypts, so there is no off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. Its policy must allow dsql.amazonaws.com. A change works in place, without downtime; keep the old key until it is done. Without the key nobody can connect."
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

variable "deletion_protection" {
  description = "true (default): Terraform cannot delete the cluster. false: Terraform may delete it, after an apply with this value. In AWS the protection is always on, so the console and the AWS CLI must turn it off themselves, also with false."
  type        = bool
  default     = true
  nullable    = false
}

variable "witness_region" {
  description = "Third Region for a cluster in two Regions, such as us-west-2. It keeps only a part of the log, no data, and nobody can connect there. The same value in both calls, together with peer. Decide it at the start: it can never be set, changed or removed later, and the plan stops."
  type        = string
  default     = null

  validation {
    condition     = var.witness_region == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]{1,2}$", var.witness_region))
    error_message = "witness_region must be a Region such as us-west-2. Got \"${coalesce(var.witness_region, "null")}\"."
  }
}

variable "peer" {
  description = "The cluster in the other Region, as { arn }: the output arn of the other call of this module. Both calls name each other, in the same apply. It cannot change later."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.peer == null ? true : can(regex("^arn:aws[a-z-]*:dsql:[a-z0-9-]+:[0-9]{12}:cluster/[a-z0-9]{26}$", var.peer.arn))
    error_message = "peer.arn must be the ARN of a DSQL cluster. Got \"${try(coalesce(var.peer.arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.peer == null || var.witness_region != null
    error_message = "peer needs witness_region, with the same value as in the call for the other Region."
  }

  validation {
    condition     = var.peer == null || var.witness_region == null || try(split(":", var.peer.arn)[3], "") != coalesce(var.witness_region, "none")
    error_message = "peer.arn must be in another Region than witness_region. Got \"${try(coalesce(var.peer.arn, "null"), "null")}\"."
  }
}

variable "public_access" {
  description = "false (default): only connections that come through a VPC endpoint are allowed. true: also connections from the internet. IAM is needed in both cases."
  type        = bool
  default     = false
  nullable    = false
}

variable "vpc_ids" {
  description = "Only connections from these VPCs are allowed. By default every VPC with an endpoint for the cluster is. Not with public_access."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for id in var.vpc_ids : can(regex("^vpc-[0-9a-f]{8,17}$", id))])
    error_message = "vpc_ids must be VPC IDs. Got ${jsonencode(var.vpc_ids)}."
  }

  validation {
    condition     = length(var.vpc_ids) == 0 || !var.public_access
    error_message = "vpc_ids and public_access = true contradict each other. Use one of them."
  }
}

variable "policy_statements" {
  description = "Own statements of the policy of the cluster, by label (letters and digits). effect: Allow or Deny. principals: ARNs of roles and users in this account, or *. The resource is always this cluster. Most useful is a Deny, for example of dsql:DbConnectAdmin for everybody except one role. AWS refuses an Allow for everybody."
  type = map(object({
    effect     = string
    actions    = list(string)
    principals = list(string)
    conditions = optional(list(object({ test = string, variable = string, values = list(string) })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, statement in var.policy_statements : can(regex("^[A-Za-z0-9]{1,64}$", label)) && label != "DenyConnectionsFromOutside" && try(contains(["Allow", "Deny"], statement.effect), false)])
    error_message = "policy_statements need labels of 1 to 64 letters and digits, not DenyConnectionsFromOutside, and an effect of Allow or Deny. Got ${jsonencode({ for label, statement in var.policy_statements : label => try(statement.effect, null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex("^dsql:[A-Za-z*]+$", action)) && (statement.effect == "Deny" || !strcontains(action, "*"))]), false)])
    error_message = "policy_statements[*].actions must be DSQL actions such as dsql:DbConnect. Only Deny takes *. Got ${jsonencode({ for label, statement in var.policy_statements : label => try(statement.actions, null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(length(statement.principals) > 0 && alltrue([for principal in statement.principals : principal == "*" || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", principal))]), false)])
    error_message = "policy_statements[*].principals must be ARNs of IAM roles or users, or *. AWS allows no services here. Got ${jsonencode({ for label, statement in var.policy_statements : label => try(statement.principals, null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : "${condition.test} ${lower(condition.variable)}"])) == length(statement.conditions), false)])
    error_message = "policy_statements[*].conditions need values, and each pair of test and variable only once. Got ${jsonencode({ for label, statement in var.policy_statements : label => try([for condition in statement.conditions : "${condition.test} ${condition.variable}"], null) })}."
  }

  validation {
    condition = alltrue([for statement in values(var.policy_statements) : try(!contains(statement.principals, "*") || (statement.effect == "Deny" ? length(statement.conditions) > 0 || alltrue([for action in statement.actions : !strcontains(action, "*")]) : anytrue([
      for condition in statement.conditions : condition.test == "StringEquals" && contains(["aws:principalaccount", "aws:principalarn", "aws:principalorgid", "aws:sourcevpc", "aws:sourcevpce"], lower(condition.variable))
    ])), false)])
    error_message = "policy_statements with the principal *: a Deny needs conditions or actions without *, or it locks everybody out. An Allow needs StringEquals with aws:PrincipalAccount, aws:PrincipalArn, aws:PrincipalOrgID, aws:SourceVpc or aws:SourceVpce."
  }
}

variable "streams" {
  description = "Sends every change of every table to Kinesis, by your own label, at most 5. kinesis_stream_arn: a stream in the same account and Region. kms_key_arn: the KMS key of that stream, if it has one of yours. It costs money for each change. A change of kinesis_stream_arn makes the stream again, and the changes between are lost."
  type = map(object({
    kinesis_stream_arn = string
    kms_key_arn        = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.streams) <= 5 && alltrue([for label in keys(var.streams) : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", label)) && length(label) <= 32])
    error_message = "streams takes at most 5 entries, with labels of 1 to 32 lowercase letters, digits and single -, a letter first. Got ${join(", ", keys(var.streams))}."
  }

  validation {
    condition     = alltrue([for stream in values(var.streams) : try(can(regex("^arn:aws[a-z-]*:kinesis:[a-z0-9-]+:[0-9]{12}:stream/[A-Za-z0-9_.-]{1,128}$", stream.kinesis_stream_arn)), false)])
    error_message = "streams[*].kinesis_stream_arn must be the ARN of a Kinesis data stream. Got ${jsonencode({ for label, stream in var.streams : label => try(stream.kinesis_stream_arn, null) })}."
  }

  validation {
    condition     = alltrue([for stream in values(var.streams) : try(stream.kms_key_arn, null) == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", stream.kms_key_arn))])
    error_message = "streams[*].kms_key_arn must be the ARN of a KMS key, not an alias. Got ${jsonencode({ for label, stream in var.streams : label => try(stream.kms_key_arn, null) })}."
  }

  validation {
    condition     = length(var.streams) == 0 || var.witness_region == null || var.peer != null
    error_message = "streams need a cluster that is ready. With witness_region it is ready only when peer is set too."
  }
}

variable "role" {
  description = "Your own role for streams, as { arn }. It must trust dsql.amazonaws.com and may write to the Kinesis streams. By default the module makes one with only these rights. A change makes the streams again."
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

  validation {
    condition     = length(var.streams) > 0 || var.role == null && length(var.managed_policy_arns) == 0 && var.permissions_boundary_arn == null
    error_message = "role, managed_policy_arns and permissions_boundary_arn are only for streams. Leave them out without streams."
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

variable "backup" {
  description = "Adds the cluster to an existing AWS Backup plan: plan_id, and role_arn of a role that may back up DSQL. Null adds nothing. Create the plan with storage/backup. AWS Backup must be turned on for Aurora DSQL in this Region."
  type = object({
    plan_id  = string
    role_arn = string
  })
  default = null

  validation {
    condition     = var.backup == null ? true : try(length(var.backup.plan_id) > 0, false)
    error_message = "backup.plan_id must be the ID of an AWS Backup plan."
  }

  validation {
    condition     = var.backup == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.backup.role_arn))
    error_message = "backup.role_arn must be the ARN of an IAM role. Got \"${try(coalesce(var.backup.role_arn, "null"), "null")}\"."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them. conflicts and dpu exist only with an entry in thresholds, because only you know what is normal. Each stream has <label>_impaired and <label>_lag. The README lists all keys."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), concat(["conflicts", "connections", "dpu", "query_timeouts", "storage"], flatten([for label in keys(var.streams) : ["${label}_impaired", "${label}_lag"]])))) == 0
    error_message = "alarms.disabled and thresholds take conflicts, connections, dpu, query_timeouts, storage, and <label>_impaired and <label>_lag for each stream. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }

  validation {
    condition     = alltrue([for key, threshold in var.alarms.thresholds : try(threshold >= 0 && (threshold <= 100 || key != "conflicts"), false)])
    error_message = "alarms.thresholds must be 0 or more, and at most 100 for conflicts, which is percent. Got ${jsonencode(var.alarms.thresholds)}."
  }
}

variable "alerts" {
  description = "Messages about the cluster to an SNS topic, by your own label, off by default. events: deleted, policy_changed, stream_deleted and changed (all other settings, also by an apply); default all but changed. enabled = false pauses it. They need a CloudTrail trail in this Region. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["deleted", "policy_changed", "stream_deleted"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-dsql-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-dsql-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["changed", "deleted", "policy_changed", "stream_deleted"])) == 0, false)])
    error_message = "alerts[*].events takes deleted, policy_changed, stream_deleted and changed, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }
}
