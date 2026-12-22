variable "application" {
  description = "Application name. Used for the Application tag and the alarm names. Lowercase letters, digits and hyphens; starts and ends with a letter or digit."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.application))
    error_message = "application is \"${var.application}\". Allowed: lowercase letters, digits and hyphens, starting and ending with a letter or digit."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Table name, used exactly as given (not rendered) for the table and its Name tag. 1 to 255 lowercase letters, digits and underscores, starting and ending with a letter or digit. Hyphens are not allowed. A change renames the table in place."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9_]{0,253}[a-z0-9])?$", var.name))
    error_message = "name is \"${var.name}\". Allowed: 1 to 255 lowercase letters, digits and underscores, starting and ending with a letter or digit (no hyphens or periods)."
  }
}

variable "namespace" {
  description = "Namespace that holds the table, used exactly as given. Pass an entry of the storage/s3tables namespaces output so the table waits for its namespace. 1 to 255 lowercase letters, digits and underscores, starting and ending with a letter or digit, not starting with aws. A change moves the table in place."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9_]{0,253}[a-z0-9])?$", var.namespace)) && !startswith(var.namespace, "aws")
    error_message = "namespace is \"${var.namespace}\". Allowed: 1 to 255 lowercase letters, digits and underscores, starting and ending with a letter or digit, not starting with aws (no hyphens or periods)."
  }
}

variable "table_bucket_arn" {
  description = "ARN of the table bucket that holds the table (the storage/s3tables arn output). It must be in the caller's account and Region. A change replaces the table."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.table_bucket_arn))
    error_message = "table_bucket_arn is \"${var.table_bucket_arn}\". Allowed: a table bucket ARN matching ^arn:aws[a-z-]*:s3tables:<region>:<12-digit account>:bucket/<name>$."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the table and passed to the alarm child. At most 46; keys must not start with aws:. Provider default_tags count against the same 50-tag AWS limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN of the table bucket's customer managed KMS key (the storage/s3tables kms_key_arn output). Required. By default the table inherits this key from the bucket and the module checks it. S3 Tables takes a key ARN only, so key IDs and aliases are rejected."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key id>). Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "encryption" {
  description = "Per-table encryption. kms_key_arn (default null) inherits the table bucket's key. Set it to a customer managed key ARN to encrypt this table with its own key; the module then checks that key instead. Changing it on an existing table replaces the table and deletes its data; setting it back to null keeps the current key."
  type = object({
    kms_key_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.encryption.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", coalesce(var.encryption.kms_key_arn, "null")))
    error_message = "encryption.kms_key_arn is \"${coalesce(var.encryption.kms_key_arn, "null")}\". Allowed: null (inherit the bucket key) or a KMS key ARN. Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "maintenance" {
  description = "Table maintenance. compaction: status (enabled or disabled, default enabled) and target_file_size_mb (default 512, 64 to 512). snapshot_management: status (default enabled), min_snapshots_to_keep (default 1, at least 1) and max_snapshot_age_hours (default 120, at least 1). All numbers are whole numbers."
  type = object({
    compaction = optional(object({
      status              = optional(string, "enabled")
      target_file_size_mb = optional(number, 512)
    }), {})
    snapshot_management = optional(object({
      status                 = optional(string, "enabled")
      min_snapshots_to_keep  = optional(number, 1)
      max_snapshot_age_hours = optional(number, 120)
    }), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["enabled", "disabled"], var.maintenance.compaction.status) && contains(["enabled", "disabled"], var.maintenance.snapshot_management.status)
    error_message = "maintenance.compaction.status is \"${var.maintenance.compaction.status}\" and maintenance.snapshot_management.status is \"${var.maintenance.snapshot_management.status}\". Allowed: enabled or disabled."
  }

  validation {
    condition     = var.maintenance.compaction.target_file_size_mb >= 64 && var.maintenance.compaction.target_file_size_mb <= 512 && floor(var.maintenance.compaction.target_file_size_mb) == var.maintenance.compaction.target_file_size_mb
    error_message = "maintenance.compaction.target_file_size_mb is ${var.maintenance.compaction.target_file_size_mb}. Allowed: a whole number from 64 to 512."
  }

  validation {
    condition     = var.maintenance.snapshot_management.min_snapshots_to_keep >= 1 && floor(var.maintenance.snapshot_management.min_snapshots_to_keep) == var.maintenance.snapshot_management.min_snapshots_to_keep
    error_message = "maintenance.snapshot_management.min_snapshots_to_keep is ${var.maintenance.snapshot_management.min_snapshots_to_keep}. Allowed: a whole number of at least 1."
  }

  validation {
    condition     = var.maintenance.snapshot_management.max_snapshot_age_hours >= 1 && floor(var.maintenance.snapshot_management.max_snapshot_age_hours) == var.maintenance.snapshot_management.max_snapshot_age_hours
    error_message = "maintenance.snapshot_management.max_snapshot_age_hours is ${var.maintenance.snapshot_management.max_snapshot_age_hours}. Allowed: a whole number of at least 1."
  }
}

variable "iceberg" {
  description = "Optional Apache Iceberg schema set at creation. fields: list of {name, type (a lowercase Iceberg primitive type: boolean, int, long, float, double, decimal(P,S), date, time, timestamp, timestamptz, string, uuid, fixed[L] or binary), required (default false)}; properties: Iceberg table properties (default {}), allowed only with fields. Empty fields creates the table without a schema. Any change replaces the table and deletes its data. Use lowercase column names: AWS analytics services do not show tables with uppercase names."
  type = object({
    fields = optional(list(object({
      name     = string
      type     = string
      required = optional(bool, false)
    })), [])
    properties = optional(map(string), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(var.iceberg.fields) > 0 || length(var.iceberg.properties) == 0
    error_message = "iceberg.properties has ${length(var.iceberg.properties)} entries but iceberg.fields is empty. Allowed: properties only together with at least one field (the provider needs a schema in the iceberg block)."
  }

  validation {
    condition     = alltrue([for field in var.iceberg.fields : length(trimspace(field.name)) > 0 && length(trimspace(field.type)) > 0])
    error_message = "iceberg.fields has entries with an empty name or type: ${jsonencode([for index, field in var.iceberg.fields : index if length(trimspace(field.name)) == 0 || length(trimspace(field.type)) == 0])}. Allowed: a non-empty name and type for every field."
  }

  validation {
    condition     = alltrue([for field in var.iceberg.fields : can(regex("^(boolean|int|long|float|double|date|time|timestamp|timestamptz|string|uuid|binary|decimal\\( *[0-9]+ *, *[0-9]+ *\\)|fixed\\[ *[0-9]+ *\\])$", field.type))])
    error_message = "iceberg.fields have unsupported types: ${jsonencode({ for field in var.iceberg.fields : field.name => field.type... if !can(regex("^(boolean|int|long|float|double|date|time|timestamp|timestamptz|string|uuid|binary|decimal\\( *[0-9]+ *, *[0-9]+ *\\)|fixed\\[ *[0-9]+ *\\])$", field.type)) })}. Allowed: an Iceberg primitive type in lowercase: boolean, int, long, float, double, decimal(P,S), date, time, timestamp, timestamptz, string, uuid, fixed[L], binary."
  }

  validation {
    condition     = length(distinct([for field in var.iceberg.fields : field.name])) == length(var.iceberg.fields)
    error_message = "iceberg.fields repeats a field name: ${jsonencode([for field in var.iceberg.fields : field.name])}. Allowed: each column name once."
  }
}

variable "table_policy" {
  description = "Table policy, off by default. create = true writes an authoritative policy on this table from readers and writers (maps of key to IAM role ARN) and statements (extra statements keyed by Sid: effect Allow or Deny, default Allow; actions, s3tables: actions only, no * or s3tables:*; principals, list of {type AWS or Service, identifiers}, no *; conditions, list of {test, variable, values}). Every statement's resource is the table ARN. Keys Readers and Writers are reserved."
  type = object({
    create  = optional(bool, false)
    readers = optional(map(string), {})
    writers = optional(map(string), {})
    statements = optional(map(object({
      effect  = optional(string, "Allow")
      actions = list(string)
      principals = list(object({
        type        = string
        identifiers = list(string)
      }))
      conditions = optional(list(object({
        test     = string
        variable = string
        values   = list(string)
      })), [])
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.table_policy.create || (length(var.table_policy.readers) == 0 && length(var.table_policy.writers) == 0 && length(var.table_policy.statements) == 0)
    error_message = "table_policy.create is false but readers (${length(var.table_policy.readers)}), writers (${length(var.table_policy.writers)}) or statements (${length(var.table_policy.statements)}) are set. Allowed: set create = true to write the policy, or leave all three empty."
  }

  validation {
    condition     = !var.table_policy.create || length(var.table_policy.readers) + length(var.table_policy.writers) + length(var.table_policy.statements) > 0
    error_message = "table_policy.create is true but readers, writers and statements are all empty. Allowed: at least one reader, writer or statement, or create = false."
  }

  validation {
    condition     = alltrue([for arn in concat(values(var.table_policy.readers), values(var.table_policy.writers)) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])
    error_message = "table_policy readers or writers ${jsonencode(merge({ for key, arn in var.table_policy.readers : "readers.${key}" => arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn)) }, { for key, arn in var.table_policy.writers : "writers.${key}" => arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn)) }))} are not IAM role ARNs. Allowed: ^arn:aws[a-z-]*:iam::<12-digit account>:role/<path and name>$."
  }

  validation {
    condition     = alltrue([for key in keys(var.table_policy.statements) : can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key)) && !contains(["Readers", "Writers"], key)])
    error_message = "table_policy.statements keys ${jsonencode([for key in keys(var.table_policy.statements) : key if !can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key)) || contains(["Readers", "Writers"], key)])} are invalid. Allowed: ^[A-Za-z][A-Za-z0-9]{0,63}$ (the key is the statement Sid), except the reserved Readers and Writers."
  }

  validation {
    condition     = alltrue([for statement in values(var.table_policy.statements) : contains(["Allow", "Deny"], statement.effect)])
    error_message = "table_policy.statements with an invalid effect: ${jsonencode({ for key, statement in var.table_policy.statements : key => statement.effect if !contains(["Allow", "Deny"], statement.effect) })}. Allowed: Allow or Deny."
  }

  validation {
    condition     = alltrue([for statement in values(var.table_policy.statements) : length(statement.actions) >= 1 && alltrue([for action in statement.actions : can(regex("^s3tables:[A-Za-z*]+$", action)) && lower(action) != "s3tables:*"])])
    error_message = "table_policy.statements ${jsonencode([for key, statement in var.table_policy.statements : key if !(length(statement.actions) >= 1 && alltrue([for action in statement.actions : can(regex("^s3tables:[A-Za-z*]+$", action)) && lower(action) != "s3tables:*"]))])} have no actions, a non-s3tables action, or a * or s3tables:* action. Allowed: at least one named s3tables: action."
  }

  validation {
    condition     = alltrue([for statement in values(var.table_policy.statements) : length(statement.principals) >= 1 && alltrue([for principal in statement.principals : contains(["AWS", "Service"], principal.type) && length(principal.identifiers) >= 1 && !contains(principal.identifiers, "*")])])
    error_message = "table_policy.statements ${jsonencode([for key, statement in var.table_policy.statements : key if !(length(statement.principals) >= 1 && alltrue([for principal in statement.principals : contains(["AWS", "Service"], principal.type) && length(principal.identifiers) >= 1 && !contains(principal.identifiers, "*")]))])} have no principals, a principal type other than AWS or Service, an empty identifier list, or a * principal. Allowed: named AWS or Service principals; S3 Tables does not support public access."
  }

  validation {
    condition     = alltrue([for statement in values(var.table_policy.statements) : length(statement.conditions) == length(distinct([for condition in statement.conditions : "${condition.test} ${condition.variable}"]))])
    error_message = "table_policy.statements ${jsonencode([for key, statement in var.table_policy.statements : key if length(statement.conditions) != length(distinct([for condition in statement.conditions : "${condition.test} ${condition.variable}"]))])} repeat a condition test and variable pair. Allowed: each pair once per statement; list every value in its values."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. The only key is putrows_commit_blocked (default threshold 1)."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", coalesce(var.alarms.sns_topic_arn, "null")))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN matching ^arn:aws[a-z-]*:sns:<region>:<12-digit account>:<topic>(.fifo)?$."
  }

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(["putrows_commit_blocked"], key)])
    error_message = "alarms.disabled has unknown keys ${jsonencode([for key in var.alarms.disabled : key if !contains(["putrows_commit_blocked"], key)])}. Allowed: putrows_commit_blocked."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(["putrows_commit_blocked"], key)])
    error_message = "alarms.thresholds has unknown keys ${jsonencode([for key in keys(var.alarms.thresholds) : key if !contains(["putrows_commit_blocked"], key)])}. Allowed: putrows_commit_blocked."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : threshold > 0])
    error_message = "alarms.thresholds ${jsonencode({ for key, threshold in var.alarms.thresholds : key => threshold if threshold <= 0 })} are not positive. Allowed: a threshold greater than 0."
  }
}
