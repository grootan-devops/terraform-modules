variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Lowercase letters, digits and -. A change needs a new collection, so the plan stops for a collection that exists."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.application))
    error_message = "application must be non-empty and start with a lowercase letter and have only lowercase letters, digits and -. Got \"${var.application}\"."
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
  description = "Last part of every name <application>-<environment>-<name>. Lowercase letters, digits and -. A change needs a new collection, so the plan stops for a collection that exists."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.name))
    error_message = "name must be non-empty and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = var.collection_name != null || length("${var.application}-${var.environment}-${var.name}") <= 32
    error_message = "<application>-<environment>-<name> must be at most 32 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}. Use a shorter name, or set collection_name."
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

variable "collection_name" {
  description = "Own name of the collection, its group and its policies, 3 to 32 lowercase letters, digits and -. Null (default) is <application>-<environment>-<name>. A change needs a new collection, so the plan stops for a collection that exists."
  type        = string
  default     = null

  validation {
    condition     = var.collection_name == null ? true : can(regex("^[a-z][a-z0-9-]{2,31}$", var.collection_name))
    error_message = "collection_name must have 3 to 32 lowercase letters, digits and -, and start with a letter. Got \"${coalesce(var.collection_name, "null")}\"."
  }
}

variable "type" {
  description = "What the collection is for: search (text search of an app), time_series (logs and events) or vector (search by meaning, also for Bedrock). It can never change: the plan stops for a collection that exists."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["search", "time_series", "vector"], var.type)
    error_message = "type must be search, time_series or vector. Got \"${var.type}\"."
  }
}

variable "vector_acceleration" {
  description = "Build big vector indexes with graphics processors, only with type vector: ENABLED, DISABLED or ALLOWED. Null (default) leaves it to AWS, which has it on. It is paid by use."
  type        = string
  default     = null

  validation {
    condition     = var.vector_acceleration == null ? true : contains(["ENABLED", "DISABLED", "ALLOWED"], var.vector_acceleration) && var.type == "vector"
    error_message = "vector_acceleration must be ENABLED, DISABLED or ALLOWED, and only with type vector. Got \"${coalesce(var.vector_acceleration, "null")}\"."
  }
}

variable "encryption" {
  description = "Encryption of the data: customer_key (default) uses kms_key_arn, aws_key uses a key that AWS owns. A change needs a new collection, so the plan stops for a collection that exists."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the data, in the same account and Region. Needed with encryption customer_key. Create it with security/kms. A change needs a new collection, so the plan stops for a collection that exists."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed with encryption customer_key, and must be left out with aws_key."
  }
}

variable "capacity" {
  description = "Limits of the compute units (OCU) of the group, for writing (indexing) and for searching. AWS scales between them and bills each unit by the hour. min 0 (default) costs nothing without load, but the first request then waits. max is 8 each (default). Values: 0, 2, 4, 8, 16 or a multiple of 16 up to 1696; max needs 2 or more. Not with existing_group."
  type = object({
    min_indexing = optional(number, 0)
    max_indexing = optional(number, 8)
    min_search   = optional(number, 0)
    max_search   = optional(number, 8)
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for value in values(var.capacity) : contains([0, 2, 4, 8, 16], value) || (value > 16 && value <= 1696 && value % 16 == 0)]) && var.capacity.max_indexing >= 2 && var.capacity.max_search >= 2
    error_message = "capacity takes 0, 2, 4, 8, 16 or a multiple of 16 up to 1696, and max_indexing and max_search at least 2. Got ${jsonencode(var.capacity)}."
  }

  validation {
    condition     = var.capacity.min_indexing <= var.capacity.max_indexing && var.capacity.min_search <= var.capacity.max_search
    error_message = "capacity: min must not be above max. Got ${jsonencode(var.capacity)}."
  }

  validation {
    condition     = var.existing_group == null || var.capacity == { min_indexing = 0, max_indexing = 8, min_search = 0, max_search = 8 }
    error_message = "capacity belongs to the group. With existing_group set it in the call that made the group."
  }
}

variable "existing_group" {
  description = "Put the collection into the group of another call, as { name = module.<other>.group_name }, so that both share compute units. The group must have the same type and be NextGen. Null (default) makes an own group. A change needs a new collection, so the plan stops for a collection that exists."
  type        = object({ name = string })
  default     = null

  validation {
    condition     = var.existing_group == null ? true : can(regex("^[a-z][a-z0-9-]{2,31}$", var.existing_group.name))
    error_message = "existing_group.name must be the name of a collection group, 3 to 32 lowercase letters, digits and -."
  }
}

variable "network" {
  description = "Who reaches the collection. vpc_endpoint_ids are VPC endpoints of the service aoss-data, from network/vpc-endpoint, also of other accounts. bedrock = true lets Amazon Bedrock in, for knowledge bases. dashboards = true also opens OpenSearch Dashboards to the VPC endpoints. public = true (default false) opens all to the internet; a request then still needs a signature and a role in reader_arns, writer_arns or admin_arns."
  type = object({
    vpc_endpoint_ids = optional(list(string), [])
    bedrock          = optional(bool, false)
    dashboards       = optional(bool, false)
    public           = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.network.public || var.network.bedrock || length(var.network.vpc_endpoint_ids) > 0
    error_message = "Nobody can reach the collection. Set network.vpc_endpoint_ids, network.bedrock = true or network.public = true."
  }

  validation {
    condition     = !var.network.public || (length(var.network.vpc_endpoint_ids) == 0 && !var.network.bedrock)
    error_message = "With network.public = true AWS ignores vpc_endpoint_ids and bedrock. Leave them out."
  }

  validation {
    condition     = !var.network.dashboards || var.network.public || length(var.network.vpc_endpoint_ids) > 0
    error_message = "network.dashboards needs vpc_endpoint_ids or public = true. Bedrock cannot open Dashboards."
  }

  validation {
    condition     = alltrue([for id in var.network.vpc_endpoint_ids : can(regex("^vpce-[0-9a-f]{8,17}$", id))])
    error_message = "network.vpc_endpoint_ids must be IDs of VPC endpoints, vpce-... Got ${jsonencode(var.network.vpc_endpoint_ids)}."
  }
}

variable "reader_arns" {
  description = "Who may read, by label. A role of this account, or a person or group of the login as saml/<account>/<provider>/group/<name> or iamidentitycenter/<instance>/group/<id>. A role also needs user_policy_json in its own rights. Roles of other accounts are not supported by AWS."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for principal in values(var.reader_arns) : can(regex("^(arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+|saml/[0-9]{12}/[^/]+/(user|group)/.+|iamidentitycenter/[^/]+/(user|group)/.+)$", principal))])
    error_message = "reader_arns must be ARNs of IAM roles, saml/... or iamidentitycenter/... Wrong labels: ${join(", ", [for label, principal in var.reader_arns : label if !can(regex("^(arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+|saml/[0-9]{12}/[^/]+/(user|group)/.+|iamidentitycenter/[^/]+/(user|group)/.+)$", principal))])}."
  }
}

variable "writer_arns" {
  description = "Who may read and write, also create and change indexes, by label. The same values as reader_arns."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for principal in values(var.writer_arns) : can(regex("^(arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+|saml/[0-9]{12}/[^/]+/(user|group)/.+|iamidentitycenter/[^/]+/(user|group)/.+)$", principal))])
    error_message = "writer_arns must be ARNs of IAM roles, saml/... or iamidentitycenter/... Wrong labels: ${join(", ", [for label, principal in var.writer_arns : label if !can(regex("^(arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+|saml/[0-9]{12}/[^/]+/(user|group)/.+|iamidentitycenter/[^/]+/(user|group)/.+)$", principal))])}."
  }
}

variable "admin_arns" {
  description = "Who may do everything with the data, also delete indexes and restore snapshots, by label. The same values as reader_arns."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for principal in values(var.admin_arns) : can(regex("^(arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+|saml/[0-9]{12}/[^/]+/(user|group)/.+|iamidentitycenter/[^/]+/(user|group)/.+)$", principal))])
    error_message = "admin_arns must be ARNs of IAM roles, saml/... or iamidentitycenter/... Wrong labels: ${join(", ", [for label, principal in var.admin_arns : label if !can(regex("^(arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+|saml/[0-9]{12}/[^/]+/(user|group)/.+|iamidentitycenter/[^/]+/(user|group)/.+)$", principal))])}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: server_errors, search_errors and write_errors (1 in each of 5 minutes), search_capacity and indexing_capacity (80 percent of the max of the group), and, only with an entry in thresholds, search_slow and write_slow (milliseconds)."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds have unknown keys: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys))}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = length([for key, value in var.alarms.thresholds : key if try(value <= 0, true)]) == 0
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if try(value <= 0, true)])}."
  }
}
