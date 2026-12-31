variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and have only letters, digits, _ and -. Got \"${var.application}\"."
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
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "<application>-<environment>-<name> must be at most 200 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the alerts. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 and the module adds 4). Got ${length(var.tags)}."
  }

  validation {
    condition     = length([for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)]) == 0
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)])}."
  }
}

variable "scanning" {
  description = "Which images are scanned for known vulnerabilities. type BASIC is free, ENHANCED uses Amazon Inspector and is paid. scan_on_push are filters for repository names, by default * for all. * is any text, and a filter without * counts for every name that contains it. continuous_scan are filters for repositories that Inspector scans again all the time, only with ENHANCED. Repositories that match no filter are not scanned."
  type = object({
    type            = optional(string, "BASIC")
    scan_on_push    = optional(set(string), ["*"])
    continuous_scan = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["BASIC", "ENHANCED"], var.scanning.type)
    error_message = "scanning.type must be BASIC or ENHANCED. Got \"${var.scanning.type}\"."
  }

  validation {
    condition     = var.scanning.type == "ENHANCED" || length(var.scanning.continuous_scan) == 0
    error_message = "scanning.continuous_scan needs type ENHANCED, which is paid."
  }

  validation {
    condition     = alltrue([for filter in setunion(var.scanning.scan_on_push, var.scanning.continuous_scan) : can(regex("^[a-z0-9*]([._/a-z0-9*-]*[a-z0-9*])?$", filter)) && length(filter) <= 255])
    error_message = "scanning filters take at most 255 lowercase letters, digits, . _ / - and *, where * is any text."
  }

  validation {
    condition     = length(var.scanning.scan_on_push) <= 100 && length(var.scanning.continuous_scan) <= 100
    error_message = "scanning.scan_on_push and continuous_scan take at most 100 filters each."
  }
}

variable "replication" {
  description = "Copies of new images in other Regions or accounts, by a label, at most 10. regions of this account, accounts as a map of account ID to its Regions, and prefixes, the start of the repository names (all without it). Images that exist already are not copied. The other account must name this one in replicate_from. AWS makes the copy with its own defaults: tags can change, and the key of AWS. Make the repository there first with compute/ecr if you want other settings."
  type = map(object({
    regions  = optional(set(string), [])
    accounts = optional(map(set(string)), {})
    prefixes = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.replication) <= 10
    error_message = "replication allows 10 entries. Got ${length(var.replication)}."
  }

  validation {
    condition     = length([for key, value in var.replication : key if length(value.regions) + length(flatten([for regions in values(value.accounts) : tolist(regions)])) < 1 || length(value.regions) + length(flatten([for regions in values(value.accounts) : tolist(regions)])) > 25]) == 0
    error_message = "replication needs 1 to 25 destinations in regions and accounts. Invalid keys: ${join(", ", [for key, value in var.replication : key if length(value.regions) + length(flatten([for regions in values(value.accounts) : tolist(regions)])) < 1 || length(value.regions) + length(flatten([for regions in values(value.accounts) : tolist(regions)])) > 25])}."
  }

  validation {
    condition     = length([for key, value in var.replication : key if length([for account in keys(value.accounts) : account if !can(regex("^[0-9]{12}$", account))]) > 0 || length([for region in concat(tolist(value.regions), flatten([for regions in values(value.accounts) : tolist(regions)])) : region if !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", region))]) > 0]) == 0
    error_message = "replication.accounts keys must be account IDs of 12 digits, and all Regions such as eu-west-1. Invalid keys: ${join(", ", [for key, value in var.replication : key if length([for account in keys(value.accounts) : account if !can(regex("^[0-9]{12}$", account))]) > 0 || length([for region in concat(tolist(value.regions), flatten([for regions in values(value.accounts) : tolist(regions)])) : region if !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", region))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.replication : key if length(value.prefixes) > 100 || length([for prefix in value.prefixes : prefix if !can(regex("^[a-z0-9][a-z0-9._/-]*$", prefix))]) > 0]) == 0
    error_message = "replication.prefixes must be the start of repository names in lowercase, at most 100. Invalid keys: ${join(", ", [for key, value in var.replication : key if length(value.prefixes) > 100 || length([for prefix in value.prefixes : prefix if !can(regex("^[a-z0-9][a-z0-9._/-]*$", prefix))]) > 0])}."
  }
}

variable "replicate_from" {
  description = "Accounts that may copy their images into this registry, by account ID, with the prefixes of the repositories that they may write (all without them)."
  type        = map(object({ prefixes = optional(set(string), []) }))
  default     = {}
  nullable    = false

  validation {
    condition     = length([for key, value in var.replicate_from : key if !can(regex("^[0-9]{12}$", key)) || length([for prefix in value.prefixes : prefix if !can(regex("^[a-z0-9][a-z0-9._/-]*$", prefix))]) > 0]) == 0
    error_message = "replicate_from keys must be account IDs of 12 digits, and prefixes the start of repository names in lowercase. Invalid keys: ${join(", ", [for key, value in var.replicate_from : key if !can(regex("^[0-9]{12}$", key)) || length([for prefix in value.prefixes : prefix if !can(regex("^[a-z0-9][a-z0-9._/-]*$", prefix))]) > 0])}."
  }
}

variable "registry_statements" {
  description = "More statements of the registry policy, by a Sid of letters and digits: principal_arns, actions such as ecr:BatchImportUpstreamImage and ecr:CreateRepository for a pull through cache, and prefixes of repositories (all without them)."
  type = map(object({
    principal_arns = list(string)
    actions        = list(string)
    prefixes       = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.registry_statements : key if !can(regex("^[A-Za-z0-9]+$", key)) || length(value.principal_arns) == 0 || length([for arn in value.principal_arns : arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/.+|user/.+)$", arn))]) > 0]) == 0
    error_message = "registry_statements keys must be letters and digits, and principal_arns ARNs of IAM roles, users or account roots. Invalid keys: ${join(", ", [for key, value in var.registry_statements : key if !can(regex("^[A-Za-z0-9]+$", key)) || length(value.principal_arns) == 0 || length([for arn in value.principal_arns : arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/.+|user/.+)$", arn))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.registry_statements : key if length(value.actions) == 0 || length([for action in value.actions : action if !can(regex("^ecr:[A-Za-z]+$", action))]) > 0]) == 0
    error_message = "registry_statements[*].actions must be exact names such as ecr:CreateRepository, without *. Invalid keys: ${join(", ", [for key, value in var.registry_statements : key if length(value.actions) == 0 || length([for action in value.actions : action if !can(regex("^ecr:[A-Za-z]+$", action))]) > 0])}."
  }
}

variable "signing" {
  description = "ECR signs each new image when it is pushed, by a label, at most 10 rules. Off by default. repositories: filters for the full repository names, where * is any text (all without it). valid_months: how long a signature counts, 135 by default, and a change makes a new signing profile. other_accounts: IDs of accounts whose roles push into this registry and need to sign. profile = { arn } takes your own signing profile of AWS Signer in place of the one that the module makes. Each role that pushes needs signing_policy_json."
  type = map(object({
    repositories   = optional(set(string), [])
    valid_months   = optional(number, 135)
    other_accounts = optional(set(string), [])
    profile        = optional(object({ arn = string }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.signing) <= 10
    error_message = "signing allows 10 entries. Got ${length(var.signing)}."
  }

  validation {
    condition     = length([for label in keys(var.signing) : label if !can(regex("^[a-z][a-z0-9-]{0,15}$", label))]) == 0
    error_message = "signing keys start with a lowercase letter and have at most 16 lowercase letters, digits and -. Invalid keys: ${join(", ", [for label in keys(var.signing) : label if !can(regex("^[a-z][a-z0-9-]{0,15}$", label))])}."
  }

  validation {
    condition     = length([for label, rule in var.signing : label if length(rule.repositories) > 100 || length([for filter in rule.repositories : filter if !can(regex("^([a-z0-9*]+([._-][a-z0-9*]+)*/)*[a-z0-9*]+([._-][a-z0-9*]+)*$", filter)) || length(filter) > 256]) > 0]) == 0
    error_message = "signing[*].repositories takes at most 100 names of at most 256 lowercase letters, digits, . _ - / and *, where * is any text. Invalid keys: ${join(", ", [for label, rule in var.signing : label if length(rule.repositories) > 100 || length([for filter in rule.repositories : filter if !can(regex("^([a-z0-9*]+([._-][a-z0-9*]+)*/)*[a-z0-9*]+([._-][a-z0-9*]+)*$", filter)) || length(filter) > 256]) > 0])}."
  }

  validation {
    condition     = length([for label, rule in var.signing : label if !try(rule.valid_months >= 1 && floor(rule.valid_months) == rule.valid_months, false)]) == 0
    error_message = "signing[*].valid_months must be a whole number of at least 1. Invalid keys: ${join(", ", [for label, rule in var.signing : label if !try(rule.valid_months >= 1 && floor(rule.valid_months) == rule.valid_months, false)])}."
  }

  validation {
    condition     = length([for label, rule in var.signing : label if length([for account in rule.other_accounts : account if !can(regex("^[0-9]{12}$", account))]) > 0]) == 0
    error_message = "signing[*].other_accounts must be account IDs of 12 digits. Invalid keys: ${join(", ", [for label, rule in var.signing : label if length([for account in rule.other_accounts : account if !can(regex("^[0-9]{12}$", account))]) > 0])}."
  }

  validation {
    condition     = length([for label, rule in var.signing : label if !(rule.profile == null ? true : can(regex("^arn:aws(-[a-z]+)*:signer:[a-z0-9-]+:[0-9]{12}:/signing-profiles/[a-zA-Z0-9_]{2,64}$", rule.profile.arn)))]) == 0
    error_message = "signing[*].profile.arn must be the ARN of a signing profile without its version, such as arn:aws:signer:eu-west-1:111122223333:/signing-profiles/images. Invalid keys: ${join(", ", [for label, rule in var.signing : label if !(rule.profile == null ? true : can(regex("^arn:aws(-[a-z]+)*:signer:[a-z0-9-]+:[0-9]{12}:/signing-profiles/[a-zA-Z0-9_]{2,64}$", rule.profile.arn)))])}."
  }

  validation {
    condition     = length([for label, rule in var.signing : label if rule.profile != null && (length(rule.other_accounts) > 0 || rule.valid_months != 135)]) == 0
    error_message = "signing[*].other_accounts and valid_months belong to the profile that the module makes. Set them on your own profile. Invalid keys: ${join(", ", [for label, rule in var.signing : label if rule.profile != null && (length(rule.other_accounts) > 0 || rule.valid_months != 135)])}."
  }
}

variable "blob_mounting" {
  description = "Repositories share layers that are the same, so pushes are faster and take less space. Null leaves the setting alone. Removing it does not turn it off: set false first."
  type        = bool
  default     = null
}

variable "ignore_pulls_by" {
  description = "Roles and users whose pulls do not count, such as the role of a scanner: a label of yours to its ARN. Without this an image that only a scanner pulls never looks unused."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.ignore_pulls_by) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/.+$", arn))])
    error_message = "ignore_pulls_by must be ARNs of IAM roles or users."
  }
}

variable "alerts" {
  description = "Messages to an SNS topic, by a label, off by default. events: image_replicated, when an image from another Region or account arrives here; cache_updated and cache_failed, when a pull through cache copies an image or cannot. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["cache_failed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-ecr-${key}") > 64]) == 0
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-ecr-<key> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-ecr-${key}") > 64])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))]) == 0
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["image_replicated", "cache_updated", "cache_failed"])) > 0]) == 0
    error_message = "alerts[*].events must be image_replicated, cache_updated or cache_failed. Invalid keys: ${join(", ", [for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["image_replicated", "cache_updated", "cache_failed"])) > 0])}."
  }
}
