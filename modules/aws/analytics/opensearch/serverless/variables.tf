variable "application" {
  description = "Application name. First part of the rendered name <application>-<environment>-<name> and the Application tag."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.application)) > 0
    error_message = "application is \"${var.application}\". Allowed: a non-empty string. The rendered name rules are checked on name."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  # V1
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Name of the collection within the application. The collection and the collection group are named <application>-<environment>-<name>, the network policy <rendered>-net and the data access policy <rendered>-data. The rendered name must be 3 to 27 characters matching ^[a-z][a-z0-9-]+$. ForceNew: a change replaces the collection and deletes its data."
  type        = string
  nullable    = false

  # V5: 27 characters leave room for the -data suffix within the 32-character AOSS policy name limit.
  validation {
    condition = (
      length(trimspace(var.name)) > 0 &&
      can(regex("^[a-z][a-z0-9-]+$", "${var.application}-${var.environment}-${var.name}")) &&
      length("${var.application}-${var.environment}-${var.name}") >= 3 &&
      length("${var.application}-${var.environment}-${var.name}") <= 27
    )
    error_message = "The rendered name \"${var.application}-${var.environment}-${var.name}\" (${length("${var.application}-${var.environment}-${var.name}")} characters) is invalid. Allowed: a non-empty name and a rendered name of 3 to 27 characters matching ^[a-z][a-z0-9-]+$ (lowercase letters, digits and hyphens, starting with a letter). 27 leaves room for the -data policy suffix within the 32-character AOSS limit."
  }
}

variable "tags" {
  description = "Caller tags for the collection and the collection group, merged under the mandatory tags (Application, Environment, Name, ManagedBy), which always win. At most 46 entries. Keys must not start with aws: in any casing (reserved by AWS). The policies have no tags argument."
  type        = map(string)
  default     = {}
  nullable    = false

  # V2
  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  # V2: AWS reserves the aws: prefix. Same check as observability/cloudwatch/alarm, so the error
  # names this module's input instead of the alarm child's.
  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT, same account) that encrypts the collection through encryption_config. Required. The AOSS API takes the key ARN, so key IDs and aliases are rejected. Create the key with security/kms at the root of your stack and pass its arn. ForceNew: a different key replaces the collection and deletes its data."
  type        = string
  nullable    = false

  # V3: standard 03 section 3.3 pattern, ARN branch only.
  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN matching ^arn:aws[a-z-]*:kms:<region>:<12-digit account>:key/(mrk-)?<key id>$. Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "collection" {
  description = "The collection. type (required, ForceNew): SEARCH, TIMESERIES or VECTORSEARCH. description: at most 1000 characters. vector_acceleration: ENABLED, DISABLED or ALLOWED, only with type = VECTORSEARCH; null leaves the service default."
  type = object({
    type                = string
    description         = optional(string)
    vector_acceleration = optional(string)
  })
  nullable = false

  # V4
  validation {
    condition     = try(contains(["SEARCH", "TIMESERIES", "VECTORSEARCH"], var.collection.type), false)
    error_message = "collection.type is \"${coalesce(var.collection.type, "null")}\". Allowed values: SEARCH, TIMESERIES, VECTORSEARCH."
  }

  # V4
  validation {
    condition     = var.collection.description == null ? true : length(var.collection.description) <= 1000
    error_message = "collection.description has ${var.collection.description == null ? 0 : length(var.collection.description)} characters. Allowed: at most 1000."
  }

  # X5
  validation {
    condition = var.collection.vector_acceleration == null ? true : (
      contains(["ENABLED", "DISABLED", "ALLOWED"], var.collection.vector_acceleration) &&
      var.collection.type == "VECTORSEARCH"
    )
    error_message = "collection.vector_acceleration is \"${coalesce(var.collection.vector_acceleration, "null")}\" with type \"${coalesce(var.collection.type, "null")}\". Allowed: null, or ENABLED, DISABLED or ALLOWED with type = VECTORSEARCH."
  }
}

variable "collection_group" {
  description = "NextGen collection group. create = true (default) owns a group named <application>-<environment>-<name> with standby replicas on; capacity sets its OCU limits (each 0, 2, 4, 8, 16 or a multiple of 16 up to 1696; null sends the AWS defaults min 0, max 96). create = false joins the existing NextGen group existing_name instead; description and capacity are then not allowed. A group holds one collection type only."
  type = object({
    create        = optional(bool, true)
    existing_name = optional(string)
    description   = optional(string)
    capacity = optional(object({
      min_indexing_ocu = optional(number, 0)
      max_indexing_ocu = optional(number, 96)
      min_search_ocu   = optional(number, 0)
      max_search_ocu   = optional(number, 96)
    }))
  })
  default  = {}
  nullable = false

  # X6
  validation {
    condition = var.collection_group.create ? var.collection_group.existing_name == null : (
      try(length(trimspace(var.collection_group.existing_name)) > 0, false) &&
      var.collection_group.description == null &&
      var.collection_group.capacity == null
    )
    error_message = "collection_group: create = ${var.collection_group.create}, existing_name = ${jsonencode(var.collection_group.existing_name)}, description set = ${var.collection_group.description != null}, capacity set = ${var.collection_group.capacity != null}. Allowed: create = true without existing_name, or create = false with existing_name and without description and capacity."
  }

  validation {
    condition     = var.collection_group.description == null ? true : length(var.collection_group.description) <= 1000
    error_message = "collection_group.description has ${var.collection_group.description == null ? 0 : length(var.collection_group.description)} characters. Allowed: at most 1000."
  }

  # X7
  validation {
    condition = var.collection_group.capacity == null ? true : try(
      alltrue([
        for value in values(var.collection_group.capacity) :
        contains([0, 2, 4, 8, 16], value) || (value >= 16 && value <= 1696 && value % 16 == 0)
      ]) &&
      var.collection_group.capacity.min_indexing_ocu <= var.collection_group.capacity.max_indexing_ocu &&
      var.collection_group.capacity.min_search_ocu <= var.collection_group.capacity.max_search_ocu,
      false
    )
    error_message = "collection_group.capacity is ${jsonencode(var.collection_group.capacity)}. Allowed: each value 0, 2, 4, 8, 16 or a multiple of 16 up to 1696, with min_indexing_ocu <= max_indexing_ocu and min_search_ocu <= max_search_ocu."
  }
}

variable "network" {
  description = "Network access policy. Private by default: allow_public = false needs vpc_endpoint_ids (aoss-data PrivateLink endpoints, vpce-...) or source_services (only bedrock.amazonaws.com). allow_public = true opens the collection to the internet and forbids both lists. dashboards = true also exposes OpenSearch Dashboards (through vpc_endpoint_ids when private) and needs at least one principal."
  type = object({
    allow_public     = optional(bool, false)
    dashboards       = optional(bool, false)
    vpc_endpoint_ids = optional(set(string), [])
    source_services  = optional(set(string), [])
  })
  nullable = false

  # X1: AWS ignores source lists on a public rule.
  validation {
    condition     = !var.network.allow_public || (length(var.network.vpc_endpoint_ids) == 0 && length(var.network.source_services) == 0)
    error_message = "network.allow_public = true with vpc_endpoint_ids ${jsonencode(var.network.vpc_endpoint_ids)} and source_services ${jsonencode(var.network.source_services)}. Allowed: allow_public = true with both lists empty (AWS ignores them on a public rule)."
  }

  # X2
  validation {
    condition     = var.network.allow_public || length(var.network.vpc_endpoint_ids) + length(var.network.source_services) > 0
    error_message = "network.allow_public = false with no vpc_endpoint_ids and no source_services leaves the collection unreachable. Allowed: at least one vpc_endpoint_ids or source_services entry, or allow_public = true."
  }

  # X3
  validation {
    condition     = !var.network.dashboards || var.network.allow_public || length(var.network.vpc_endpoint_ids) > 0
    error_message = "network.dashboards = true on a private collection needs vpc_endpoint_ids; source_services cannot reach Dashboards. Got vpc_endpoint_ids ${jsonencode(var.network.vpc_endpoint_ids)}."
  }

  # X4
  validation {
    condition     = alltrue([for service in var.network.source_services : service == "bedrock.amazonaws.com"])
    error_message = "network.source_services is ${jsonencode(var.network.source_services)}. Allowed values: bedrock.amazonaws.com."
  }

  # X4: pattern only; existence is not checked (endpoints from other accounts are valid).
  validation {
    condition     = alltrue([for id in var.network.vpc_endpoint_ids : can(regex("^vpce-[0-9a-f]{8,17}$", id))])
    error_message = "network.vpc_endpoint_ids is ${jsonencode(var.network.vpc_endpoint_ids)}. Allowed: VPC endpoint IDs matching ^vpce-[0-9a-f]{8,17}$."
  }

  # X8: a data access policy is required to reach Dashboards.
  validation {
    condition     = !var.network.dashboards || length(var.reader_arns) + length(var.writer_arns) + length(var.admin_arns) > 0
    error_message = "network.dashboards = true needs at least one principal in reader_arns, writer_arns or admin_arns. Got none."
  }
}

variable "reader_arns" {
  description = "Same-account IAM role ARNs granted read access in the data access policy (collection DescribeCollectionItems; index DescribeIndex, ReadDocument). Map key is a stable label. Each role also needs data_plane_policy_json in its identity policy."
  type        = map(string)
  default     = {}
  nullable    = false

  # X10: IAM's path and name character set. RE2 \w is ASCII only, so every accepted ARN is ASCII
  # and the L3 policy size check (length() counts characters) equals the byte count.
  validation {
    condition     = alltrue([for arn in values(var.reader_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[\\w+=,.@/-]+$", arn))])
    error_message = "reader_arns has invalid entries: ${jsonencode({ for key, arn in var.reader_arns : key => arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[\\w+=,.@/-]+$", arn)) })}. Allowed: IAM role ARNs matching ^arn:aws[a-z-]*:iam::<12-digit account>:role/[\\w+=,.@/-]+$ (IAM path and name characters, ASCII only)."
  }
}

variable "writer_arns" {
  description = "Same-account IAM role ARNs granted read and write access (reader permissions plus collection CreateCollectionItems, UpdateCollectionItems; index CreateIndex, UpdateIndex, WriteDocument). Map key is a stable label. Each role also needs data_plane_policy_json in its identity policy."
  type        = map(string)
  default     = {}
  nullable    = false

  # X10
  validation {
    condition     = alltrue([for arn in values(var.writer_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[\\w+=,.@/-]+$", arn))])
    error_message = "writer_arns has invalid entries: ${jsonencode({ for key, arn in var.writer_arns : key => arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[\\w+=,.@/-]+$", arn)) })}. Allowed: IAM role ARNs matching ^arn:aws[a-z-]*:iam::<12-digit account>:role/[\\w+=,.@/-]+$ (IAM path and name characters, ASCII only)."
  }
}

variable "admin_arns" {
  description = "Same-account IAM role ARNs granted administrative access (writer permissions plus collection DeleteCollectionItems, DescribeSnapshot, RestoreSnapshot; index DeleteIndex). Map key is a stable label. Each role also needs data_plane_policy_json in its identity policy."
  type        = map(string)
  default     = {}
  nullable    = false

  # X10
  validation {
    condition     = alltrue([for arn in values(var.admin_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[\\w+=,.@/-]+$", arn))])
    error_message = "admin_arns has invalid entries: ${jsonencode({ for key, arn in var.admin_arns : key => arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[\\w+=,.@/-]+$", arn)) })}. Allowed: IAM role ARNs matching ^arn:aws[a-z-]*:iam::<12-digit account>:role/[\\w+=,.@/-]+$ (IAM path and name characters, ASCII only)."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. thresholds overrides a default by key. Keys: server_errors, search_request_errors, ingestion_request_errors, search_latency, ingestion_latency, search_ocu, indexing_ocu."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  # X9
  validation {
    condition     = alltrue([for key in setunion(var.alarms.disabled, keys(var.alarms.thresholds)) : contains(local.alarm_keys, key)])
    error_message = "alarms has unknown keys: ${jsonencode([for key in setunion(var.alarms.disabled, keys(var.alarms.thresholds)) : key if !contains(local.alarm_keys, key)])}. Allowed keys: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : value >= 0])
    error_message = "alarms.thresholds has negative values: ${jsonencode({ for key, value in var.alarms.thresholds : key => value if value < 0 })}. Allowed: numbers >= 0."
  }

  # X9: an OCU alarm fires at 80% of the group maximum. A maximum of 0 (valid per X7) gives
  # threshold 0, which every datapoint meets. The existing-group case is checked on the data source.
  validation {
    condition = !var.alarms.create || !var.collection_group.create || var.collection_group.capacity == null ? true : (
      (contains(var.alarms.disabled, "search_ocu") || var.collection_group.capacity.max_search_ocu > 0) &&
      (contains(var.alarms.disabled, "indexing_ocu") || var.collection_group.capacity.max_indexing_ocu > 0)
    )
    error_message = "alarms.create = true with collection_group.capacity max_search_ocu = ${try(var.collection_group.capacity.max_search_ocu, "null")} and max_indexing_ocu = ${try(var.collection_group.capacity.max_indexing_ocu, "null")}: an OCU alarm on a maximum of 0 has threshold 0 and is always in ALARM. Allowed: a maximum above 0, or the matching key (search_ocu, indexing_ocu) in alarms.disabled."
  }
}
