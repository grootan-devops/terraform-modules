variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the state machine, and its history is lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces the state machine, and its history is lost."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the state machine, and its history is lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 80
    error_message = "The name <application>-<environment>-<name> must be at most 80 characters, the limit of AWS for a state machine. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of all resources. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags must have at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && can(regex("^[a-zA-Z0-9 +=._:/@-]{0,256}$", value))])
    error_message = "tags keys must be 1 to 128 and values 0 to 256 letters, digits, spaces and + = . _ : / @ -. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && can(regex("^[a-zA-Z0-9 +=._:/@-]{0,256}$", value)))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "type" {
  description = "STANDARD (default) runs up to a year, each step exactly once, with 90 days of history. EXPRESS runs up to 5 minutes, for many short executions. A change replaces the state machine, and its history is lost."
  type        = string
  default     = "STANDARD"
  nullable    = false

  validation {
    condition     = contains(["STANDARD", "EXPRESS"], var.type)
    error_message = "type must be STANDARD or EXPRESS. Got \"${var.type}\"."
  }
}

variable "definition" {
  description = "The workflow in Amazon States Language, as JSON: jsonencode({ StartAt = ..., States = ... }), file(...) or templatefile(...). AWS checks it at plan, or at apply when it has a value that is not known before. Never write a secret here."
  type        = string
  nullable    = false

  validation {
    condition     = can(jsondecode(var.definition).StartAt) && can(keys(jsondecode(var.definition).States))
    error_message = "definition must be a JSON object with StartAt and States. For an object use jsonencode({ ... })."
  }

  validation {
    condition     = length(var.definition) <= 1048576
    error_message = "definition must be at most 1,048,576 characters. Got ${length(var.definition)}."
  }

  validation {
    condition     = var.type == "STANDARD" || !can(regex("\"Resource\"\\s*:\\s*\"arn:aws[a-z-]*:states:([^\"]*(\\.sync(:[0-9]+)?|\\.waitForTaskToken)|[a-z0-9-]+:[0-9]{12}:activity:[^\"]*)\"", var.definition))
    error_message = "definition has a task with .sync, .waitForTaskToken or an activity. EXPRESS cannot wait for them. Use type STANDARD."
  }
}

variable "encryption" {
  description = "Encryption of the definition, executions, activities and logs: customer_key uses kms_key_arn, aws_key uses a key that AWS owns. AWS always encrypts, so there is no off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. A change replaces the activities, not the state machine; put the old key into access.kms_keys."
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

variable "kms_data_key_reuse_period_seconds" {
  description = "Seconds in which Step Functions uses the same data key again, 60 to 900. Longer means fewer calls to KMS. null (default) means 300. Only with customer_key. A change replaces the activities."
  type        = number
  default     = null

  validation {
    condition     = var.kms_data_key_reuse_period_seconds == null || try(var.kms_data_key_reuse_period_seconds >= 60 && var.kms_data_key_reuse_period_seconds <= 900 && floor(var.kms_data_key_reuse_period_seconds) == var.kms_data_key_reuse_period_seconds, false)
    error_message = "kms_data_key_reuse_period_seconds must be a whole number from 60 to 900. Got ${coalesce(var.kms_data_key_reuse_period_seconds, 0)}."
  }

  validation {
    condition     = var.kms_data_key_reuse_period_seconds == null || var.encryption == "customer_key"
    error_message = "kms_data_key_reuse_period_seconds works only with encryption customer_key. Got encryption \"${var.encryption}\"."
  }
}

variable "access" {
  description = "What the workflow may use, by ARN. The module makes the role with only these rights: functions, state_machines, queues, topics, tables, event_buses, ecs_tasks, http_endpoints, assume_roles (roles in other accounts), kms_keys (keys of these queues, topics, tables and state machines) and distributed_map. Everything else goes into policy_statements."
  type = object({
    functions      = optional(list(string), [])
    state_machines = optional(list(string), [])
    queues         = optional(list(string), [])
    topics         = optional(list(string), [])
    tables         = optional(list(string), [])
    event_buses    = optional(list(string), [])
    ecs_tasks = optional(list(object({
      cluster_arn         = string
      task_definition_arn = string
      role_arns           = optional(list(string), [])
    })), [])
    http_endpoints = optional(map(object({
      url            = string
      connection_arn = string
      methods        = optional(list(string), ["GET"])
    })), {})
    assume_roles    = optional(list(string), [])
    kms_keys        = optional(list(string), [])
    distributed_map = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for arn in var.access.functions : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_$-]{1,128})?$", arn))])
    error_message = "access.functions must be ARNs of Lambda functions, with or without a version or alias. Got ${jsonencode(var.access.functions)}."
  }

  validation {
    condition     = alltrue([for arn in var.access.state_machines : can(regex("^arn:aws[a-z-]*:states:[a-z0-9-]+:[0-9]{12}:stateMachine:[A-Za-z0-9_-]{1,80}(:[A-Za-z0-9_.-]{1,80})?$", arn))])
    error_message = "access.state_machines must be ARNs of state machines, with or without a version or alias. Got ${jsonencode(var.access.state_machines)}."
  }

  validation {
    condition     = alltrue([for arn in var.access.queues : can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}(\\.fifo)?$", arn))])
    error_message = "access.queues must be ARNs of SQS queues. Got ${jsonencode(var.access.queues)}."
  }

  validation {
    condition     = alltrue([for arn in var.access.topics : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", arn))])
    error_message = "access.topics must be ARNs of SNS topics. Got ${jsonencode(var.access.topics)}."
  }

  validation {
    condition     = alltrue([for arn in var.access.tables : can(regex("^arn:aws[a-z-]*:dynamodb:[a-z0-9-]+:[0-9]{12}:table/[A-Za-z0-9_.-]{3,255}$", arn))])
    error_message = "access.tables must be ARNs of DynamoDB tables. Got ${jsonencode(var.access.tables)}."
  }

  validation {
    condition     = alltrue([for arn in var.access.event_buses : can(regex("^arn:aws[a-z-]*:events:[a-z0-9-]+:[0-9]{12}:event-bus/[A-Za-z0-9/_.-]{1,256}$", arn))])
    error_message = "access.event_buses must be ARNs of event buses, such as arn:aws:events:us-east-1:111122223333:event-bus/default. Got ${jsonencode(var.access.event_buses)}."
  }

  validation {
    condition = alltrue([
      for task in var.access.ecs_tasks : try(
        can(regex("^arn:aws[a-z-]*:ecs:[a-z0-9-]+:[0-9]{12}:cluster/[A-Za-z0-9_-]{1,255}$", task.cluster_arn)) &&
        can(regex("^arn:aws[a-z-]*:ecs:[a-z0-9-]+:[0-9]{12}:task-definition/[A-Za-z0-9_-]{1,255}(:([0-9]+|\\*))?$", task.task_definition_arn)) &&
        alltrue([for arn in task.role_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))]), false
      )
    ])
    error_message = "access.ecs_tasks need cluster_arn, task_definition_arn (with a revision, with :* or without) and role_arns, the task role and the execution role. Got ${jsonencode(var.access.ecs_tasks)}."
  }

  validation {
    condition = alltrue([
      for label, endpoint in var.access.http_endpoints : try(
        can(regex("^[A-Za-z0-9]{1,64}$", label)) &&
        can(regex("^https://[^*/]+/.*$", endpoint.url)) &&
        can(regex("^arn:aws[a-z-]*:events:[a-z0-9-]+:[0-9]{12}:connection/[A-Za-z0-9_.-]+/[0-9a-f-]+$", endpoint.connection_arn)) &&
        length(endpoint.methods) > 0 && length(setsubtract(endpoint.methods, ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"])) == 0, false
      )
    ])
    error_message = "access.http_endpoints need labels of letters and digits, a url with https:// and a full host name, such as https://api.example.com/orders/*, the ARN of an EventBridge connection, and methods from GET, POST, PUT, PATCH, DELETE, HEAD and OPTIONS. Got ${jsonencode(var.access.http_endpoints)}."
  }

  validation {
    condition     = alltrue([for arn in var.access.assume_roles : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])
    error_message = "access.assume_roles must be ARNs of IAM roles without *. Got ${jsonencode(var.access.assume_roles)}."
  }

  validation {
    condition     = alltrue([for arn in var.access.kms_keys : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", arn))])
    error_message = "access.kms_keys must be KMS key ARNs, not aliases. Got ${jsonencode(var.access.kms_keys)}."
  }

  validation {
    condition     = !var.access.distributed_map || var.type == "STANDARD"
    error_message = "access.distributed_map works only with type STANDARD. AWS has no distributed Map in EXPRESS."
  }
}

variable "policy_statements" {
  description = "Own rights of the workflow, for services that access does not have, by Sid (letters and digits): { effect = \"Allow\", actions, resources, conditions = [{ test, variable, values }] }. Allow needs exact action names."
  type = map(object({
    effect     = optional(string, "Allow")
    actions    = list(string)
    resources  = list(string)
    conditions = optional(list(object({ test = string, variable = string, values = list(string) })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for sid, statement in var.policy_statements : can(regex("^[A-Za-z0-9]{1,64}$", sid)) && try(contains(["Allow", "Deny"], statement.effect), false)])
    error_message = "policy_statements need a Sid of 1 to 64 letters and digits, and an effect of Allow or Deny. Got ${jsonencode({ for sid, statement in var.policy_statements : sid => try(statement.effect, null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex(statement.effect == "Deny" ? "^[a-z0-9-]+:[A-Za-z0-9*]+$" : "^[a-z0-9-]+:[A-Za-z0-9]+$", action))]), false)])
    error_message = "policy_statements[*].actions must be names such as glue:StartJobRun. Only Deny takes *. Got ${jsonencode({ for sid, statement in var.policy_statements : sid => try(statement.actions, null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(length(statement.resources) > 0 && alltrue([for resource in statement.resources : resource == "*" || can(regex("^arn:aws[a-z-]*:", resource))]), false)])
    error_message = "policy_statements[*].resources must be ARNs, or * for an action without a resource. Got ${jsonencode({ for sid, statement in var.policy_statements : sid => try(statement.resources, null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : "${condition.test} ${lower(condition.variable)}"])) == length(statement.conditions), false)])
    error_message = "policy_statements[*].conditions need values, and each pair of test and variable only once. Got ${jsonencode({ for sid, statement in var.policy_statements : sid => try([for condition in statement.conditions : "${condition.test} ${condition.variable}"], null) })}."
  }
}

variable "managed_policy_arns" {
  description = "ARNs of more policies for the role that the module makes, for example from managed_policies of security/iam/role."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies. Got ${jsonencode(var.managed_policy_arns)}."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of a policy that limits what the role of the module can ever do. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "role" {
  description = "Your own role in place of the one that the module makes: { arn }. It must trust states.amazonaws.com and have all rights, also for the key, logs and traces. Then leave out access, policy_statements, managed_policy_arns and permissions_boundary_arn."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role. Got \"${try(coalesce(var.role.arn, "null"), "null")}\"."
  }

  validation {
    condition = var.role == null || length(var.policy_statements) + length(var.managed_policy_arns) == 0 && var.permissions_boundary_arn == null && !var.access.distributed_map && alltrue([
      for entries in [var.access.functions, var.access.state_machines, var.access.queues, var.access.topics, var.access.tables, var.access.event_buses, var.access.ecs_tasks, var.access.http_endpoints, var.access.assume_roles, var.access.kms_keys] : length(entries) == 0
    ])
    error_message = "access, policy_statements, managed_policy_arns and permissions_boundary_arn belong to the role of the module. Leave them out together with role."
  }
}

variable "publish_versions" {
  description = "true publishes a version at each change: a fixed copy of the definition that can be started by its ARN. Aliases do this by themselves. AWS keeps up to 1000 versions, and Terraform never deletes one."
  type        = bool
  default     = false
  nullable    = false
}

variable "aliases" {
  description = "Names that point to a version, such as live. {} is the newest version. For a gradual change: percent goes to it and the rest to other_version, a version number. version = 3 fixes the alias to version 3, for example to go back."
  type = map(object({
    description   = optional(string, null)
    version       = optional(number, null)
    percent       = optional(number, 100)
    other_version = optional(number, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, alias in var.aliases : alias != null && can(regex("^[A-Za-z0-9_.-]{1,80}$", name)) && !can(regex("^[0-9]+$", name)) && length(try(coalesce(alias.description, "-"), "-")) <= 256])
    error_message = "aliases must not be null. Names are 1 to 80 letters, digits, _ . and -, with not only digits, and a description has at most 256 characters. Got ${join(", ", keys(var.aliases))}."
  }

  validation {
    condition     = alltrue(flatten([for alias in values(var.aliases) : [for number in [try(alias.version, null), try(alias.other_version, null)] : number == null || try(number >= 1 && floor(number) == number, false)]]))
    error_message = "aliases[*].version and other_version must be version numbers from 1. Got ${jsonencode(var.aliases)}."
  }

  validation {
    condition     = alltrue([for alias in values(var.aliases) : try(floor(alias.percent) == alias.percent && (alias.other_version == null ? alias.percent == 100 : alias.percent >= 1 && alias.percent <= 99 && alias.other_version != alias.version), false)])
    error_message = "aliases[*].percent must be a whole number from 1 to 99 together with other_version, a different version, and 100 or left out without it. Got ${jsonencode(var.aliases)}."
  }
}

variable "activities" {
  description = "Names of activities: tasks that your own worker takes and answers, on any machine. The name in AWS is <application>-<environment>-<name>-<activity>. Only with STANDARD."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for activity in var.activities : can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", activity)) && length("${var.application}-${var.environment}-${var.name}-${activity}") <= 80])
    error_message = "activities must be lowercase letters, digits and -, and <application>-<environment>-<name>-<activity> at most 80 characters. Got ${join(", ", [for activity in var.activities : coalesce(activity, "null")])}."
  }

  validation {
    condition     = length(var.activities) == 0 || var.type == "STANDARD"
    error_message = "activities work only with type STANDARD."
  }
}

variable "execution_logs" {
  description = "Logs of each step to CloudWatch Logs, off by default: set create = true. level is ALL (default), ERROR or FATAL. include_data = true also writes input and output, which can hold personal data. retention_in_days is 3. For EXPRESS they are the only history."
  type = object({
    create            = optional(bool, false)
    level             = optional(string, "ALL")
    include_data      = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["ALL", "ERROR", "FATAL"], var.execution_logs.level)
    error_message = "execution_logs.level must be ALL, ERROR or FATAL. Got \"${var.execution_logs.level}\". To turn the logs off, set create = false."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.execution_logs.retention_in_days)
    error_message = "execution_logs.retention_in_days must be 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.execution_logs.retention_in_days}."
  }
}

variable "tracing_enabled" {
  description = "true sends traces of the executions to X-Ray, which costs money. Off by default."
  type        = bool
  default     = false
  nullable    = false
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Keys: failed, timed_out and throttled (number in 5 minutes, 1 by default), and slow (seconds of the slowest 5 percent), which exists only with an entry in thresholds. throttled exists only with STANDARD. disabled skips single keys."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["failed", "slow", "throttled", "timed_out"])) == 0 && alltrue([for threshold in values(var.alarms.thresholds) : try(threshold > 0, false)])
    error_message = "alarms.disabled and thresholds take failed, timed_out, throttled and slow, and thresholds must be greater than 0. Got ${jsonencode({ disabled = var.alarms.disabled, thresholds = var.alarms.thresholds })}."
  }
}

variable "alerts" {
  description = "Messages about single executions to an SNS topic, by your own label, off by default. events: failed, timed_out, aborted, started, succeeded, pending_redrive; the first three by default. enabled = false pauses it. Only with STANDARD. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["aborted", "failed", "timed_out"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-step-functions-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-step-functions-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["aborted", "failed", "pending_redrive", "started", "succeeded", "timed_out"])) == 0, false)])
    error_message = "alerts[*].events takes failed, timed_out, aborted, started, succeeded and pending_redrive, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }

  validation {
    condition     = length(var.alerts) == 0 || var.type == "STANDARD"
    error_message = "alerts work only with type STANDARD: AWS sends no events about EXPRESS executions. Use alarms and execution_logs."
  }
}
