variable "application" {
  description = "First part of the group name <application>-<environment>-<name>. IAM groups take no tags, so the labels appear only in the name."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ + = . @ - (the IAM name character set). Got \"${var.application}\"."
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
  description = "Last part of the group name. A name above the IAM limit is shortened and ends in a hash."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ + = . @ - (the IAM name character set). Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 256
    error_message = "The rendered name <application>-<environment>-<name> must be at most 256 characters. Got application=${length(var.application)}, environment=${length(var.environment)}, name=${length(var.name)}, rendered=${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "path" {
  description = "IAM path of the group. Changing it changes the ARN."
  type        = string
  default     = "/"
  nullable    = false

  validation {
    condition     = length(var.path) <= 512 && can(regex("^/$|^/[!-~]+/$", var.path))
    error_message = "path must be / or start and end with / with printable ASCII between, at most 512 characters. Got \"${var.path}\" (${length(var.path)} characters)."
  }
}

variable "inline_policies" {
  description = "Policies written directly on the group (aws_iam_group_policy): policy name to json (a full document) or statements (Sid to effect, actions, resources and conditions)."
  type = map(object({
    json = optional(string, null)
    statements = optional(map(object({
      effect    = optional(string, "Allow")
      actions   = list(string)
      resources = list(string)
      conditions = optional(list(object({
        test     = string
        variable = string
        values   = list(string)
      })), [])
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for policy in values(var.inline_policies) : policy != null])
    error_message = "inline_policies entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, policy in var.inline_policies : key if policy == null])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key))])
    error_message = "inline_policies keys must be 1 to 128 letters, digits and _ + = , . @ -. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key)))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try((policy.json != null) != (length(policy.statements) > 0), false)])
    error_message = "inline_policies entries need exactly one of json and statements. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try((policy.json != null) != (length(policy.statements) > 0), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(policy.json == null ? true : can(keys(jsondecode(policy.json))), false)])
    error_message = "inline_policies[*].json must be a policy document: a JSON object. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(policy.json == null ? true : can(keys(jsondecode(policy.json))), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for sid in keys(policy.statements) : can(regex("^[A-Za-z0-9]+$", sid))]), false)])
    error_message = "inline_policies[*].statements keys become the Sid: letters and digits only. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for sid in keys(policy.statements) : can(regex("^[A-Za-z0-9]+$", sid))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for statement in values(policy.statements) : contains(["Allow", "Deny"], statement.effect)]), false)])
    error_message = "inline_policies[*].statements[*].effect must be Allow or Deny. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : contains(["Allow", "Deny"], statement.effect)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex(statement.effect == "Deny" ? "^([*]|[a-z0-9-]+:[A-Za-z0-9*]+)$" : "^[a-z0-9-]+:[A-Za-z0-9]+$", action))])]), false)])
    error_message = "inline_policies[*].statements[*].actions need at least one service:Action. Allow takes exact names; only Deny accepts wildcards. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex(statement.effect == "Deny" ? "^([*]|[a-z0-9-]+:[A-Za-z0-9*]+)$" : "^[a-z0-9-]+:[A-Za-z0-9]+$", action))])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.resources) > 0 && alltrue([for resource in statement.resources : resource == "*" || can(regex("^arn:aws[a-z-]*:", resource))])]), false)])
    error_message = "inline_policies[*].statements[*].resources need at least one ARN, or * for an action that has no resource type. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.resources) > 0 && alltrue([for resource in statement.resources : resource == "*" || can(regex("^arn:aws[a-z-]*:", resource))])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for statement in values(policy.statements) : alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : format("%s %s", condition.test, lower(condition.variable))])) == length(statement.conditions)]), false)])
    error_message = "inline_policies[*].statements[*].conditions need at least one value each, and each test and variable pair may appear once. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : format("%s %s", condition.test, lower(condition.variable))])) == length(statement.conditions)]), false))])}."
  }
}

variable "managed_policy_arns" {
  description = "ARNs of existing policies to attach, AWS managed or your own. Add new ones at the end: removing one detaches the ones after it for a moment."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : try(can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn)) && length(arn) >= 20 && length(arn) <= 2048, false)])
    error_message = "managed_policy_arns must be IAM policy ARNs (arn:<partition>:iam::<aws or account>:policy/<path><name>, 20 to 2,048 characters). Invalid: ${join(", ", [for arn in var.managed_policy_arns : coalesce(arn, "null") if !try(can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn)) && length(arn) >= 20 && length(arn) <= 2048, false)])}."
  }

  validation {
    condition     = length(distinct(var.managed_policy_arns)) == length(var.managed_policy_arns)
    error_message = "managed_policy_arns must not list an ARN twice. Got: ${join(", ", [for arn in var.managed_policy_arns : coalesce(arn, "null")])}."
  }

  validation {
    condition     = length(var.managed_policy_arns) <= 10
    error_message = "A group takes at most 10 managed policies. Got ${length(var.managed_policy_arns)}."
  }
}
