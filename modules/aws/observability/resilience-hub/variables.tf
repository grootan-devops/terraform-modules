variable "application" {
  description = "First part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits, _ and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 57
    error_message = "The rendered name <application>-<environment>-<name> must be at most 57 characters, because AWS allows 60 for the names with their key. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9+=._:/-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits and + = . _ : / -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9+=._:/-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "encryption" {
  description = "Encryption at rest of policies, systems, services and the logs of failure tests: customer_key uses kms_key_arn, aws_key uses a key of AWS. Resilience Hub always encrypts."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key as soon as there is a policy, system, service or failure test with logs or a schedule. Changing it replaces policies, systems and services. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = var.encryption == "customer_key" ? (var.kms_key_arn != null || length(var.policies) + length(var.systems) + length(var.services) + length([for test in values(var.failure_tests) : test if var.failure_test_logs.create || try(test.schedule != null, false)]) == 0) : var.kms_key_arn == null
    error_message = "kms_key_arn is needed with encryption = \"customer_key\", and not allowed with \"aws_key\". Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "policies" {
  description = "What you expect of a service, by label; at least one part. availability_target is a percentage: 99.9, 99.95 or 99.99. multi_az and multi_region say how you recover: approach ACTIVE_ACTIVE, HOT_STANDBY, WARM_STANDBY, PILOT_LIGHT or BACKUP_AND_RESTORE, rpo_minutes for lost data and rto_minutes for downtime. minutes_between_backups is the longest time between backups. share_with_organization works only in the management account or delegated administrator."
  type = map(object({
    description             = optional(string, null)
    availability_target     = optional(number, null)
    minutes_between_backups = optional(number, null)
    multi_az = optional(object({
      approach    = string
      rpo_minutes = optional(number, null)
      rto_minutes = optional(number, null)
    }), null)
    multi_region = optional(object({
      approach    = string
      rpo_minutes = optional(number, null)
      rto_minutes = optional(number, null)
    }), null)
    share_with_organization = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.policies) : can(regex("^[a-z][a-z0-9_-]*$", key))])
    error_message = "policies keys start with a lowercase letter and have only lowercase letters, digits, _ and -. Invalid keys: ${join(", ", [for key in keys(var.policies) : key if !can(regex("^[a-z][a-z0-9_-]*$", key))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.policies) : length("${var.application}-${var.environment}-${var.name}-${key}") <= 60])
    error_message = "policies names <application>-<environment>-<name>-<key> must be at most 60 characters. Too long: ${join(", ", [for key in keys(var.policies) : key if length("${var.application}-${var.environment}-${var.name}-${key}") > 60])}."
  }

  validation {
    condition     = alltrue([for item in values(var.policies) : item != null])
    error_message = "policies entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, item in var.policies : key if item == null])}."
  }

  validation {
    condition     = alltrue([for key, item in var.policies : item == null || try(anytrue([item.availability_target != null, item.minutes_between_backups != null, item.multi_az != null, item.multi_region != null]), false)])
    error_message = "policies need availability_target, minutes_between_backups, multi_az or multi_region. Invalid keys: ${join(", ", [for key, item in var.policies : key if !(item == null || try(anytrue([item.availability_target != null, item.minutes_between_backups != null, item.multi_az != null, item.multi_region != null]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.policies : item == null || try(item.availability_target == null || contains([99.9, 99.95, 99.99], item.availability_target), false)])
    error_message = "policies availability_target must be 99.9, 99.95 or 99.99. Invalid keys: ${join(", ", [for key, item in var.policies : key if !(item == null || try(item.availability_target == null || contains([99.9, 99.95, 99.99], item.availability_target), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.policies : item == null || try(item.minutes_between_backups == null || (item.minutes_between_backups >= 1 && floor(item.minutes_between_backups) == item.minutes_between_backups), false)])
    error_message = "policies minutes_between_backups must be a whole number of 1 or more. Invalid keys: ${join(", ", [for key, item in var.policies : key if !(item == null || try(item.minutes_between_backups == null || (item.minutes_between_backups >= 1 && floor(item.minutes_between_backups) == item.minutes_between_backups), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.policies : item == null || try(item.multi_az == null || (contains(["ACTIVE_ACTIVE", "HOT_STANDBY", "WARM_STANDBY", "PILOT_LIGHT", "BACKUP_AND_RESTORE"], item.multi_az.approach) && alltrue([for minutes in [item.multi_az.rpo_minutes, item.multi_az.rto_minutes] : minutes == null || (minutes >= 0 && floor(minutes) == minutes)])), false)])
    error_message = "policies multi_az needs an approach that AWS has, and whole minutes of 0 or more. Invalid keys: ${join(", ", [for key, item in var.policies : key if !(item == null || try(item.multi_az == null || (contains(["ACTIVE_ACTIVE", "HOT_STANDBY", "WARM_STANDBY", "PILOT_LIGHT", "BACKUP_AND_RESTORE"], item.multi_az.approach) && alltrue([for minutes in [item.multi_az.rpo_minutes, item.multi_az.rto_minutes] : minutes == null || (minutes >= 0 && floor(minutes) == minutes)])), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.policies : item == null || try(item.multi_region == null || (contains(["ACTIVE_ACTIVE", "HOT_STANDBY", "WARM_STANDBY", "PILOT_LIGHT", "BACKUP_AND_RESTORE"], item.multi_region.approach) && alltrue([for minutes in [item.multi_region.rpo_minutes, item.multi_region.rto_minutes] : minutes == null || (minutes >= 0 && floor(minutes) == minutes)])), false)])
    error_message = "policies multi_region needs an approach that AWS has, and whole minutes of 0 or more. Invalid keys: ${join(", ", [for key, item in var.policies : key if !(item == null || try(item.multi_region == null || (contains(["ACTIVE_ACTIVE", "HOT_STANDBY", "WARM_STANDBY", "PILOT_LIGHT", "BACKUP_AND_RESTORE"], item.multi_region.approach) && alltrue([for minutes in [item.multi_region.rpo_minutes, item.multi_region.rto_minutes] : minutes == null || (minutes >= 0 && floor(minutes) == minutes)])), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.policies : item == null || try(item.description == null || (length(item.description) >= 1 && length(item.description) <= 615), false)])
    error_message = "policies description must have 1 to 615 characters. Invalid keys: ${join(", ", [for key, item in var.policies : key if !(item == null || try(item.description == null || (length(item.description) >= 1 && length(item.description) <= 615), false))])}."
  }
}

variable "systems" {
  description = "Business applications, by label, such as a shop. user_journeys are the ways of a user through it, by name, such as \"path-to-purchase\", each with a policy (a label of policies or an ARN). share_with_other_accounts lets services of other accounts join."
  type = map(object({
    description               = optional(string, null)
    share_with_other_accounts = optional(bool, false)
    user_journeys = optional(map(object({
      description = optional(string, null)
      policy      = optional(string, null)
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.systems) : can(regex("^[a-z][a-z0-9_-]*$", key))])
    error_message = "systems keys start with a lowercase letter and have only lowercase letters, digits, _ and -. Invalid keys: ${join(", ", [for key in keys(var.systems) : key if !can(regex("^[a-z][a-z0-9_-]*$", key))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.systems) : length("${var.application}-${var.environment}-${var.name}-${key}") <= 60])
    error_message = "systems names <application>-<environment>-<name>-<key> must be at most 60 characters. Too long: ${join(", ", [for key in keys(var.systems) : key if length("${var.application}-${var.environment}-${var.name}-${key}") > 60])}."
  }

  validation {
    condition     = alltrue([for item in values(var.systems) : item != null])
    error_message = "systems entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, item in var.systems : key if item == null])}."
  }

  validation {
    condition     = alltrue([for key, item in var.systems : item == null || try(item.description == null || (length(item.description) >= 1 && length(item.description) <= 500), false)])
    error_message = "systems description must have 1 to 500 characters. Invalid keys: ${join(", ", [for key, item in var.systems : key if !(item == null || try(item.description == null || (length(item.description) >= 1 && length(item.description) <= 500), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.systems : item == null || try(length(item.user_journeys) <= 20 && alltrue([for name, journey in item.user_journeys : can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{1,59}$", name)) && (journey.description == null || (length(journey.description) >= 1 && length(journey.description) <= 500))]), false)])
    error_message = "systems user_journeys: at most 20, with names of 2 to 60 letters, digits, _ and -, and descriptions of 1 to 500 characters. Invalid keys: ${join(", ", [for key, item in var.systems : key if !(item == null || try(length(item.user_journeys) <= 20 && alltrue([for name, journey in item.user_journeys : can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{1,59}$", name)) && (journey.description == null || (length(journey.description) >= 1 && length(journey.description) <= 500))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.systems : item == null || try(alltrue([for journey in values(item.user_journeys) : journey.policy == null || (contains(keys(var.policies), journey.policy) || can(regex("^arn:aws[a-z-]*:resiliencehub:[a-z0-9-]+:[0-9]{12}:policy/", journey.policy)))]), false)])
    error_message = "systems user_journeys policy must be a label of policies or the ARN of a policy. Invalid keys: ${join(", ", [for key, item in var.systems : key if !(item == null || try(alltrue([for journey in values(item.user_journeys) : journey.policy == null || (contains(keys(var.policies), journey.policy) || can(regex("^arn:aws[a-z-]*:resiliencehub:[a-z0-9-]+:[0-9]{12}:policy/", journey.policy)))]), false))])}."
  }
}

variable "services" {
  description = "Parts that you assess, by label, each billed every month. regions is where it runs. policy is a label of policies or an ARN. systems maps a label of systems to the names of its user journeys. sources say where the resources are: each has exactly one of tags, terraform_state_url, cloudformation_stack_arn, eks and design_file_url. functions are workflows by name. assertions are facts for the assessment. dependency_discovery costs extra. Without role_name the module creates the role."
  type = map(object({
    regions     = set(string)
    description = optional(string, null)
    policy      = optional(string, null)
    systems     = optional(map(set(string)), {})
    sources = optional(map(object({
      tags                     = optional(map(set(string)), {})
      terraform_state_url      = optional(string, null)
      cloudformation_stack_arn = optional(string, null)
      design_file_url          = optional(string, null)
      eks = optional(object({
        cluster_arn  = string
        namespaces   = set(string)
        match_labels = optional(map(string), {})
        match_expressions = optional(list(object({
          key      = string
          operator = string
          values   = optional(set(string), [])
        })), [])
      }), null)
    })), {})
    functions = optional(map(object({
      primary     = optional(bool, true)
      description = optional(string, null)
    })), {})
    assertions               = optional(map(string), {})
    dependency_discovery     = optional(bool, false)
    role_name                = optional(string, null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
    source_kms_key_arns      = optional(set(string), [])
    other_account_roles = optional(map(object({
      role_arn    = string
      external_id = string
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.services) : can(regex("^[a-z][a-z0-9_-]*$", key))])
    error_message = "services keys start with a lowercase letter and have only lowercase letters, digits, _ and -. Invalid keys: ${join(", ", [for key in keys(var.services) : key if !can(regex("^[a-z][a-z0-9_-]*$", key))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.services) : length("${var.application}-${var.environment}-${var.name}-${key}") <= 60])
    error_message = "services names <application>-<environment>-<name>-<key> must be at most 60 characters. Too long: ${join(", ", [for key in keys(var.services) : key if length("${var.application}-${var.environment}-${var.name}-${key}") > 60])}."
  }

  validation {
    condition     = alltrue([for item in values(var.services) : item != null])
    error_message = "services entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, item in var.services : key if item == null])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(length(item.regions) >= 1 && length(item.regions) <= 5 && alltrue([for region in item.regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))]), false)])
    error_message = "services regions needs 1 to 5 Region names such as eu-west-1. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(length(item.regions) >= 1 && length(item.regions) <= 5 && alltrue([for region in item.regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(item.description == null || (length(item.description) >= 1 && length(item.description) <= 615), false)])
    error_message = "services description must have 1 to 615 characters. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(item.description == null || (length(item.description) >= 1 && length(item.description) <= 615), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(item.policy == null || (contains(keys(var.policies), item.policy) || can(regex("^arn:aws[a-z-]*:resiliencehub:[a-z0-9-]+:[0-9]{12}:policy/", item.policy))), false)])
    error_message = "services policy must be a label of policies or the ARN of a policy. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(item.policy == null || (contains(keys(var.policies), item.policy) || can(regex("^arn:aws[a-z-]*:resiliencehub:[a-z0-9-]+:[0-9]{12}:policy/", item.policy))), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(length(item.systems) <= 20 && alltrue([for system, journeys in item.systems : contains(keys(var.systems), system) && length(setsubtract(journeys, keys(var.systems[system].user_journeys))) == 0]), false)])
    error_message = "services systems must be labels of systems, with names of their user_journeys. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(length(item.systems) <= 20 && alltrue([for system, journeys in item.systems : contains(keys(var.systems), system) && length(setsubtract(journeys, keys(var.systems[system].user_journeys))) == 0]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(length(item.sources) <= 20 && alltrue([for source in values(item.sources) : length([for used in [length(source.tags) > 0, source.terraform_state_url != null, source.cloudformation_stack_arn != null, source.design_file_url != null, source.eks != null] : used if used]) == 1]), false)])
    error_message = "services sources: at most 20, each with exactly one of tags, terraform_state_url, cloudformation_stack_arn, eks and design_file_url. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(length(item.sources) <= 20 && alltrue([for source in values(item.sources) : length([for used in [length(source.tags) > 0, source.terraform_state_url != null, source.cloudformation_stack_arn != null, source.design_file_url != null, source.eks != null] : used if used]) == 1]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(alltrue([for url in flatten([for source in values(item.sources) : [source.terraform_state_url, source.design_file_url]]) : url == null || can(regex("^(s3://[^/]+|https://[^/]+\\.s3[^/]*)/\\S+$", url))]), false)])
    error_message = "services sources terraform_state_url and design_file_url must be S3 addresses, s3://<bucket>/<key> or https://<bucket>.s3.<Region>.amazonaws.com/<key>. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(alltrue([for url in flatten([for source in values(item.sources) : [source.terraform_state_url, source.design_file_url]]) : url == null || can(regex("^(s3://[^/]+|https://[^/]+\\.s3[^/]*)/\\S+$", url))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(alltrue([for source in values(item.sources) : source.cloudformation_stack_arn == null || can(regex("^arn:aws[a-z-]*:cloudformation:[a-z0-9-]+:[0-9]{12}:stack/.+$", source.cloudformation_stack_arn))]), false)])
    error_message = "services sources cloudformation_stack_arn must be the ARN of a stack. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(alltrue([for source in values(item.sources) : source.cloudformation_stack_arn == null || can(regex("^arn:aws[a-z-]*:cloudformation:[a-z0-9-]+:[0-9]{12}:stack/.+$", source.cloudformation_stack_arn))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(alltrue([for source in values(item.sources) : length(source.tags) <= 10 && alltrue([for values in values(source.tags) : length(values) <= 10])]), false)])
    error_message = "services sources tags takes at most 10 tags with at most 10 values each. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(alltrue([for source in values(item.sources) : length(source.tags) <= 10 && alltrue([for values in values(source.tags) : length(values) <= 10])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(alltrue([for source in values(item.sources) : source.eks == null || try(can(regex("^arn:aws[a-z-]*:eks:[a-z0-9-]+:[0-9]{12}:cluster/.+$", source.eks.cluster_arn)) && length(source.eks.namespaces) >= 1 && length(source.eks.namespaces) <= 10 && length(source.eks.match_labels) <= 20 && length(source.eks.match_expressions) <= 20, false)]), false)])
    error_message = "services sources eks needs the ARN of a cluster and 1 to 10 namespaces, with at most 20 match_labels and 20 match_expressions. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(alltrue([for source in values(item.sources) : source.eks == null || try(can(regex("^arn:aws[a-z-]*:eks:[a-z0-9-]+:[0-9]{12}:cluster/.+$", source.eks.cluster_arn)) && length(source.eks.namespaces) >= 1 && length(source.eks.namespaces) <= 10 && length(source.eks.match_labels) <= 20 && length(source.eks.match_expressions) <= 20, false)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(alltrue(flatten([for source in values(item.sources) : [for expression in try(source.eks.match_expressions, []) : contains(["IN", "NOT_IN"], expression.operator) ? length(expression.values) >= 1 && length(expression.values) <= 20 : contains(["EXISTS", "DOES_NOT_EXIST"], expression.operator) && length(expression.values) == 0]])), false)])
    error_message = "services sources eks match_expressions: IN and NOT_IN need 1 to 20 values, EXISTS and DOES_NOT_EXIST take none. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(alltrue(flatten([for source in values(item.sources) : [for expression in try(source.eks.match_expressions, []) : contains(["IN", "NOT_IN"], expression.operator) ? length(expression.values) >= 1 && length(expression.values) <= 20 : contains(["EXISTS", "DOES_NOT_EXIST"], expression.operator) && length(expression.values) == 0]])), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(length(item.functions) <= 20 && alltrue([for name, function in item.functions : can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{1,59}$", name)) && (function.description == null || (length(function.description) >= 1 && length(function.description) <= 500))]), false)])
    error_message = "services functions: at most 20, with names of 2 to 60 letters, digits, _ and -, and descriptions of 1 to 500 characters. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(length(item.functions) <= 20 && alltrue([for name, function in item.functions : can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{1,59}$", name)) && (function.description == null || (length(function.description) >= 1 && length(function.description) <= 500))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(length(item.assertions) <= 20 && alltrue([for text in values(item.assertions) : length(trimspace(text)) >= 1 && length(text) <= 1000]), false)])
    error_message = "services assertions: at most 20, each with 1 to 1,000 characters. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(length(item.assertions) <= 20 && alltrue([for text in values(item.assertions) : length(trimspace(text)) >= 1 && length(text) <= 1000]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(item.role_name == null || (can(regex("^([A-Za-z0-9_+=,.@-]+/)*[A-Za-z0-9_+=,.@-]+$", item.role_name)) && length(item.source_kms_key_arns) == 0), false)])
    error_message = "services role_name must be the name of a role, not its ARN. source_kms_key_arns is only for the role of the module. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(item.role_name == null || (can(regex("^([A-Za-z0-9_+=,.@-]+/)*[A-Za-z0-9_+=,.@-]+$", item.role_name)) && length(item.source_kms_key_arns) == 0), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(alltrue([for arn in item.source_kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", arn))]), false)])
    error_message = "services source_kms_key_arns must be KMS key ARNs. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(alltrue([for arn in item.source_kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", arn))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(length(item.other_account_roles) <= 5 && alltrue([for role in values(item.other_account_roles) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", role.role_arn)) && length(role.external_id) >= 2 && length(role.external_id) <= 1224]), false)])
    error_message = "services other_account_roles: at most 5, each with the ARN of a role and an external_id of 2 to 1,224 characters. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(length(item.other_account_roles) <= 5 && alltrue([for role in values(item.other_account_roles) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", role.role_arn)) && length(role.external_id) >= 2 && length(role.external_id) <= 1224]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(alltrue([for arn in item.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && length(distinct(item.managed_policy_arns)) == length(item.managed_policy_arns) && (item.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", item.permissions_boundary_arn))), false)])
    error_message = "services managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies, each only once. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(alltrue([for arn in item.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && length(distinct(item.managed_policy_arns)) == length(item.managed_policy_arns) && (item.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", item.permissions_boundary_arn))), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.services : item == null || try(item.role_name == null || length(item.managed_policy_arns) == 0 && item.permissions_boundary_arn == null, false)])
    error_message = "services managed_policy_arns and permissions_boundary_arn are for the role of the module. Leave them out with role_name. Invalid keys: ${join(", ", [for key, item in var.services : key if !(item == null || try(item.role_name == null || length(item.managed_policy_arns) == 0 && item.permissions_boundary_arn == null, false))])}."
  }
}

variable "failure_tests" {
  description = "Tests that break your resources on purpose, by label, with AWS Fault Injection Service. Terraform only sets them up: a person starts them. ready_made is a test that the module fills in, for resources with tags: ZONE_OUTAGE with zone, REGION_DISCONNECT with region, DEPENDENCY_OUTAGE with dependencies. actions are your own failures. stop_alarm_arns stop the test. schedule starts it without a person. The README has every field and action."
  type = map(object({
    description = string
    ready_made = optional(object({
      type         = string
      tags         = map(string)
      minutes      = optional(number, 30)
      zone         = optional(string, null)
      region       = optional(string, null)
      dependencies = optional(list(string), [])
    }), null)
    actions = optional(map(object({
      id                = string
      description       = optional(string, null)
      resource_arns     = optional(list(string), [])
      tags              = optional(map(string), {})
      filters           = optional(map(list(string)), {})
      target_parameters = optional(map(string), {})
      choose            = optional(string, "COUNT(1)")
      parameters        = optional(map(string), {})
      start_after       = optional(list(string), [])
    })), {})
    stop_alarm_arns        = optional(list(string), [])
    run_without_stop_alarm = optional(bool, false)
    skip_missing_targets   = optional(bool, null)
    lambda_config_arn      = optional(string, null)
    other_account_roles = optional(map(object({
      role_arn    = string
      description = optional(string, null)
    })), {})
    report = optional(object({
      bucket_name    = string
      prefix         = string
      kms_key_arn    = optional(string, null)
      dashboard_arn  = optional(string, null)
      minutes_before = optional(number, 20)
      minutes_after  = optional(number, 20)
    }), null)
    schedule = optional(object({
      expression = string
      timezone   = optional(string, "UTC")
      enabled    = optional(bool, true)
      role = optional(object({
        arn = string
      }), null)
      managed_policy_arns = optional(list(string), [])
    }), null)
    role = optional(object({
      arn = string
    }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for item in values(var.failure_tests) : try(item.schedule.role == null, true) ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.schedule.role.arn)) && length(item.schedule.managed_policy_arns) == 0])
    error_message = "failure_tests schedule.role.arn must be the ARN of an IAM role, without schedule.managed_policy_arns, which is for the role of the module. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(try(item.schedule.role == null, true) ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.schedule.role.arn)) && length(item.schedule.managed_policy_arns) == 0)])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.failure_tests) : can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}-test") <= 64])
    error_message = "failure_tests keys start with a lowercase letter and have only lowercase letters, digits and -. <application>-<environment>-<name>-<key>-test must be at most 64 characters. Invalid keys: ${join(", ", [for key in keys(var.failure_tests) : key if !(can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}-test") <= 64)])}."
  }

  validation {
    condition     = alltrue([for item in values(var.failure_tests) : item != null])
    error_message = "failure_tests entries must not be null. Null keys: ${join(", ", [for key, item in var.failure_tests : key if item == null])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(length(trimspace(item.description)) >= 1 && length(item.description) <= 512, false)])
    error_message = "failure_tests description must have 1 to 512 characters. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(length(trimspace(item.description)) >= 1 && length(item.description) <= 512, false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(item.ready_made != null || length(item.actions) > 0, false)])
    error_message = "failure_tests need ready_made, actions or both. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(item.ready_made != null || length(item.actions) > 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(item.run_without_stop_alarm ? length(item.stop_alarm_arns) == 0 : length(item.stop_alarm_arns) >= 1, false)])
    error_message = "failure_tests need stop_alarm_arns, so that a test stops before it does damage. Set run_without_stop_alarm = true instead only if nothing can break. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(item.run_without_stop_alarm ? length(item.stop_alarm_arns) == 0 : length(item.stop_alarm_arns) >= 1, false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(length(item.stop_alarm_arns) <= 5 && alltrue([for arn in item.stop_alarm_arns : can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:.+$", arn))]), false)])
    error_message = "failure_tests stop_alarm_arns: at most 5 ARNs of CloudWatch alarms. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(length(item.stop_alarm_arns) <= 5 && alltrue([for arn in item.stop_alarm_arns : can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:.+$", arn))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(item.ready_made == null || contains(["ZONE_OUTAGE", "REGION_DISCONNECT", "DEPENDENCY_OUTAGE"], item.ready_made.type), false)])
    error_message = "failure_tests ready_made type must be ZONE_OUTAGE, REGION_DISCONNECT or DEPENDENCY_OUTAGE. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(item.ready_made == null || contains(["ZONE_OUTAGE", "REGION_DISCONNECT", "DEPENDENCY_OUTAGE"], item.ready_made.type), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(item.ready_made == null || length(item.ready_made.tags) >= 1 && length(item.ready_made.tags) <= 50 && alltrue([for name, value in item.ready_made.tags : value != null]), false)])
    error_message = "failure_tests ready_made needs 1 to 50 tags. Only resources with all of them are hit. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(item.ready_made == null || length(item.ready_made.tags) >= 1 && length(item.ready_made.tags) <= 50 && alltrue([for name, value in item.ready_made.tags : value != null]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(item.ready_made == null || item.ready_made.minutes >= 1 && item.ready_made.minutes <= (item.ready_made.type == "ZONE_OUTAGE" ? 360 : 720) && floor(item.ready_made.minutes) == item.ready_made.minutes, false)])
    error_message = "failure_tests ready_made minutes must be a whole number from 1 to 720, or to 360 for ZONE_OUTAGE, where the second half is the recovery. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(item.ready_made == null || item.ready_made.minutes >= 1 && item.ready_made.minutes <= (item.ready_made.type == "ZONE_OUTAGE" ? 360 : 720) && floor(item.ready_made.minutes) == item.ready_made.minutes, false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(item.ready_made == null || (item.ready_made.type == "ZONE_OUTAGE" ? can(regex("^[a-z]{2}(-[a-z]+)+-[0-9][a-z]$", item.ready_made.zone)) : item.ready_made.zone == null), false)])
    error_message = "failure_tests ready_made zone is needed for ZONE_OUTAGE, such as us-east-1a, and only there. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(item.ready_made == null || (item.ready_made.type == "ZONE_OUTAGE" ? can(regex("^[a-z]{2}(-[a-z]+)+-[0-9][a-z]$", item.ready_made.zone)) : item.ready_made.zone == null), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(item.ready_made == null || (item.ready_made.type == "REGION_DISCONNECT" ? can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", item.ready_made.region)) : item.ready_made.region == null), false)])
    error_message = "failure_tests ready_made region is needed for REGION_DISCONNECT, the other Region, and only there. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(item.ready_made == null || (item.ready_made.type == "REGION_DISCONNECT" ? can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", item.ready_made.region)) : item.ready_made.region == null), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(item.ready_made == null || (item.ready_made.type == "DEPENDENCY_OUTAGE" ? length(item.ready_made.dependencies) >= 1 && length(join(",", item.ready_made.dependencies)) <= 700 && alltrue([for name in item.ready_made.dependencies : can(regex("^[A-Za-z0-9./-]+$", name))]) : length(item.ready_made.dependencies) == 0), false)])
    error_message = "failure_tests ready_made dependencies are needed for DEPENDENCY_OUTAGE, and only there: domain names, IPv4 addresses, S3 or DYNAMODB, without https:// and together at most 700 characters. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(item.ready_made == null || (item.ready_made.type == "DEPENDENCY_OUTAGE" ? length(item.ready_made.dependencies) >= 1 && length(join(",", item.ready_made.dependencies)) <= 700 && alltrue([for name in item.ready_made.dependencies : can(regex("^[A-Za-z0-9./-]+$", name))]) : length(item.ready_made.dependencies) == 0), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(try(item.ready_made.type, "") != "ZONE_OUTAGE" || length(item.other_account_roles) == 0, false)])
    error_message = "failure_tests ZONE_OUTAGE does not work with other_account_roles, because the name of a zone can mean another place there. Use actions with zone IDs. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(try(item.ready_made.type, "") != "ZONE_OUTAGE" || length(item.other_account_roles) == 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(alltrue([for name in keys(item.actions) : can(regex("^[a-z][a-z0-9-]{0,63}$", name))]), false)])
    error_message = "failure_tests actions keys have 1 to 64 lowercase letters, digits and -, and start with a letter. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(alltrue([for name in keys(item.actions) : can(regex("^[a-z][a-z0-9-]{0,63}$", name))]), false))])}."
  }

  validation {
    condition     = alltrue(flatten([for item in values(var.failure_tests) : [for action in values(try(item.actions, {})) : try(contains(keys(local.failure_actions), action.id), false)]]))
    error_message = "failure_tests actions id is not supported: ${join(", ", flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : "${key}/${name}" if !try(contains(keys(local.failure_actions), action.id), false)]]))}. Allowed: ${join(", ", keys(local.failure_actions))}."
  }

  validation {
    condition     = alltrue(flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : !contains(keys(local.failure_actions), action.id) || try(length(setsubtract(local.failure_actions[action.id].required, keys(action.parameters))) == 0 && length(setsubtract(keys(action.parameters), concat(local.failure_actions[action.id].required, local.failure_actions[action.id].optional))) == 0, false)]]))
    error_message = "failure_tests actions parameters: one is missing or unknown. The README lists them for each action. Invalid: ${join(", ", flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : "${key}/${name}" if !(!contains(keys(local.failure_actions), action.id) || try(length(setsubtract(local.failure_actions[action.id].required, keys(action.parameters))) == 0 && length(setsubtract(keys(action.parameters), concat(local.failure_actions[action.id].required, local.failure_actions[action.id].optional))) == 0, false))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : !contains(keys(local.failure_actions), action.id) || try(alltrue([for name, value in action.parameters : length(value) >= 1 && length(value) <= 1024 && (!contains(["duration", "maxDuration", "startInstancesAfterDuration", "durationBeforeInterruption"], name) || (can(regex("^PT([0-9]+H)?([0-9]+M)?([0-9]+S)?$", value)) && value != "PT"))]), false)]]))
    error_message = "failure_tests actions parameters have 1 to 1,024 characters, and times look like PT10M or PT1H. Invalid: ${join(", ", flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : "${key}/${name}" if !(!contains(keys(local.failure_actions), action.id) || try(alltrue([for name, value in action.parameters : length(value) >= 1 && length(value) <= 1024 && (!contains(["duration", "maxDuration", "startInstancesAfterDuration", "durationBeforeInterruption"], name) || (can(regex("^PT([0-9]+H)?([0-9]+M)?([0-9]+S)?$", value)) && value != "PT"))]), false))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : !contains(keys(local.failure_actions), action.id) || try(length(action.resource_arns) == 0 || length(action.tags) + length(action.filters) == 0, false)]]))
    error_message = "failure_tests actions take resource_arns, or tags with filters, but not both. Invalid: ${join(", ", flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : "${key}/${name}" if !(!contains(keys(local.failure_actions), action.id) || try(length(action.resource_arns) == 0 || length(action.tags) + length(action.filters) == 0, false))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : !contains(keys(local.failure_actions), action.id) || try(length(action.resource_arns) <= 5 && length(distinct(action.resource_arns)) == length(action.resource_arns) && alltrue([for arn in action.resource_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]*:.+$", arn))]), false)]]))
    error_message = "failure_tests actions resource_arns: at most 5 ARNs, each only once. Invalid: ${join(", ", flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : "${key}/${name}" if !(!contains(keys(local.failure_actions), action.id) || try(length(action.resource_arns) <= 5 && length(distinct(action.resource_arns)) == length(action.resource_arns) && alltrue([for arn in action.resource_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]*:.+$", arn))]), false))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : !contains(keys(local.failure_actions), action.id) || try(length(action.tags) <= 50 && alltrue([for name, value in action.tags : length(name) >= 1 && length(name) <= 128 && length(value) <= 256]), false)]]))
    error_message = "failure_tests actions tags: at most 50, keys of 1 to 128 and values of at most 256 characters. Invalid: ${join(", ", flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : "${key}/${name}" if !(!contains(keys(local.failure_actions), action.id) || try(length(action.tags) <= 50 && alltrue([for name, value in action.tags : length(name) >= 1 && length(name) <= 128 && length(value) <= 256]), false))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : !contains(keys(local.failure_actions), action.id) || try(local.failure_actions[action.id].choose_by == "any" ? length(action.resource_arns) + length(action.tags) > 0 : local.failure_actions[action.id].choose_by == "arn" ? length(action.resource_arns) > 0 : local.failure_actions[action.id].choose_by == "tag" ? length(action.tags) > 0 : local.failure_actions[action.id].choose_by == "task" ? length(action.resource_arns) + length(action.tags) > 0 || try(length(action.target_parameters["cluster"]) > 0, false) : local.failure_actions[action.id].choose_by == "pod" ? length(action.resource_arns) + length(action.tags) + length(action.filters) == 0 && length(setsubtract(["clusterIdentifier", "namespace", "selectorType", "selectorValue"], keys(action.target_parameters))) == 0 : length(action.resource_arns) + length(action.tags) + length(action.filters) + length(action.target_parameters) == 0, false)]]))
    error_message = "failure_tests actions do not say what to hit. Most take resource_arns or tags. Roles and Kubernetes objects take only resource_arns, buckets only tags, tasks also target_parameters with cluster, pods only target_parameters with clusterIdentifier, namespace, selectorType and selectorValue. Wait, automations and alarm checks take none. Invalid: ${join(", ", flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : "${key}/${name}" if !(!contains(keys(local.failure_actions), action.id) || try(local.failure_actions[action.id].choose_by == "any" ? length(action.resource_arns) + length(action.tags) > 0 : local.failure_actions[action.id].choose_by == "arn" ? length(action.resource_arns) > 0 : local.failure_actions[action.id].choose_by == "tag" ? length(action.tags) > 0 : local.failure_actions[action.id].choose_by == "task" ? length(action.resource_arns) + length(action.tags) > 0 || try(length(action.target_parameters["cluster"]) > 0, false) : local.failure_actions[action.id].choose_by == "pod" ? length(action.resource_arns) + length(action.tags) + length(action.filters) == 0 && length(setsubtract(["clusterIdentifier", "namespace", "selectorType", "selectorValue"], keys(action.target_parameters))) == 0 : length(action.resource_arns) + length(action.tags) + length(action.filters) + length(action.target_parameters) == 0, false))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : !contains(keys(local.failure_actions), action.id) || try(action.id != "aws:elasticache:replicationgroup-interrupt-az-power" || length(action.target_parameters["availabilityZoneIdentifier"]) > 0, false)]]))
    error_message = "failure_tests actions for a cache need target_parameters with availabilityZoneIdentifier. Invalid: ${join(", ", flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : "${key}/${name}" if !(!contains(keys(local.failure_actions), action.id) || try(action.id != "aws:elasticache:replicationgroup-interrupt-az-power" || length(action.target_parameters["availabilityZoneIdentifier"]) > 0, false))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : !contains(keys(local.failure_actions), action.id) || try(can(regex("^(ALL|COUNT\\([1-9][0-9]*\\)|PERCENT\\(([1-9][0-9]?|100)\\))$", action.choose)), false)]]))
    error_message = "failure_tests actions choose must be ALL, COUNT(n) or PERCENT(n) with n from 1 to 100. Invalid: ${join(", ", flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : "${key}/${name}" if !(!contains(keys(local.failure_actions), action.id) || try(can(regex("^(ALL|COUNT\\([1-9][0-9]*\\)|PERCENT\\(([1-9][0-9]?|100)\\))$", action.choose)), false))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : !contains(keys(local.failure_actions), action.id) || try(action.description == null || length(action.description) >= 1 && length(action.description) <= 512, false)]]))
    error_message = "failure_tests actions description must have 1 to 512 characters. Invalid: ${join(", ", flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : "${key}/${name}" if !(!contains(keys(local.failure_actions), action.id) || try(action.description == null || length(action.description) >= 1 && length(action.description) <= 512, false))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : !contains(keys(local.failure_actions), action.id) || try(!contains(keys(action.parameters), "documentArn") || can(regex("^arn:aws[a-z-]*:ssm:[a-z0-9-]+:([0-9]{12})?:document/.+$", action.parameters["documentArn"])), false)]]))
    error_message = "failure_tests actions documentArn must be the ARN of a Systems Manager document. Invalid: ${join(", ", flatten([for key, item in var.failure_tests : [for name, action in try(item.actions, {}) : "${key}/${name}" if !(!contains(keys(local.failure_actions), action.id) || try(!contains(keys(action.parameters), "documentArn") || can(regex("^arn:aws[a-z-]*:ssm:[a-z0-9-]+:([0-9]{12})?:document/.+$", action.parameters["documentArn"])), false))]]))}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try((length([for action in values(item.actions) : action if startswith(action.id, "aws:lambda:")]) > 0) == (item.lambda_config_arn != null) && (item.lambda_config_arn == null || can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]+/.+$", item.lambda_config_arn))), false)])
    error_message = "failure_tests lambda_config_arn is needed with aws:lambda actions, and only there: the ARN of the folder in S3 that is in AWS_FIS_CONFIGURATION_LOCATION of the functions. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try((length([for action in values(item.actions) : action if startswith(action.id, "aws:lambda:")]) > 0) == (item.lambda_config_arn != null) && (item.lambda_config_arn == null || can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]+/.+$", item.lambda_config_arn))), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(length(item.other_account_roles) <= 40 && alltrue([for role in values(item.other_account_roles) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", role.role_arn)) && (role.description == null || length(role.description) <= 512)]) && length(distinct([for role in values(item.other_account_roles) : split(":", role.role_arn)[4]])) == length(item.other_account_roles), false)])
    error_message = "failure_tests other_account_roles: at most 40 ARNs of roles, one for each account, with descriptions of at most 512 characters. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(length(item.other_account_roles) <= 40 && alltrue([for role in values(item.other_account_roles) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", role.role_arn)) && (role.description == null || length(role.description) <= 512)]) && length(distinct([for role in values(item.other_account_roles) : split(":", role.role_arn)[4]])) == length(item.other_account_roles), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(item.report == null || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", item.report.bucket_name)) && can(regex("^[A-Za-z0-9_.=-]+(/[A-Za-z0-9_.=-]+)*$", item.report.prefix)) && item.report.minutes_before >= 1 && item.report.minutes_before <= 30 && item.report.minutes_after >= 1 && item.report.minutes_after <= 120 && floor(item.report.minutes_before) == item.report.minutes_before && floor(item.report.minutes_after) == item.report.minutes_after, false)])
    error_message = "failure_tests report needs the name of a bucket, a prefix without / at the start and end, minutes_before from 1 to 30 and minutes_after from 1 to 120. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(item.report == null || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", item.report.bucket_name)) && can(regex("^[A-Za-z0-9_.=-]+(/[A-Za-z0-9_.=-]+)*$", item.report.prefix)) && item.report.minutes_before >= 1 && item.report.minutes_before <= 30 && item.report.minutes_after >= 1 && item.report.minutes_after <= 120 && floor(item.report.minutes_before) == item.report.minutes_before && floor(item.report.minutes_after) == item.report.minutes_after, false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(item.report == null || (item.report.dashboard_arn == null || can(regex("^arn:aws[a-z-]*:cloudwatch::[0-9]{12}:dashboard/.+$", item.report.dashboard_arn))) && (item.report.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", item.report.kms_key_arn))), false)])
    error_message = "failure_tests report dashboard_arn must be the ARN of a CloudWatch dashboard, and kms_key_arn the ARN of a KMS key. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(item.report == null || (item.report.dashboard_arn == null || can(regex("^arn:aws[a-z-]*:cloudwatch::[0-9]{12}:dashboard/.+$", item.report.dashboard_arn))) && (item.report.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", item.report.kms_key_arn))), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try((item.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.role.arn))) && alltrue([for arn in item.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && length(distinct(item.managed_policy_arns)) == length(item.managed_policy_arns) && (item.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", item.permissions_boundary_arn))), false)])
    error_message = "failure_tests role needs the ARN of a role, and managed_policy_arns and permissions_boundary_arn ARNs of IAM policies, each only once. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try((item.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.role.arn))) && alltrue([for arn in item.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && length(distinct(item.managed_policy_arns)) == length(item.managed_policy_arns) && (item.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", item.permissions_boundary_arn))), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(item.role == null || length(item.managed_policy_arns) == 0 && item.permissions_boundary_arn == null, false)])
    error_message = "failure_tests managed_policy_arns and permissions_boundary_arn are for the role of the module. Leave them out with role. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(item.role == null || length(item.managed_policy_arns) == 0 && item.permissions_boundary_arn == null, false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(item.schedule == null || can(regex("^(rate|cron|at)\\(.+\\)$", item.schedule.expression)) && can(regex("^[A-Za-z0-9_+/-]{1,50}$", item.schedule.timezone)), false)])
    error_message = "failure_tests schedule expression must be cron(...), rate(...) or at(...), and timezone a name such as Europe/Berlin. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(item.schedule == null || can(regex("^(rate|cron|at)\\(.+\\)$", item.schedule.expression)) && can(regex("^[A-Za-z0-9_+/-]{1,50}$", item.schedule.timezone)), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.failure_tests : item == null || try(item.schedule == null || !item.run_without_stop_alarm, false)])
    error_message = "failure_tests with a schedule need stop_alarm_arns, because nobody watches the test. Invalid keys: ${join(", ", [for key, item in var.failure_tests : key if !(item == null || try(item.schedule == null || !item.run_without_stop_alarm, false))])}."
  }
}

variable "failure_test_logs" {
  description = "Log group with every step of the failure tests, off by default: set create = true. It exists only with a test. It uses encryption and kms_key_arn."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.failure_test_logs.retention_in_days)
    error_message = "failure_test_logs.retention_in_days must be a number of days that CloudWatch Logs allows, such as 7, 30, 90 or 365. Got ${var.failure_test_logs.retention_in_days}."
  }
}

variable "safety_lever" {
  description = "Emergency stop of AWS Fault Injection Service for the whole account and Region. stop_all = true stops every running test and blocks new ones, also those of other teams. null does not touch it. Set it in one place for each account."
  type = object({
    stop_all = bool
    reason   = string
  })
  default = null

  validation {
    condition     = var.safety_lever == null || try(var.safety_lever.stop_all != null && length(trimspace(var.safety_lever.reason)) >= 1, false)
    error_message = "safety_lever needs stop_all and a reason."
  }
}

variable "alarms" {
  description = "Alarms for services with a policy, off by default: set create = true. disabled skips single alarms, with the keys <service>_availability, <service>_multi_az and <service>_multi_region. An alarm exists for each part that the policy has. It goes off when the last assessment says that the target cannot be reached. There is no threshold: the answer is yes or no."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(keys(local.possible_alarms), key)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for key in var.alarms.disabled : key if !contains(keys(local.possible_alarms), key)])}. Allowed: ${join(", ", keys(local.possible_alarms))}."
  }
}

variable "alerts" {
  description = "Messages about events, by label. Each sends the events in events to an SNS topic. enabled = false pauses it. The topic must allow events.amazonaws.com. assessment: an assessment could not finish. dependency: a service calls something new, needs dependency_discovery. test: a failure test failed or was stopped by an alarm. Only for services and tests of this module."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["assessment", "test"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.alerts) : can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-resilience-hub-${key}") <= 53])
    error_message = "alerts keys start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-resilience-hub-<key> must be at most 53 characters. Invalid keys: ${join(", ", [for key in keys(var.alerts) : key if !(can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-resilience-hub-${key}") <= 53)])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, alert in var.alerts : key if !try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : alert == null || try(length(alert.events) > 0 && length(setsubtract(alert.events, ["assessment", "dependency", "test"])) == 0, false)])
    error_message = "alerts events needs at least one of assessment, dependency, test. Invalid keys: ${join(", ", [for key, alert in var.alerts : key if !(alert == null || try(length(alert.events) > 0 && length(setsubtract(alert.events, ["assessment", "dependency", "test"])) == 0, false))])}."
  }
}
