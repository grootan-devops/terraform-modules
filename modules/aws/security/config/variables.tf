variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes the rules and the role again."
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
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 60
    error_message = "<application>-<environment>-<name> must be at most 60 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "create_recorder" {
  description = "Record the settings of resources. AWS allows one recorder for each account and Region. false when somebody else records already: this call then only adds rules."
  type        = bool
  default     = true
  nullable    = false
}

variable "bucket_name" {
  description = "Bucket for the history. Make it with storage/s3/standard and log_delivery config. It can be in another account."
  type        = string
  default     = null

  validation {
    condition     = var.bucket_name == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.bucket_name))
    error_message = "bucket_name must be the name of a bucket. Got \"${coalesce(var.bucket_name, "null")}\"."
  }

  validation {
    condition     = var.create_recorder == (var.bucket_name != null)
    error_message = "bucket_name is needed with create_recorder, and must be left out without it."
  }
}

variable "bucket_prefix" {
  description = "Folder in the bucket, without a slash at the end."
  type        = string
  default     = null

  validation {
    condition     = var.bucket_prefix == null ? true : can(regex("^[A-Za-z0-9!_.*'()/-]{1,200}$", var.bucket_prefix)) && !endswith(coalesce(var.bucket_prefix, "x"), "/")
    error_message = "bucket_prefix must not end with a slash."
  }
}

variable "encryption" {
  description = "Encryption of the history in the bucket: customer_key uses kms_key_arn, aws_key uses the key of AWS. The key must be in the Region of the bucket."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the history in the bucket. Needed with encryption customer_key. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = !(var.create_recorder) || (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed with encryption customer_key, and must be left out with aws_key."
  }
}

variable "changes_topic_arn" {
  description = "SNS topic for every single change and every check, in JSON. That is a lot. AWS Config supports no encrypted topic, and integration/sns always encrypts, so this must be a topic of your own. For messages to people use alerts."
  type        = string
  default     = null

  validation {
    condition     = var.changes_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.changes_topic_arn))
    error_message = "changes_topic_arn must be the ARN of a standard SNS topic."
  }
}

variable "recording" {
  description = "What is recorded. record: all (default), only or all_except, with resource_types such as AWS::EC2::Volume. global_resources also records IAM: set false in all Regions but one, or you pay for each copy, and leave iam and organization out of resources there. every: change (default) or day, which is cheaper when things change often. day_types and change_types are exceptions. snapshot_every_hours: 1, 3, 6, 12 or 24 (default)."
  type = object({
    record               = optional(string, "all")
    resource_types       = optional(set(string), [])
    global_resources     = optional(bool, true)
    every                = optional(string, "change")
    day_types            = optional(set(string), [])
    change_types         = optional(set(string), [])
    snapshot_every_hours = optional(number, 24)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["all", "only", "all_except"], var.recording.record) && (var.recording.record == "all") == (length(var.recording.resource_types) == 0)
    error_message = "recording.record must be all without resource_types, or only or all_except with resource_types."
  }

  validation {
    condition     = contains(["change", "day"], var.recording.every) && (var.recording.every == "change" || length(var.recording.day_types) == 0) && (var.recording.every == "day" || length(var.recording.change_types) == 0)
    error_message = "recording.every must be change, with exceptions in day_types, or day, with exceptions in change_types."
  }

  validation {
    condition     = alltrue([for type in setunion(var.recording.resource_types, var.recording.day_types, var.recording.change_types) : can(regex("^AWS::[A-Za-z0-9]+::[A-Za-z0-9]+$", type))])
    error_message = "recording takes resource types such as AWS::EC2::Volume."
  }

  validation {
    condition     = contains([1, 3, 6, 12, 24], var.recording.snapshot_every_hours)
    error_message = "recording.snapshot_every_hours must be 1, 3, 6, 12 or 24."
  }
}

variable "retention_days" {
  description = "How long AWS Config keeps the history, from 30 to 2557 days. Null keeps the setting of the account, which is 7 years when nobody changed it. The files in the bucket have their own end."
  type        = number
  default     = null

  validation {
    condition     = var.retention_days == null ? true : var.retention_days >= 30 && var.retention_days <= 2557 && floor(var.retention_days) == var.retention_days
    error_message = "retention_days must be a whole number from 30 to 2557."
  }
}

variable "resources" {
  description = "The services to check, such as { s3 = {}, rds = {} }. Nothing is checked by default. Each service turns on ALL its rules of AWS that exist in this Region. disabled_rules leaves some out. parameters gives a rule its values: rule name to parameter name to value. A rule that needs a value stays off until it has one, see the output waiting_rules. Each check costs money. rules.json has the names."
  type = map(object({
    disabled_rules = optional(set(string), [])
    parameters     = optional(map(map(string)), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(keys(var.resources), keys(local.catalog.groups))) == 0
    error_message = "resources has unknown services: ${join(", ", setsubtract(keys(var.resources), keys(local.catalog.groups)))}. Allowed: ${join(", ", keys(local.catalog.groups))}."
  }

  validation {
    condition     = length([for key, value in var.resources : key if length(setsubtract(setunion(value.disabled_rules, keys(value.parameters)), try(keys(local.catalog.groups[key]), []))) > 0]) == 0
    error_message = "resources[*].disabled_rules and parameters must name rules of that service, such as s3-bucket-versioning-enabled. rules.json has the list. Invalid keys: ${join(", ", [for key, value in var.resources : key if length(setsubtract(setunion(value.disabled_rules, keys(value.parameters)), try(keys(local.catalog.groups[key]), []))) > 0])}."
  }
}

variable "rules" {
  description = "Your own rules, by a name. Exactly one of managed_rule, an identifier of AWS that is in none of the services, policy, a text in Guard language, and lambda_function_arn. Limit it with resource_types and resource_id, or tag_key and tag_value. on_change (default) checks after a change, every_hours checks on a schedule. before_deploy = true also lets a pipeline ask the rule about a resource that does not exist yet."
  type = map(object({
    description         = optional(string, null)
    managed_rule        = optional(string, null)
    policy              = optional(string, null)
    lambda_function_arn = optional(string, null)
    parameters          = optional(map(string), {})
    resource_types      = optional(set(string), [])
    resource_id         = optional(string, null)
    tag_key             = optional(string, null)
    tag_value           = optional(string, null)
    on_change           = optional(bool, true)
    every_hours         = optional(number, null)
    before_deploy       = optional(bool, false)
    debug_logs          = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.rules : key if !can(regex("^[a-z][a-z0-9-]{0,63}$", key))]) == 0
    error_message = "rules keys must start with a lowercase letter and have only lowercase letters, digits and -, at most 64. Invalid keys: ${join(", ", [for key, value in var.rules : key if !can(regex("^[a-z][a-z0-9-]{0,63}$", key))])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if length([for source in [value.managed_rule, value.policy, value.lambda_function_arn] : source if source != null]) != 1]) == 0
    error_message = "rules needs exactly one of managed_rule, policy and lambda_function_arn. Invalid keys: ${join(", ", [for key, value in var.rules : key if length([for source in [value.managed_rule, value.policy, value.lambda_function_arn] : source if source != null]) != 1])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if !try(value.managed_rule == null ? true : can(regex("^[A-Z][A-Z0-9_]+$", value.managed_rule)), false) || !try(value.lambda_function_arn == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9$_-]+)?$", value.lambda_function_arn)), false)]) == 0
    error_message = "rules[*].managed_rule must be an identifier such as S3_BUCKET_VERSIONING_ENABLED, and lambda_function_arn the ARN of a function. Invalid keys: ${join(", ", [for key, value in var.rules : key if !try(value.managed_rule == null ? true : can(regex("^[A-Z][A-Z0-9_]+$", value.managed_rule)), false) || !try(value.lambda_function_arn == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9$_-]+)?$", value.lambda_function_arn)), false)])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if !try(value.every_hours == null ? true : contains([1, 3, 6, 12, 24], value.every_hours), false) || value.policy != null && (value.every_hours != null || !value.on_change) || value.lambda_function_arn != null && !value.on_change && value.every_hours == null]) == 0
    error_message = "rules[*].every_hours must be 1, 3, 6, 12 or 24. A policy runs only on a change, and a function needs on_change or every_hours. Invalid keys: ${join(", ", [for key, value in var.rules : key if !try(value.every_hours == null ? true : contains([1, 3, 6, 12, 24], value.every_hours), false) || value.policy != null && (value.every_hours != null || !value.on_change) || value.lambda_function_arn != null && !value.on_change && value.every_hours == null])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if length([for type in value.resource_types : type if !can(regex("^AWS::[A-Za-z0-9]+::[A-Za-z0-9]+$", type))]) > 0 || value.resource_id != null && length(value.resource_types) != 1 || value.tag_value != null && value.tag_key == null || value.tag_key != null && length(value.resource_types) > 0]) == 0
    error_message = "rules: resource_types are names such as AWS::S3::Bucket, resource_id needs exactly one of them, tag_value needs tag_key, and tag_key does not work with resource_types. Invalid keys: ${join(", ", [for key, value in var.rules : key if length([for type in value.resource_types : type if !can(regex("^AWS::[A-Za-z0-9]+::[A-Za-z0-9]+$", type))]) > 0 || value.resource_id != null && length(value.resource_types) != 1 || value.tag_value != null && value.tag_key == null || value.tag_key != null && length(value.resource_types) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if !try(value.description == null ? true : length(value.description) <= 256, false)]) == 0
    error_message = "rules[*].description must be at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.rules : key if !try(value.description == null ? true : length(value.description) <= 256, false)])}."
  }
}

variable "remediations" {
  description = "Repairs, by the name of a rule from resources or rules: a runbook of Systems Manager. The rule <application>-<environment>-<name>-<rule> must have at most 64 characters. automatic = false (default) waits for a click. With true AWS changes your resources by itself. role_arn is a role for ssm.amazonaws.com with the rights of the runbook. resource_parameter gets the ID of the resource, parameters are fixed values and list_parameters fixed lists."
  type = map(object({
    document           = string
    document_version   = optional(string, null)
    automatic          = optional(bool, false)
    role_arn           = optional(string, null)
    resource_parameter = optional(string, null)
    parameters         = optional(map(string), {})
    list_parameters    = optional(map(list(string)), {})
    resource_type      = optional(string, null)
    attempts           = optional(number, 5)
    retry_seconds      = optional(number, 60)
    parallel_percent   = optional(number, 10)
    error_percent      = optional(number, 50)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.remediations : key if !can(regex("^[A-Za-z0-9_.:/-]{3,200}$", value.document)) || !try(value.role_arn == null ? !value.automatic : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", value.role_arn)), false)]) == 0
    error_message = "remediations need a document, and role_arn when automatic is true. Invalid keys: ${join(", ", [for key, value in var.remediations : key if !can(regex("^[A-Za-z0-9_.:/-]{3,200}$", value.document)) || !try(value.role_arn == null ? !value.automatic : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", value.role_arn)), false)])}."
  }

  validation {
    condition     = length([for key, value in var.remediations : key if value.attempts < 1 || value.attempts > 25 || value.retry_seconds < 1 || value.retry_seconds > 2678000 || value.parallel_percent < 1 || value.parallel_percent > 100 || value.error_percent < 1 || value.error_percent > 100]) == 0
    error_message = "remediations: attempts must be from 1 to 25, retry_seconds from 1 to 2678000, and the percents from 1 to 100. Invalid keys: ${join(", ", [for key, value in var.remediations : key if value.attempts < 1 || value.attempts > 25 || value.retry_seconds < 1 || value.retry_seconds > 2678000 || value.parallel_percent < 1 || value.parallel_percent > 100 || value.error_percent < 1 || value.error_percent > 100])}."
  }
}

variable "conformance_packs" {
  description = "Ready-made sets of rules for a standard such as CIS or PCI DSS, by a name: template, the YAML text, or template_s3_uri, with parameters. AWS has samples. The rules of a pack are checked and paid in addition to those of resources."
  type = map(object({
    template        = optional(string, null)
    template_s3_uri = optional(string, null)
    parameters      = optional(map(string), {})
    bucket_name     = optional(string, null)
    bucket_prefix   = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.conformance_packs : key if !can(regex("^[a-z][a-z0-9-]{0,40}$", key)) || (value.template == null) == (value.template_s3_uri == null)]) == 0
    error_message = "conformance_packs keys must have only lowercase letters, digits and -, at most 41, and need exactly one of template and template_s3_uri. Invalid keys: ${join(", ", [for key, value in var.conformance_packs : key if !can(regex("^[a-z][a-z0-9-]{0,40}$", key)) || (value.template == null) == (value.template_s3_uri == null)])}."
  }

  validation {
    condition     = length([for key, value in var.conformance_packs : key if !try(value.template == null ? true : length(value.template) <= 51200, false) || !try(value.template_s3_uri == null ? true : startswith(value.template_s3_uri, "s3://"), false)]) == 0
    error_message = "conformance_packs[*].template must be at most 51,200 characters, and template_s3_uri start with s3://. Invalid keys: ${join(", ", [for key, value in var.conformance_packs : key if !try(value.template == null ? true : length(value.template) <= 51200, false) || !try(value.template_s3_uri == null ? true : startswith(value.template_s3_uri, "s3://"), false)])}."
  }
}

variable "organization_rules" {
  description = "Rules for every account of the organization, by a name. Only in the management account or the delegated administrator. excluded_accounts leaves some out. Each account needs a recorder. Exactly one of managed_rule, an identifier of AWS, policy, a text in Guard language, and lambda_function_arn. Limit it with resource_types and resource_id, or tag_key and tag_value. on_change (default) checks after a change, every_hours checks on a schedule. debug_accounts names the accounts that write debug logs of a policy."
  type = map(object({
    description         = optional(string, null)
    managed_rule        = optional(string, null)
    policy              = optional(string, null)
    lambda_function_arn = optional(string, null)
    parameters          = optional(map(string), {})
    resource_types      = optional(set(string), [])
    resource_id         = optional(string, null)
    tag_key             = optional(string, null)
    tag_value           = optional(string, null)
    on_change           = optional(bool, true)
    every_hours         = optional(number, null)
    excluded_accounts   = optional(set(string), [])
    debug_accounts      = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.organization_rules : key if !can(regex("^[a-z][a-z0-9-]{0,63}$", key))]) == 0
    error_message = "organization_rules keys must start with a lowercase letter and have only lowercase letters, digits and -, at most 64. Invalid keys: ${join(", ", [for key, value in var.organization_rules : key if !can(regex("^[a-z][a-z0-9-]{0,63}$", key))])}."
  }

  validation {
    condition     = length([for key, value in var.organization_rules : key if length("${var.application}-${var.environment}-${var.name}-${key}") > 64]) == 0
    error_message = "organization_rules: <application>-<environment>-<name>-<key> must be at most 64 characters, the limit of AWS for a rule of the organization. Use a shorter key. Invalid keys: ${join(", ", [for key, value in var.organization_rules : key if length("${var.application}-${var.environment}-${var.name}-${key}") > 64])}."
  }

  validation {
    condition     = length([for key, value in var.organization_rules : key if length([for source in [value.managed_rule, value.policy, value.lambda_function_arn] : source if source != null]) != 1]) == 0
    error_message = "organization_rules needs exactly one of managed_rule, policy and lambda_function_arn. Invalid keys: ${join(", ", [for key, value in var.organization_rules : key if length([for source in [value.managed_rule, value.policy, value.lambda_function_arn] : source if source != null]) != 1])}."
  }

  validation {
    condition     = length([for key, value in var.organization_rules : key if !try(value.managed_rule == null ? true : can(regex("^[A-Z][A-Z0-9_]+$", value.managed_rule)), false) || !try(value.lambda_function_arn == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9$_-]+)?$", value.lambda_function_arn)), false)]) == 0
    error_message = "organization_rules[*].managed_rule must be an identifier such as S3_BUCKET_VERSIONING_ENABLED, and lambda_function_arn the ARN of a function. Invalid keys: ${join(", ", [for key, value in var.organization_rules : key if !try(value.managed_rule == null ? true : can(regex("^[A-Z][A-Z0-9_]+$", value.managed_rule)), false) || !try(value.lambda_function_arn == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9$_-]+)?$", value.lambda_function_arn)), false)])}."
  }

  validation {
    condition     = length([for key, value in var.organization_rules : key if !try(value.every_hours == null ? true : contains([1, 3, 6, 12, 24], value.every_hours), false) || value.policy != null && (value.every_hours != null || !value.on_change) || value.lambda_function_arn != null && !value.on_change && value.every_hours == null]) == 0
    error_message = "organization_rules[*].every_hours must be 1, 3, 6, 12 or 24. A policy runs only on a change, and a function needs on_change or every_hours. Invalid keys: ${join(", ", [for key, value in var.organization_rules : key if !try(value.every_hours == null ? true : contains([1, 3, 6, 12, 24], value.every_hours), false) || value.policy != null && (value.every_hours != null || !value.on_change) || value.lambda_function_arn != null && !value.on_change && value.every_hours == null])}."
  }

  validation {
    condition     = length([for key, value in var.organization_rules : key if length([for type in value.resource_types : type if !can(regex("^AWS::[A-Za-z0-9]+::[A-Za-z0-9]+$", type))]) > 0 || value.resource_id != null && length(value.resource_types) != 1 || value.tag_value != null && value.tag_key == null || value.tag_key != null && length(value.resource_types) > 0]) == 0
    error_message = "organization_rules: resource_types are names such as AWS::S3::Bucket, resource_id needs exactly one of them, tag_value needs tag_key, and tag_key does not work with resource_types. Invalid keys: ${join(", ", [for key, value in var.organization_rules : key if length([for type in value.resource_types : type if !can(regex("^AWS::[A-Za-z0-9]+::[A-Za-z0-9]+$", type))]) > 0 || value.resource_id != null && length(value.resource_types) != 1 || value.tag_value != null && value.tag_key == null || value.tag_key != null && length(value.resource_types) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.organization_rules : key if !try(value.description == null ? true : length(value.description) <= 256, false)]) == 0
    error_message = "organization_rules[*].description must be at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.organization_rules : key if !try(value.description == null ? true : length(value.description) <= 256, false)])}."
  }

  validation {
    condition     = length([for key, value in var.organization_rules : key if length([for account in value.excluded_accounts : account if !can(regex("^[0-9]{12}$", account))]) > 0]) == 0
    error_message = "organization_rules[*].excluded_accounts must be 12-digit account IDs. Invalid keys: ${join(", ", [for key, value in var.organization_rules : key if length([for account in value.excluded_accounts : account if !can(regex("^[0-9]{12}$", account))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.organization_rules : key if value.policy == null && length(value.debug_accounts) > 0 || length([for account in value.debug_accounts : account if !can(regex("^[0-9]{12}$", account))]) > 0]) == 0
    error_message = "organization_rules[*].debug_accounts must be 12-digit account IDs, and works only with policy. Invalid keys: ${join(", ", [for key, value in var.organization_rules : key if value.policy == null && length(value.debug_accounts) > 0 || length([for account in value.debug_accounts : account if !can(regex("^[0-9]{12}$", account))]) > 0])}."
  }
}

variable "organization_conformance_packs" {
  description = "Conformance packs for every account of the organization. Only in the management account or the delegated administrator."
  type = map(object({
    template          = optional(string, null)
    template_s3_uri   = optional(string, null)
    parameters        = optional(map(string), {})
    bucket_name       = optional(string, null)
    bucket_prefix     = optional(string, null)
    excluded_accounts = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.organization_conformance_packs : key if !can(regex("^[a-z][a-z0-9-]{0,40}$", key)) || (value.template == null) == (value.template_s3_uri == null)]) == 0
    error_message = "organization_conformance_packs keys must have only lowercase letters, digits and -, at most 41, and need exactly one of template and template_s3_uri. Invalid keys: ${join(", ", [for key, value in var.organization_conformance_packs : key if !can(regex("^[a-z][a-z0-9-]{0,40}$", key)) || (value.template == null) == (value.template_s3_uri == null)])}."
  }

  validation {
    condition     = length([for key, value in var.organization_conformance_packs : key if !try(value.template == null ? true : length(value.template) <= 51200, false) || !try(value.template_s3_uri == null ? true : startswith(value.template_s3_uri, "s3://"), false) || !try(value.bucket_name == null ? true : startswith(value.bucket_name, "awsconfigconforms"), false)]) == 0
    error_message = "organization_conformance_packs[*].template must be at most 51,200 characters, and template_s3_uri start with s3://. bucket_name must start with awsconfigconforms. Invalid keys: ${join(", ", [for key, value in var.organization_conformance_packs : key if !try(value.template == null ? true : length(value.template) <= 51200, false) || !try(value.template_s3_uri == null ? true : startswith(value.template_s3_uri, "s3://"), false) || !try(value.bucket_name == null ? true : startswith(value.bucket_name, "awsconfigconforms"), false)])}."
  }
}

variable "aggregator" {
  description = "One view over many accounts and Regions: account_ids, with this account too, or organization = true. Other accounts must allow it with allow_aggregation_by. regions are all when empty."
  type = object({
    account_ids  = optional(set(string), [])
    organization = optional(bool, false)
    regions      = optional(set(string), [])
  })
  default = null

  validation {
    condition     = try(var.aggregator == null ? true : (length(var.aggregator.account_ids) > 0) != var.aggregator.organization && length([for account in var.aggregator.account_ids : account if !can(regex("^[0-9]{12}$", account))]) == 0, false)
    error_message = "aggregator needs exactly one of account_ids, with 12 digits each, and organization = true."
  }
}

variable "allow_aggregation_by" {
  description = "Accounts that may collect the data of this account in their aggregator, by a label: account_id and the region of that aggregator. Not needed inside an organization."
  type = map(object({
    account_id = string
    region     = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.allow_aggregation_by : key if !can(regex("^[0-9]{12}$", value.account_id)) || !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", value.region))]) == 0
    error_message = "allow_aggregation_by needs account_id with 12 digits and a region such as eu-west-1. Invalid keys: ${join(", ", [for key, value in var.allow_aggregation_by : key if !can(regex("^[0-9]{12}$", value.account_id)) || !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", value.region))])}."
  }
}

variable "azure_connectors" {
  description = "Also records resources in Microsoft Azure, by a label: client_id of the app and tenant_id. Set up the app in Azure first. Security Hub uses the ARN of the connector."
  type = map(object({
    client_id = string
    tenant_id = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.azure_connectors : key if length([for id in [value.client_id, value.tenant_id] : id if !can(regex("^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$", id))]) > 0]) == 0
    error_message = "azure_connectors need client_id and tenant_id as UUIDs. Invalid keys: ${join(", ", [for key, value in var.azure_connectors : key if length([for id in [value.client_id, value.tenant_id] : id if !can(regex("^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$", id))]) > 0])}."
  }
}

variable "role" {
  description = "Your own role for the recorder, as { arn }. By default the module makes one. It must trust config.amazonaws.com."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role."
  }

  validation {
    condition     = var.role == null || length(var.managed_policy_arns) == 0 && var.permissions_boundary_arn == null
    error_message = "managed_policy_arns and permissions_boundary_arn belong to the role of the module. Leave them out together with role."
  }
}

variable "managed_policy_arns" {
  description = "ARNs of more policies for the role of the module."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of a policy that limits the roles of the module. Null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy."
  }
}

variable "alerts" {
  description = "Messages to an SNS topic, by a label, off by default. events: non_compliant (default), when a resource breaks a rule, compliant, when it is right again, and delivery_failed (default), when the history cannot be stored. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["non_compliant", "delivery_failed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-config-${key}") > 64]) == 0
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-config-<key> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-config-${key}") > 64])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))]) == 0
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["non_compliant", "compliant", "delivery_failed"])) > 0]) == 0
    error_message = "alerts[*].events must be non_compliant, compliant or delivery_failed. Invalid keys: ${join(", ", [for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["non_compliant", "compliant", "delivery_failed"])) > 0])}."
  }
}
