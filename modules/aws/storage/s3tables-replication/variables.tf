variable "application" {
  description = "Application name. Part of the replication role name <application>-<environment>-<name>-replication and the Application tag. Lowercase letters, digits and hyphens; starts and ends with a letter or digit."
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
  description = "Replication name part, usually the source table bucket's name part. The role is <application>-<environment>-<name>-replication (above 64 characters the role module truncates it with a hash) and the alarms are <application>-<environment>-<name>-<key>. Lowercase letters, digits and hyphens."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.name))
    error_message = "name is \"${var.name}\". Allowed: lowercase letters, digits and hyphens, starting and ending with a letter or digit."
  }
}

variable "tags" {
  description = "Caller tags passed to the replication role and the alarms, under their mandatory tags. At most 46; keys must not start with aws: and must not be a case variant of Application, Environment, Name or ManagedBy. The replication configurations themselves take no tags."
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
  description = "ARN of the source table bucket's customer managed KMS key (the storage/s3tables kms_key_arn output). Required. The replication role gets kms:Decrypt and kms:GenerateDataKey on it to read source tables. S3 Tables takes a key ARN only, so key IDs and aliases are rejected. The key must be in the source bucket's account and Region."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key id>). Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "source_table_bucket_arn" {
  description = "ARN of the source table bucket (the storage/s3tables arn output). It must be in the caller's account and Region. Changing it replaces the bucket replication configuration."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.source_table_bucket_arn))
    error_message = "source_table_bucket_arn is \"${var.source_table_bucket_arn}\". Allowed: a table bucket ARN matching ^arn:aws[a-z-]*:s3tables:<region>:<12-digit account>:bucket/<name>$."
  }
}

variable "destinations" {
  description = "Destination table buckets keyed by a stable name (a letter, then letters or digits, at most 64; it becomes part of a policy Sid). Each has table_bucket_arn (any account or Region, not the source) and kms_key_arn (the destination bucket's key, in the destination bucket's Region). The role gets kms:Encrypt, kms:Decrypt and kms:GenerateDataKey on each key. Every destination must be used by bucket_replication or table_replications."
  type = map(object({
    table_bucket_arn = string
    kms_key_arn      = string
  }))
  nullable = false

  validation {
    condition     = length(var.destinations) >= 1
    error_message = "destinations is empty. Allowed: at least one destination table bucket."
  }

  validation {
    condition     = alltrue([for key in keys(var.destinations) : can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])
    error_message = "destinations keys ${jsonencode([for key in keys(var.destinations) : key if !can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])} are invalid. Allowed: ^[A-Za-z][A-Za-z0-9]{0,63}$ (the key becomes part of a policy Sid)."
  }

  validation {
    condition     = alltrue([for destination in values(var.destinations) : can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", destination.table_bucket_arn))])
    error_message = "destinations ${jsonencode([for key, destination in var.destinations : key if !can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", destination.table_bucket_arn))])} have a table_bucket_arn that is not a table bucket ARN. Allowed: ^arn:aws[a-z-]*:s3tables:<region>:<12-digit account>:bucket/<name>$."
  }

  validation {
    condition     = alltrue([for destination in values(var.destinations) : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", destination.kms_key_arn))])
    error_message = "destinations ${jsonencode([for key, destination in var.destinations : key if !can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", destination.kms_key_arn))])} have a kms_key_arn that is not a KMS key ARN. Allowed: arn:<partition>:kms:<region>:<account>:key/<key id>; key IDs and aliases are not accepted."
  }

  validation {
    condition     = alltrue([for destination in values(var.destinations) : !can(regex("^arn:aws[a-z-]*:s3tables:", destination.table_bucket_arn)) || !can(regex("^arn:aws[a-z-]*:kms:", destination.kms_key_arn)) || try(split(":", destination.kms_key_arn)[3] == split(":", destination.table_bucket_arn)[3], false)])
    error_message = "destinations ${jsonencode([for key, destination in var.destinations : key if can(regex("^arn:aws[a-z-]*:s3tables:", destination.table_bucket_arn)) && can(regex("^arn:aws[a-z-]*:kms:", destination.kms_key_arn)) && !try(split(":", destination.kms_key_arn)[3] == split(":", destination.table_bucket_arn)[3], false)])} have a kms_key_arn in a different Region from their table_bucket_arn. Allowed: a key in the destination bucket's Region (S3 Tables replication guidance)."
  }

  validation {
    condition     = length(distinct([for destination in values(var.destinations) : destination.table_bucket_arn])) == length(var.destinations)
    error_message = "destinations repeat a table_bucket_arn: ${jsonencode([for destination in values(var.destinations) : destination.table_bucket_arn])}. Allowed: each destination table bucket once."
  }

  validation {
    condition     = !contains([for destination in values(var.destinations) : destination.table_bucket_arn], var.source_table_bucket_arn)
    error_message = "destinations ${jsonencode([for key, destination in var.destinations : key if destination.table_bucket_arn == var.source_table_bucket_arn])} name the source table bucket ${var.source_table_bucket_arn}. Allowed: destination table buckets other than the source."
  }
}

variable "bucket_replication" {
  description = "Bucket-level replication of every table in the source bucket, off by default. create = true writes one rule to destinations, a set of 1 to 5 keys of var.destinations. A table_replications entry overrides it for that table."
  type = object({
    create       = optional(bool, false)
    destinations = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.bucket_replication.create == (length(var.bucket_replication.destinations) > 0)
    error_message = "bucket_replication.create is ${var.bucket_replication.create} and bucket_replication.destinations has ${length(var.bucket_replication.destinations)} entries. Allowed: create = true with 1 to 5 destinations, or create = false with none."
  }

  validation {
    condition     = length(var.bucket_replication.destinations) <= 5
    error_message = "bucket_replication.destinations has ${length(var.bucket_replication.destinations)} entries. Allowed: at most 5 destination table buckets per rule."
  }

  validation {
    condition     = alltrue([for key in var.bucket_replication.destinations : contains(keys(var.destinations), key)])
    error_message = "bucket_replication.destinations ${jsonencode([for key in var.bucket_replication.destinations : key if !contains(keys(var.destinations), key)])} are not keys of destinations. Allowed: ${jsonencode(keys(var.destinations))}."
  }
}

variable "table_replications" {
  description = "Table-level replication keyed by a stable name (^[a-z][a-z0-9_]{0,63}$). Each has table_arn (a table in the source bucket, the storage/s3tables-table arn output) and destinations (1 to 5 keys of var.destinations). Overrides bucket_replication for that table. At least one of bucket_replication and table_replications must be set, and every destination must be used."
  type = map(object({
    table_arn    = string
    destinations = set(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.table_replications) : can(regex("^[a-z][a-z0-9_]{0,63}$", key))])
    error_message = "table_replications keys ${jsonencode([for key in keys(var.table_replications) : key if !can(regex("^[a-z][a-z0-9_]{0,63}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,63}$."
  }

  validation {
    condition     = alltrue([for replication in values(var.table_replications) : startswith(replication.table_arn, "${var.source_table_bucket_arn}/table/") && can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9][a-z0-9-]{1,61}[a-z0-9]/table/[A-Za-z0-9-]+$", replication.table_arn))])
    error_message = "table_replications ${jsonencode([for key, replication in var.table_replications : key if !(startswith(replication.table_arn, "${var.source_table_bucket_arn}/table/") && can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9][a-z0-9-]{1,61}[a-z0-9]/table/[A-Za-z0-9-]+$", replication.table_arn)))])} have a table_arn that is not a table in the source bucket. Allowed: ${var.source_table_bucket_arn}/table/<table id>."
  }

  validation {
    condition     = length(distinct([for replication in values(var.table_replications) : replication.table_arn])) == length(var.table_replications)
    error_message = "table_replications repeat a table_arn: ${jsonencode([for replication in values(var.table_replications) : replication.table_arn])}. Allowed: one replication configuration per table."
  }

  validation {
    condition     = alltrue([for replication in values(var.table_replications) : length(replication.destinations) >= 1 && length(replication.destinations) <= 5])
    error_message = "table_replications ${jsonencode({ for key, replication in var.table_replications : key => length(replication.destinations) if length(replication.destinations) < 1 || length(replication.destinations) > 5 })} have an invalid number of destinations. Allowed: 1 to 5 per table."
  }

  validation {
    condition     = alltrue(flatten([for replication in values(var.table_replications) : [for key in replication.destinations : contains(keys(var.destinations), key)]]))
    error_message = "table_replications name destinations that are not keys of destinations: ${jsonencode(distinct(flatten([for replication in values(var.table_replications) : [for key in replication.destinations : key if !contains(keys(var.destinations), key)]])))}. Allowed: ${jsonencode(keys(var.destinations))}."
  }

  validation {
    condition     = var.bucket_replication.create || length(var.table_replications) > 0
    error_message = "bucket_replication.create is false and table_replications is empty, so nothing is replicated. Allowed: set bucket_replication or at least one table_replications entry."
  }

  validation {
    condition     = !(var.bucket_replication.create || length(var.table_replications) > 0) || alltrue([for key in keys(var.destinations) : contains(concat(tolist(var.bucket_replication.destinations), flatten([for replication in values(var.table_replications) : tolist(replication.destinations)])), key)])
    error_message = "destinations ${jsonencode([for key in keys(var.destinations) : key if !contains(concat(tolist(var.bucket_replication.destinations), flatten([for replication in values(var.table_replications) : tolist(replication.destinations)])), key)])} are not used by bucket_replication or table_replications. Allowed: only destinations that a rule uses, so the role gets no unused access."
  }
}

variable "role" {
  description = "Replication role settings. permissions_boundary_arn (default null) sets the role's permissions boundary. source_kms_key_arns (default []) adds source-side keys the role may use, for source tables encrypted with their own key (storage/s3tables-table encryption.kms_key_arn); each is a key ARN in the source bucket's Region."
  type = object({
    permissions_boundary_arn = optional(string, null)
    source_kms_key_arns      = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.role.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", coalesce(var.role.permissions_boundary_arn, "null")))
    error_message = "role.permissions_boundary_arn is \"${coalesce(var.role.permissions_boundary_arn, "null")}\". Allowed: null or an IAM policy ARN (arn:<partition>:iam::<aws or account>:policy/<path><name>)."
  }

  validation {
    condition     = alltrue([for arn in var.role.source_kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", arn)) && try(split(":", arn)[3] == split(":", var.source_table_bucket_arn)[3], false)])
    error_message = "role.source_kms_key_arns ${jsonencode([for arn in var.role.source_kms_key_arns : arn if !(can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", arn)) && try(split(":", arn)[3] == split(":", var.source_table_bucket_arn)[3], false))])} are invalid. Allowed: KMS key ARNs in the source bucket's Region; key IDs and aliases are not accepted."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. The only key is replication_failed (default threshold 1). The alarm has data only when replication metrics are turned on for the destinations, which provider 6.75.0 cannot do; see the README."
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
    condition     = alltrue([for key in var.alarms.disabled : contains(["replication_failed"], key)])
    error_message = "alarms.disabled has unknown keys ${jsonencode([for key in var.alarms.disabled : key if !contains(["replication_failed"], key)])}. Allowed: replication_failed."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(["replication_failed"], key)])
    error_message = "alarms.thresholds has unknown keys ${jsonencode([for key in keys(var.alarms.thresholds) : key if !contains(["replication_failed"], key)])}. Allowed: replication_failed."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : threshold > 0])
    error_message = "alarms.thresholds ${jsonencode({ for key, threshold in var.alarms.thresholds : key => threshold if threshold <= 0 })} are not positive. Allowed: a threshold greater than 0."
  }
}
