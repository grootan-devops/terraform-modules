variable "application" {
  description = "First part of the name <application>-<environment>-<name>, which is the name of the table bucket. Lowercase letters, digits and -. A change replaces the bucket and deletes its namespaces and tables."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces the bucket and deletes its namespaces and tables."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the bucket and deletes its namespaces and tables."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = var.existing_table_bucket != null || length(var.application) + length(var.environment) + length(var.name) + 2 <= 63
    error_message = "The bucket name <application>-<environment>-<name> must be at most 63 characters. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }

  validation {
    condition     = var.existing_table_bucket != null || (!can(regex("^(xn--|sthree-|amzn-s3-demo-|aws)", "${var.application}-")) && !can(regex("(-s3alias|--ol-s3|--x-s3|--table-s3)$", var.name)))
    error_message = "The bucket name <application>-<environment>-<name> must not start with xn--, sthree-, amzn-s3-demo- or aws, or end with -s3alias, --ol-s3, --x-s3 or --table-s3, which AWS reserves."
  }
}

variable "tags" {
  description = "Additional tags of the table bucket, the tables, the role, the alarms and the alert rules. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "existing_table_bucket" {
  description = "Set it when another call owns the table bucket: { arn }. This call then creates only its namespaces and tables, with their table policies and table replication. The bucket must be in the same account and Region. Changing the ARN replaces them."
  type = object({
    arn = string
  })
  default = null

  validation {
    condition     = var.existing_table_bucket == null ? true : can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9-]{3,63}$", var.existing_table_bucket.arn))
    error_message = "existing_table_bucket.arn must be the ARN of a table bucket, arn:aws:s3tables:<region>:<account>:bucket/<name>."
  }
}

variable "encryption" {
  description = "Default encryption of the table bucket: customer_key uses kms_key_arn, aws_key uses the key of S3 (SSE-S3). A change applies to new tables only. With existing_table_bucket it says how that bucket is encrypted, and only the reader and writer policies use it."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "Full ARN of the customer managed KMS key of the table bucket. Required while encryption is customer_key. Same account and Region. Its policy must allow the S3 Tables maintenance service; see the README. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. S3 Tables takes no key ID or alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "force_destroy" {
  description = "false: AWS refuses to delete a bucket that still has namespaces or tables that this call does not manage. It does NOT protect the tables in tables: Terraform deletes those first. true: destroying the bucket deletes every namespace and table in it, also those of engines. Apply true before you destroy."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.force_destroy || var.existing_table_bucket == null
    error_message = "force_destroy is a setting of the table bucket. Set it in the call that owns the bucket, not with existing_table_bucket."
  }
}

variable "unreferenced_file_removal" {
  description = "Maintenance of the table bucket that deletes files that no table uses. null is the AWS default: enabled, a file is marked after 3 days and deleted for good 10 days later."
  type = object({
    enabled           = optional(bool, true)
    unreferenced_days = optional(number, 3)
    noncurrent_days   = optional(number, 10)
  })
  default = null

  validation {
    condition     = var.unreferenced_file_removal == null || var.existing_table_bucket == null
    error_message = "unreferenced_file_removal is a setting of the table bucket. Set it in the call that owns the bucket, not with existing_table_bucket."
  }

  validation {
    condition     = var.unreferenced_file_removal == null ? true : alltrue([for days in [var.unreferenced_file_removal.unreferenced_days, var.unreferenced_file_removal.noncurrent_days] : try(days >= 1 && floor(days) == days, false)])
    error_message = "unreferenced_file_removal.unreferenced_days and noncurrent_days must be whole numbers of at least 1."
  }
}

variable "namespaces" {
  description = "Namespaces by your own key: { name }, and name defaults to the key. Changing a name replaces the namespace, which AWS refuses while it has tables."
  type = map(object({
    name = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.namespaces) : can(regex("^[a-z0-9][a-z0-9_-]*$", key))])
    error_message = "namespaces keys must be lowercase letters, digits, _ and -. Invalid keys: ${join(", ", [for key in keys(var.namespaces) : key if !can(regex("^[a-z0-9][a-z0-9_-]*$", key))])}."
  }

  validation {
    condition     = alltrue([for namespace in values(var.namespaces) : namespace != null])
    error_message = "namespaces entries must not be null; use {} or remove the key. Null keys: ${join(", ", [for key, namespace in var.namespaces : key if namespace == null])}."
  }

  validation {
    condition     = alltrue([for key, namespace in var.namespaces : namespace == null || try(can(regex("^[a-z0-9]([a-z0-9_]{0,253}[a-z0-9])?$", namespace.name == null ? key : namespace.name)) && !startswith(namespace.name == null ? key : namespace.name, "aws"), false)])
    error_message = "A namespace name (name, or the key) has 1 to 255 lowercase letters, digits and _, starts and ends with a letter or digit, and does not start with aws. Invalid keys: ${join(", ", [for key, namespace in var.namespaces : key if !(namespace == null || try(can(regex("^[a-z0-9]([a-z0-9_]{0,253}[a-z0-9])?$", namespace.name == null ? key : namespace.name)) && !startswith(namespace.name == null ? key : namespace.name, "aws"), false))])}."
  }

  validation {
    condition     = length(distinct([for key, namespace in var.namespaces : try(coalesce(namespace.name, key), key)])) == length(var.namespaces)
    error_message = "namespaces has the same name twice."
  }
}

variable "tables" {
  description = "Tables by your own key. A renamed or removed key DELETES the table and all its data. Fields: namespace (key of namespaces), name (default: the key; a change renames the table), schema (list of { name, type, required }, used only when the table is created), properties (used only at creation), encryption with kms_key_arn to differ from the bucket (a change REPLACES the table), compaction, snapshot_management, putrows (a producer writes with PutRows; gives the table an alarm), replicate_to (labels of replication.destinations for this table), policy_statements (its table policy, for other accounts) and tags."
  type = map(object({
    namespace = string
    name      = optional(string, null)
    schema = optional(list(object({
      name     = string
      type     = string
      required = optional(bool, false)
    })), null)
    properties  = optional(map(string), {})
    encryption  = optional(string, null)
    kms_key_arn = optional(string, null)
    compaction = optional(object({
      enabled             = optional(bool, true)
      target_file_size_mb = optional(number, 512)
    }), {})
    snapshot_management = optional(object({
      enabled                = optional(bool, true)
      min_snapshots_to_keep  = optional(number, 1)
      max_snapshot_age_hours = optional(number, 120)
    }), {})
    putrows      = optional(bool, false)
    replicate_to = optional(set(string), null)
    policy_statements = optional(map(object({
      principals = list(string)
      actions    = list(string)
      conditions = optional(list(object({
        test     = string
        variable = string
        values   = list(string)
      })), [])
    })), {})
    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.tables) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "tables keys must start with a lowercase letter and have at most 64 lowercase letters, digits, _ and -. Invalid keys: ${join(", ", [for key in keys(var.tables) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table != null])
    error_message = "tables entries must not be null. Removing a key deletes the table and its data. Null keys: ${join(", ", [for key, table in var.tables : key if table == null])}."
  }

  validation {
    condition     = alltrue([for key, table in var.tables : table == null || try(can(regex("^[a-z0-9]([a-z0-9_]{0,253}[a-z0-9])?$", table.name == null ? key : table.name)), false)])
    error_message = "A table name (name, or the key) has 1 to 255 lowercase letters, digits and _, and starts and ends with a letter or digit. Set name when the key has a -. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(can(regex("^[a-z0-9]([a-z0-9_]{0,253}[a-z0-9])?$", table.name == null ? key : table.name)), false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(contains(keys(var.namespaces), table.namespace) || (var.existing_table_bucket != null && can(regex("^[a-z0-9]([a-z0-9_]{0,253}[a-z0-9])?$", table.namespace)) && !startswith(table.namespace, "aws")), false)])
    error_message = "tables[*].namespace must be a key of namespaces. With existing_table_bucket it can also be the name of a namespace that exists. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(contains(keys(var.namespaces), table.namespace) || (var.existing_table_bucket != null && can(regex("^[a-z0-9]([a-z0-9_]{0,253}[a-z0-9])?$", table.namespace)) && !startswith(table.namespace, "aws")), false))])}."
  }

  validation {
    condition     = length(distinct([for key, table in var.tables : try("${try(coalesce(var.namespaces[table.namespace].name, table.namespace), table.namespace)}.${table.name == null ? key : table.name}", key)])) == length(var.tables)
    error_message = "tables has the same table name twice in one namespace."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(table.schema == null ? true : length(table.schema) > 0 && length(distinct([for field in table.schema : field.name])) == length(table.schema) && alltrue([for field in table.schema : length(field.name) > 0 && field.name == lower(field.name)]), false)])
    error_message = "tables[*].schema needs at least one field, and field names that are lowercase and unique. Glue and Athena do not show a table with capital letters. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(table.schema == null ? true : length(table.schema) > 0 && length(distinct([for field in table.schema : field.name])) == length(table.schema) && alltrue([for field in table.schema : length(field.name) > 0 && field.name == lower(field.name)]), false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(table.schema == null ? true : alltrue([for field in table.schema : can(regex("^(boolean|int|long|float|double|date|time|timestamp|timestamptz|string|uuid|binary|decimal\\([0-9]+, ?[0-9]+\\)|fixed\\([0-9]+\\))$", field.type))]), false)])
    error_message = "tables[*].schema[*].type must be an Iceberg primitive type: boolean, int, long, float, double, decimal(p,s), date, time, timestamp, timestamptz, string, uuid, fixed(n) or binary. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(table.schema == null ? true : alltrue([for field in table.schema : can(regex("^(boolean|int|long|float|double|date|time|timestamp|timestamptz|string|uuid|binary|decimal\\([0-9]+, ?[0-9]+\\)|fixed\\([0-9]+\\))$", field.type))]), false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(length(table.properties) == 0 || table.schema != null, false)])
    error_message = "tables[*].properties need a schema: Terraform sends them only together. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(length(table.properties) == 0 || table.schema != null, false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(!contains(keys(table.properties), "history.expire.max-snapshot-age-ms") && !contains(keys(table.properties), "history.expire.min-snapshots-to-keep") && lower(lookup(table.properties, "gc.enabled", "true")) != "false", false)])
    error_message = "tables[*].properties must not set history.expire.max-snapshot-age-ms, history.expire.min-snapshots-to-keep or gc.enabled = false: AWS then stops the maintenance of the table. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(!contains(keys(table.properties), "history.expire.max-snapshot-age-ms") && !contains(keys(table.properties), "history.expire.min-snapshots-to-keep") && lower(lookup(table.properties, "gc.enabled", "true")) != "false", false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(!table.compaction.enabled || !contains(["brotli", "lz4"], lower(lookup(table.properties, "write.parquet.compression-codec", "zstd"))), false)])
    error_message = "tables[*].properties: AWS cannot compact files with the write.parquet.compression-codec lz4 or brotli. Take zstd, snappy or gzip, or set compaction = { enabled = false }. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(!table.compaction.enabled || !contains(["brotli", "lz4"], lower(lookup(table.properties, "write.parquet.compression-codec", "zstd"))), false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(table.encryption == null || contains(["customer_key", "aws_key"], table.encryption), false)])
    error_message = "tables[*].encryption must be customer_key, aws_key or left out, which uses the encryption of the bucket. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(table.encryption == null || contains(["customer_key", "aws_key"], table.encryption), false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(table.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", table.kms_key_arn)), false)])
    error_message = "tables[*].kms_key_arn must be a KMS key ARN. S3 Tables takes no key ID or alias. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(table.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", table.kms_key_arn)), false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try((table.encryption == "customer_key") == (table.kms_key_arn != null), table.encryption == null && table.kms_key_arn == null)])
    error_message = "tables[*].kms_key_arn is needed exactly when the encryption of the table is customer_key. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try((table.encryption == "customer_key") == (table.kms_key_arn != null), table.encryption == null && table.kms_key_arn == null))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(table.compaction.target_file_size_mb >= 64 && table.compaction.target_file_size_mb <= 512 && floor(table.compaction.target_file_size_mb) == table.compaction.target_file_size_mb, false)])
    error_message = "tables[*].compaction.target_file_size_mb must be a whole number from 64 to 512. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(table.compaction.target_file_size_mb >= 64 && table.compaction.target_file_size_mb <= 512 && floor(table.compaction.target_file_size_mb) == table.compaction.target_file_size_mb, false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(alltrue([for number in [table.snapshot_management.min_snapshots_to_keep, table.snapshot_management.max_snapshot_age_hours] : number >= 1 && floor(number) == number]), false)])
    error_message = "tables[*].snapshot_management numbers must be whole numbers of at least 1. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(alltrue([for number in [table.snapshot_management.min_snapshots_to_keep, table.snapshot_management.max_snapshot_age_hours] : number >= 1 && floor(number) == number]), false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(!table.putrows || table.schema != null, false)])
    error_message = "tables[*].putrows needs a schema: PutRows refuses a table without one. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(!table.putrows || table.schema != null, false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(alltrue([for sid, statement in table.policy_statements : can(regex("^[A-Za-z0-9]{1,100}$", sid))]), false)])
    error_message = "tables[*].policy_statements keys are Sids: 1 to 100 letters and digits. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(alltrue([for sid, statement in table.policy_statements : can(regex("^[A-Za-z0-9]{1,100}$", sid))]), false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(alltrue([for statement in values(table.policy_statements) : length(statement.principals) > 0 && alltrue([for principal in statement.principals : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", principal))])]), false)])
    error_message = "tables[*].policy_statements[*].principals needs at least one IAM ARN of an account (:root), role or user. * is not accepted. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(alltrue([for statement in values(table.policy_statements) : length(statement.principals) > 0 && alltrue([for principal in statement.principals : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", principal))])]), false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(alltrue([for statement in values(table.policy_statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex("^s3tables:[A-Za-z]+$", action))])]), false)])
    error_message = "tables[*].policy_statements[*].actions needs named s3tables actions, such as s3tables:GetTableData, without *. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(alltrue([for statement in values(table.policy_statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex("^s3tables:[A-Za-z]+$", action))])]), false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(alltrue([for statement in values(table.policy_statements) : alltrue([for condition in statement.conditions : length(condition.test) > 0 && length(condition.variable) > 0 && length(condition.values) > 0])]), false)])
    error_message = "tables[*].policy_statements[*].conditions need test, variable and at least one value. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(alltrue([for statement in values(table.policy_statements) : alltrue([for condition in statement.conditions : length(condition.test) > 0 && length(condition.variable) > 0 && length(condition.values) > 0])]), false))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : table == null || try(length(merge(var.tags, table.tags)) <= 46 && alltrue([for key, value in table.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && !startswith(lower(key), "aws:") && length(value) <= 256]), false)])
    error_message = "tables[*].tags follow the rules of tags, and tags and tables[*].tags together have at most 46 entries. Invalid keys: ${join(", ", [for key, table in var.tables : key if !(table == null || try(length(merge(var.tags, table.tags)) <= 46 && alltrue([for key, value in table.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && !startswith(lower(key), "aws:") && length(value) <= 256]), false))])}."
  }
}

variable "policy_statements" {
  description = "Access for other accounts, as Allow statements of the table bucket policy, keyed by Sid. Each covers the bucket and every table in it. principals are IAM ARNs, never *. actions are s3tables actions without wildcards. The other account also needs its own IAM policy, and with customer_key the key must allow it."
  type = map(object({
    principals = list(string)
    actions    = list(string)
    conditions = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.policy_statements) == 0 || var.existing_table_bucket == null
    error_message = "policy_statements is the policy of the table bucket. Set it in the call that owns the bucket, or use tables[*].policy_statements."
  }

  validation {
    condition     = alltrue([for sid in keys(var.policy_statements) : can(regex("^[A-Za-z0-9]{1,100}$", sid)) && !startswith(sid, "Replication")])
    error_message = "policy_statements keys are Sids: 1 to 100 letters and digits, not starting with Replication. Invalid keys: ${join(", ", [for sid in keys(var.policy_statements) : sid if !(can(regex("^[A-Za-z0-9]{1,100}$", sid)) && !startswith(sid, "Replication"))])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : statement == null || try(length(statement.principals) > 0 && alltrue([for principal in statement.principals : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", principal))]), false)])
    error_message = "policy_statements[*].principals needs at least one IAM ARN of an account (:root), role or user. * is not accepted. Invalid keys: ${join(", ", [for key, statement in var.policy_statements : key if !(statement == null || try(length(statement.principals) > 0 && alltrue([for principal in statement.principals : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", principal))]), false))])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : statement == null || try(length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex("^s3tables:[A-Za-z]+$", action))]), false)])
    error_message = "policy_statements[*].actions needs named s3tables actions, such as s3tables:GetTableData, without *. Invalid keys: ${join(", ", [for key, statement in var.policy_statements : key if !(statement == null || try(length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex("^s3tables:[A-Za-z]+$", action))]), false))])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : statement == null || try(alltrue([for condition in statement.conditions : length(condition.test) > 0 && length(condition.variable) > 0 && length(condition.values) > 0]), false)])
    error_message = "policy_statements[*].conditions need test, variable and at least one value. Invalid keys: ${join(", ", [for key, statement in var.policy_statements : key if !(statement == null || try(alltrue([for condition in statement.conditions : length(condition.test) > 0 && length(condition.variable) > 0 && length(condition.values) > 0]), false))])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : statement != null])
    error_message = "policy_statements entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, statement in var.policy_statements : key if statement == null])}."
  }
}

variable "replication_sources" {
  description = "Set it on a target bucket whose source is in another account: label to { role_arn }, the replication role of the source (output replication_role_arn). The bucket policy then lets that role write the replicas. The role does not have to exist yet. In the same account it is not needed."
  type = map(object({
    role_arn = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.replication_sources) == 0 || var.existing_table_bucket == null
    error_message = "replication_sources is part of the policy of the table bucket. Set it in the call that owns the bucket."
  }

  validation {
    condition     = alltrue([for label in keys(var.replication_sources) : can(regex("^[A-Za-z0-9]{1,64}$", label))])
    error_message = "replication_sources keys must be 1 to 64 letters and digits. Invalid keys: ${join(", ", [for label in keys(var.replication_sources) : label if !can(regex("^[A-Za-z0-9]{1,64}$", label))])}."
  }

  validation {
    condition     = alltrue([for source in values(var.replication_sources) : source == null || try(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", source.role_arn)), false)])
    error_message = "replication_sources[*].role_arn must be the ARN of an IAM role. Invalid keys: ${join(", ", [for key, source in var.replication_sources : key if !(source == null || try(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", source.role_arn)), false))])}."
  }

  validation {
    condition     = alltrue([for source in values(var.replication_sources) : source != null])
    error_message = "replication_sources entries must not be null; remove the key instead."
  }
}

variable "replication" {
  description = "Copy tables to other table buckets, off by default. destinations by your own label: table_bucket_arn, kms_key_arn (the key of the target bucket, so that the role may use it) and all_tables (true replicates every table of the bucket, also those of engines). tables[*].replicate_to replicates one table and replaces all_tables for it. role = { arn } brings your own role; managed_policy_arns and permissions_boundary_arn extend the role of the module."
  type = object({
    destinations = map(object({
      table_bucket_arn = string
      kms_key_arn      = optional(string, null)
      all_tables       = optional(bool, false)
    }))
    role = optional(object({
      arn = string
    }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default = null

  validation {
    condition     = var.replication == null ? true : length(var.replication.destinations) > 0
    error_message = "replication.destinations needs at least one entry. Leave replication out to replicate nothing."
  }

  validation {
    condition     = var.replication == null ? true : alltrue([for label in keys(var.replication.destinations) : can(regex("^[a-z][a-z0-9_-]*$", label))])
    error_message = "replication.destinations keys must start with a lowercase letter and have only lowercase letters, digits, _ and -."
  }

  validation {
    condition     = var.replication == null ? true : alltrue([for destination in values(var.replication.destinations) : try(can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9-]{3,63}$", destination.table_bucket_arn)), false)])
    error_message = "replication.destinations[*].table_bucket_arn must be the ARN of a table bucket."
  }

  validation {
    condition     = var.replication == null ? true : alltrue([for destination in values(var.replication.destinations) : try(destination.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", destination.kms_key_arn)), false)])
    error_message = "replication.destinations[*].kms_key_arn must be a KMS key ARN."
  }

  validation {
    condition     = var.existing_table_bucket == null || var.replication == null ? true : alltrue([for destination in values(var.replication.destinations) : !destination.all_tables])
    error_message = "replication.destinations[*].all_tables replicates the whole bucket. Set it in the call that owns the bucket; with existing_table_bucket use tables[*].replicate_to."
  }

  validation {
    condition     = var.replication == null ? true : length([for destination in values(var.replication.destinations) : destination if destination.all_tables]) <= 5
    error_message = "S3 Tables replicates to at most 5 destinations: too many replication.destinations have all_tables."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : try(table.replicate_to == null ? true : length(table.replicate_to) >= 1 && length(table.replicate_to) <= 5 && var.replication != null && alltrue([for label in table.replicate_to : contains(keys(var.replication.destinations), label)]), table == null)])
    error_message = "tables[*].replicate_to takes 1 to 5 keys of replication.destinations."
  }

  validation {
    condition     = var.replication == null ? true : alltrue([for label, destination in var.replication.destinations : destination.all_tables || anytrue([for table in values(var.tables) : try(contains(table.replicate_to, label), false)])])
    error_message = "Every entry of replication.destinations needs all_tables = true or a table that names it in replicate_to."
  }

  validation {
    condition     = try(var.replication.role, null) == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.replication.role.arn))
    error_message = "replication.role.arn must be the ARN of an IAM role."
  }

  validation {
    condition     = try(var.replication.role, null) == null ? true : length(var.replication.managed_policy_arns) == 0 && var.replication.permissions_boundary_arn == null
    error_message = "replication.managed_policy_arns and permissions_boundary_arn belong to the role of the module. Leave them out with replication.role."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. One alarm <table>_commit_blocked for each table with putrows = true: S3 Tables accepted rows that it cannot commit. disabled skips single keys; thresholds changes the default of 1."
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
    condition     = alltrue([for key in var.alarms.disabled : contains(local.alarm_keys, key)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for key in var.alarms.disabled : key if !contains(local.alarm_keys, key)])}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(local.alarm_keys, key)])
    error_message = "alarms.thresholds has unknown keys: ${join(", ", [for key in keys(var.alarms.thresholds) : key if !contains(local.alarm_keys, key)])}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : try(value > 0, false)])
    error_message = "alarms.thresholds must be above 0."
  }
}

variable "alerts" {
  description = "Messages about changes of the table bucket, by label, to an SNS topic, off by default. events are S3 Tables API names; the default covers deletes, renames, policy, encryption and maintenance changes. enabled = false pauses it. A CloudTrail trail must exist. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events = optional(set(string), [
      "DeleteNamespace",
      "DeleteTable",
      "DeleteTableBucket",
      "DeleteTableBucketEncryption",
      "DeleteTableBucketPolicy",
      "DeleteTablePolicy",
      "PutTableBucketEncryption",
      "PutTableBucketMaintenanceConfiguration",
      "PutTableBucketPolicy",
      "PutTableMaintenanceConfiguration",
      "PutTablePolicy",
      "RenameTable",
    ])
    enabled = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.alerts) == 0 || var.existing_table_bucket == null
    error_message = "alerts cover the whole table bucket. Set them in the call that owns the bucket."
  }

  validation {
    condition     = alltrue([for key in keys(var.alerts) : can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-s3tables-${key}") <= 64])
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-s3tables-<key> must be at most 64 characters. Invalid keys: ${join(", ", [for key in keys(var.alerts) : key if !(can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-s3tables-${key}") <= 64)])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : alert == null || try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, alert in var.alerts : key if !(alert == null || try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false))])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : alert == null || try(length(alert.events) > 0 && alltrue([for event in alert.events : can(regex("^[A-Z][A-Za-z]+$", event))]), false)])
    error_message = "alerts[*].events needs at least one API event name, such as DeleteTable. Invalid keys: ${join(", ", [for key, alert in var.alerts : key if !(alert == null || try(length(alert.events) > 0 && alltrue([for event in alert.events : can(regex("^[A-Z][A-Za-z]+$", event))]), false))])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : alert != null])
    error_message = "alerts entries must not be null; remove the key instead."
  }
}
