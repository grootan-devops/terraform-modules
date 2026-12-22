variable "application" {
  description = "Application label. First part of the keyspace name <application>_<environment>_<name> and the Application tag. Lowercase letters, digits and underscores, starting with a letter (keyspace names forbid hyphens)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]*$", var.application))
    error_message = "application is \"${var.application}\". Allowed: ^[a-z][a-z0-9_]*$ (lowercase letters, digits and underscores, starting with a letter; no hyphens)."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Keyspace name part. Last part of the keyspace name <application>_<environment>_<name>, which must be 48 characters or fewer (no truncation). Lowercase letters, digits and underscores, starting with a letter. Changing application, environment or name replaces the keyspace and every table in it."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]*$", var.name))
    error_message = "name is \"${var.name}\". Allowed: ^[a-z][a-z0-9_]*$ (lowercase letters, digits and underscores, starting with a letter; no hyphens)."
  }

  validation {
    condition     = length("${var.application}_${var.environment}_${var.name}") <= 48
    error_message = "The rendered keyspace name \"${var.application}_${var.environment}_${var.name}\" has ${length("${var.application}_${var.environment}_${var.name}")} characters. Allowed: at most 48 characters (Keyspaces limit; the module does not truncate). Shorten application or name."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed symmetric KMS key (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT, enabled) in the caller's account that encrypts every table. Required. The key ARN only (key/<id> or key/mrk-<id>); key IDs and aliases are rejected because Keyspaces takes a key ARN. Use a key in the provider's Region. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN arn:<partition>:kms:<region>:<account>:key/<key-id> (or key/mrk-<id>). Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "tables" {
  description = "Tables in the keyspace, keyed by table name (^[a-z][a-z0-9_]{0,47}$). columns: map of column name (^[0-9a-z_]{1,48}$) to CQL type (for example text, int, timestamp, list<text>, map<text, int>); every key and static column must be listed. partition_keys: at least one column. clustering_keys: list of { name, order_by = ASC (default) or DESC }, default []. static_columns: non-key columns shared by a partition, default []; needs at least one clustering key. comment: optional table description. ttl: { custom_enabled = false, default_seconds = null }; default_seconds 1 to 630720000. Every table is on-demand, has PITR on and is encrypted with kms_key_arn. Removing a column or changing a key replaces the table; enabling custom TTL cannot be undone (keep custom_enabled = true once applied)."
  type = map(object({
    columns        = map(string)
    partition_keys = list(string)
    clustering_keys = optional(list(object({
      name     = string
      order_by = optional(string, "ASC")
    })), [])
    static_columns = optional(set(string), [])
    comment        = optional(string)
    ttl = optional(object({
      custom_enabled  = optional(bool, false)
      default_seconds = optional(number)
    }), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.tables) : can(regex("^[a-z][a-z0-9_]{0,47}$", key))])
    error_message = "tables keys ${jsonencode([for key in keys(var.tables) : key if !can(regex("^[a-z][a-z0-9_]{0,47}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,47}$ (the key is the table name)."
  }

  validation {
    condition     = alltrue(flatten([for table in values(var.tables) : [for column in keys(table.columns) : can(regex("^[0-9a-z_]{1,48}$", column))]]))
    error_message = "tables column names ${jsonencode(flatten([for key, table in var.tables : [for column in keys(table.columns) : "${key}.${column}" if !can(regex("^[0-9a-z_]{1,48}$", column))]]))} are invalid. Allowed: ^[0-9a-z_]{1,48}$."
  }

  validation {
    condition     = alltrue(flatten([for table in values(var.tables) : [for type in values(table.columns) : can(regex("^[0-9a-z]+(<[0-9a-z]+(, *[0-9a-z]+){0,1}>)?$", type))]]))
    error_message = "tables column types ${jsonencode(merge({}, [for key, table in var.tables : { for column, type in table.columns : "${key}.${column}" => type if !can(regex("^[0-9a-z]+(<[0-9a-z]+(, *[0-9a-z]+){0,1}>)?$", type)) }]...))} are invalid. Allowed: ^[0-9a-z]+(<[0-9a-z]+(, *[0-9a-z]+){0,1}>)?$, a lowercase CQL type with at most two lowercase type arguments (for example text, list<text>, map<text, int>)."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : length(table.partition_keys) >= 1])
    error_message = "tables ${jsonencode([for key, table in var.tables : key if length(table.partition_keys) == 0])} have no partition_keys. Allowed: at least one partition key column per table."
  }

  validation {
    condition     = alltrue(flatten([for table in values(var.tables) : [for clustering in table.clustering_keys : contains(["ASC", "DESC"], clustering.order_by)]]))
    error_message = "tables clustering_keys order_by values ${jsonencode(flatten([for key, table in var.tables : [for clustering in table.clustering_keys : "${key}.${clustering.name}=${clustering.order_by}" if !contains(["ASC", "DESC"], clustering.order_by)]]))} are invalid. Allowed values: ASC, DESC."
  }

  validation {
    condition = alltrue([
      for table in values(var.tables) : length(setsubtract(concat(table.partition_keys, [for clustering in table.clustering_keys : clustering.name], tolist(table.static_columns)), keys(table.columns))) == 0
    ])
    error_message = "tables name key or static columns that are not in columns: ${jsonencode({
      for key, table in var.tables : key => setsubtract(concat(table.partition_keys, [for clustering in table.clustering_keys : clustering.name], tolist(table.static_columns)), keys(table.columns))
      if length(setsubtract(concat(table.partition_keys, [for clustering in table.clustering_keys : clustering.name], tolist(table.static_columns)), keys(table.columns))) > 0
    })}. Allowed: every partition_keys, clustering_keys and static_columns entry is a key of the table's columns."
  }

  validation {
    condition = alltrue([
      for table in values(var.tables) : length(setintersection(table.static_columns, concat(table.partition_keys, [for clustering in table.clustering_keys : clustering.name]))) == 0
    ])
    error_message = "tables static_columns that are primary-key columns: ${jsonencode({
      for key, table in var.tables : key => setintersection(table.static_columns, concat(table.partition_keys, [for clustering in table.clustering_keys : clustering.name]))
      if length(setintersection(table.static_columns, concat(table.partition_keys, [for clustering in table.clustering_keys : clustering.name]))) > 0
    })}. Allowed: a static column is not a partition or clustering key column."
  }

  validation {
    condition = alltrue([
      for table in values(var.tables) : length(distinct(concat(table.partition_keys, [for clustering in table.clustering_keys : clustering.name]))) == length(table.partition_keys) + length(table.clustering_keys)
    ])
    error_message = "tables with duplicate key columns: ${jsonencode({
      for key, table in var.tables : key => concat(table.partition_keys, [for clustering in table.clustering_keys : clustering.name])
      if length(distinct(concat(table.partition_keys, [for clustering in table.clustering_keys : clustering.name]))) != length(table.partition_keys) + length(table.clustering_keys)
    })}. Allowed: each column at most once across partition_keys and clustering_keys."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : length(table.static_columns) == 0 || length(table.clustering_keys) > 0])
    error_message = "tables ${jsonencode([for key, table in var.tables : key if length(table.static_columns) > 0 && length(table.clustering_keys) == 0])} have static_columns but no clustering_keys. Allowed: static_columns only on a table with at least one clustering key (CQL rule)."
  }

  validation {
    condition = alltrue([
      for table in values(var.tables) : table.ttl.default_seconds == null ? true : floor(table.ttl.default_seconds) == table.ttl.default_seconds && table.ttl.default_seconds >= 1 && table.ttl.default_seconds <= 630720000
    ])
    error_message = "tables ttl.default_seconds ${jsonencode({ for key, table in var.tables : key => table.ttl.default_seconds if table.ttl.default_seconds != null })} are invalid. Allowed: null or a whole number from 1 to 630720000 (20 years)."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them for every table. disabled skips single alarm keys on every table; thresholds overrides a default threshold by key. Keys: system_errors, read_throttle_events, write_throttle_events, storage_partition_throughput_exceeded."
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
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN arn:<partition>:sns:<region>:<account>:<topic>."
  }

  validation {
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["read_throttle_events", "storage_partition_throughput_exceeded", "system_errors", "write_throttle_events"])) == 0
    error_message = "alarms.thresholds and alarms.disabled name unknown keys ${jsonencode(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["read_throttle_events", "storage_partition_throughput_exceeded", "system_errors", "write_throttle_events"]))}. Allowed keys: read_throttle_events, storage_partition_throughput_exceeded, system_errors, write_throttle_events."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource. At most 46 entries; keys must not start with aws:. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} distinct keys with the 4 governance tags. Allowed: at most 46 (AWS allows 50 tags per resource; leave room for the stack's default_tags)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}
