variable "application" {
  description = "Application label. First part of the table name <application>-<environment>-<name> and the Application tag. 1 to 64 characters from A-Z a-z 0-9 _ . - (DynamoDB table name characters)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]{1,64}$", var.application))
    error_message = "application is \"${var.application}\". Allowed: 1 to 64 characters from A-Z a-z 0-9 _ . - (DynamoDB table name characters)."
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
  description = "Table name part. Last part of the table name <application>-<environment>-<name>. 1 to 64 characters from A-Z a-z 0-9 _ . -. The rendered table name must be 3 to 255 characters (no truncation). Changing application, environment or name replaces the table."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]{1,64}$", var.name)) && length("${var.application}-${var.environment}-${var.name}") >= 3 && length("${var.application}-${var.environment}-${var.name}") <= 255
    error_message = "name is \"${var.name}\" and the rendered table name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: name 1 to 64 characters from A-Z a-z 0-9 _ . -, and a rendered name of 3 to 255 characters (DynamoDB table name rules; the module does not truncate)."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource. At most 42 entries, so the total with the 4 governance tags (Application, Environment, Name, ManagedBy) stays within the 46-tag limit. Governance tags are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 42
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 42 (46 total including the 4 governance tags)."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed symmetric KMS key (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT, enabled) in the caller's account, Region and partition that encrypts the table, its indexes and its stream. Required. The key ARN only (key/<id> or key/mrk-<id>); key IDs and aliases are rejected because the provider accepts an ARN only. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN arn:<partition>:kms:<region>:<account>:key/<key-id> (or key/mrk-<id>). Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "kinesis" {
  description = "Kinesis Data Streams destination for item-level changes. enabled: false (default); a static switch, so the destination's count is known at plan even when stream_arn comes from a stream created in the same apply. stream_arn: Kinesis data stream ARN in this account and Region; required when enabled, null when not. The module does not create the stream."
  type = object({
    enabled    = optional(bool, false)
    stream_arn = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.kinesis.enabled == (var.kinesis.stream_arn != null)
    error_message = "kinesis has enabled = ${var.kinesis.enabled} and stream_arn ${var.kinesis.stream_arn == null ? "null" : "set"}. Allowed: enabled = true with a stream_arn, or enabled = false with stream_arn = null."
  }

  validation {
    condition     = var.kinesis.stream_arn == null ? true : can(regex("^arn:aws[a-z-]*:kinesis:[a-z0-9-]+:[0-9]{12}:stream/[A-Za-z0-9_.-]{1,128}$", var.kinesis.stream_arn))
    error_message = "kinesis.stream_arn is \"${coalesce(var.kinesis.stream_arn, "null")}\". Allowed: null or a Kinesis data stream ARN arn:<partition>:kinesis:<region>:<account>:stream/<name> (name 1 to 128 characters from A-Z a-z 0-9 _ . -). Firehose and other ARNs are rejected."
  }
}

variable "reader_role_arns" {
  description = "Map of static label (^[a-z][a-z0-9_-]{0,31}$) to IAM role ARN in this account. Each role gets dynamodb:GetItem, BatchGetItem, Query and Scan on the table and its indexes through the table resource-based policy. Cross-account roles are rejected at plan."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for label in keys(var.reader_role_arns) : can(regex("^[a-z][a-z0-9_-]{0,31}$", label))])
    error_message = "reader_role_arns labels ${jsonencode([for label in keys(var.reader_role_arns) : label if !can(regex("^[a-z][a-z0-9_-]{0,31}$", label))])} are invalid. Allowed: ^[a-z][a-z0-9_-]{0,31}$."
  }

  validation {
    condition     = alltrue([for arn in values(var.reader_role_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])
    error_message = "reader_role_arns ${jsonencode({ for label, arn in var.reader_role_arns : label => arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn)) })} are not IAM role ARNs. Allowed: arn:<partition>:iam::<account>:role/<path><name>; no *, no :root, no user and no assumed-role ARN."
  }
}

variable "writer_role_arns" {
  description = "Map of static label (^[a-z][a-z0-9_-]{0,31}$) to IAM role ARN in this account. Each role gets dynamodb:PutItem, UpdateItem, DeleteItem and BatchWriteItem on the table through the table resource-based policy. A role that reads and writes goes in both maps. Cross-account roles are rejected at plan."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for label in keys(var.writer_role_arns) : can(regex("^[a-z][a-z0-9_-]{0,31}$", label))])
    error_message = "writer_role_arns labels ${jsonencode([for label in keys(var.writer_role_arns) : label if !can(regex("^[a-z][a-z0-9_-]{0,31}$", label))])} are invalid. Allowed: ^[a-z][a-z0-9_-]{0,31}$."
  }

  validation {
    condition     = alltrue([for arn in values(var.writer_role_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])
    error_message = "writer_role_arns ${jsonencode({ for label, arn in var.writer_role_arns : label => arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn)) })} are not IAM role ARNs. Allowed: arn:<partition>:iam::<account>:role/<path><name>; no *, no :root, no user and no assumed-role ARN."
  }
}

variable "key" {
  description = "Primary key. hash = { name, type } (partition key); range = optional { name, type } (sort key). type is S, N or B. ForceNew: changing either key replaces the table. The attribute definitions are derived from the table and index keys."
  type = object({
    hash = object({
      name = string
      type = string
    })
    range = optional(object({
      name = string
      type = string
    }))
  })
  nullable = false

  validation {
    condition = alltrue([
      for attr in concat([var.key.hash], var.key.range == null ? [] : [var.key.range]) : try(length(attr.name) > 0 && contains(["S", "N", "B"], attr.type), false)
    ])
    error_message = "key is ${jsonencode(var.key)}. Allowed: hash and range with a non-empty name and type S, N or B."
  }

  validation {
    condition     = length(var.local_secondary_indexes) == 0 || var.key.range != null
    error_message = "key.range is null and local_secondary_indexes has ${length(var.local_secondary_indexes)} entries. Allowed: local_secondary_indexes only on a table with a sort key (key.range set)."
  }

  validation {
    condition = try(alltrue([
      for name, types in {
        for attr in concat(
          [var.key.hash],
          var.key.range == null ? [] : [var.key.range],
          flatten([for gsi in values(var.global_secondary_indexes) : concat(gsi.hash_keys, gsi.range_keys)]),
          [for lsi in values(var.local_secondary_indexes) : lsi.range_key],
        ) : attr.name => attr.type...
      } : length(distinct(types)) == 1
    ]), true)
    error_message = "Key attributes have conflicting types across key, global_secondary_indexes and local_secondary_indexes: ${try(jsonencode({
      for name, types in {
        for attr in concat(
          [var.key.hash],
          var.key.range == null ? [] : [var.key.range],
          flatten([for gsi in values(var.global_secondary_indexes) : concat(gsi.hash_keys, gsi.range_keys)]),
          [for lsi in values(var.local_secondary_indexes) : lsi.range_key],
        ) : attr.name => attr.type...
      } : name => distinct(types) if length(distinct(types)) > 1
    }), "?")}. Allowed: one type (S, N or B) per attribute name."
  }
}

variable "global_secondary_indexes" {
  description = "Global secondary indexes keyed by index name (3 to 255 characters from A-Z a-z 0-9 _ . -; the name is identity: renaming drops and rebuilds the index). hash_keys: 1 to 4 { name, type }; range_keys: at most 4 (default []); projection_type ALL (default), KEYS_ONLY or INCLUDE; non_key_attributes only with INCLUDE (at most 100 summed over every index). read_units and write_units (1 or more) required in provisioned mode, null in on-demand. on_demand_max_read_units and on_demand_max_write_units only in on-demand: null (unset), -1 (remove) or 1 or more."
  type = map(object({
    hash_keys = list(object({
      name = string
      type = string
    }))
    range_keys = optional(list(object({
      name = string
      type = string
    })), [])
    projection_type           = optional(string, "ALL")
    non_key_attributes        = optional(list(string), [])
    read_units                = optional(number)
    write_units               = optional(number)
    on_demand_max_read_units  = optional(number)
    on_demand_max_write_units = optional(number)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.global_secondary_indexes) : can(regex("^[A-Za-z0-9_.-]{3,255}$", name))])
    error_message = "global_secondary_indexes names ${jsonencode([for name in keys(var.global_secondary_indexes) : name if !can(regex("^[A-Za-z0-9_.-]{3,255}$", name))])} are invalid. Allowed: 3 to 255 characters from A-Z a-z 0-9 _ . -."
  }

  validation {
    condition     = length(setintersection(keys(var.global_secondary_indexes), keys(var.local_secondary_indexes))) == 0
    error_message = "Index names ${jsonencode(setintersection(keys(var.global_secondary_indexes), keys(var.local_secondary_indexes)))} are used by both global_secondary_indexes and local_secondary_indexes. Allowed: unique index names per table."
  }

  validation {
    condition     = alltrue([for gsi in values(var.global_secondary_indexes) : try(length(gsi.hash_keys) >= 1 && length(gsi.hash_keys) <= 4 && length(gsi.range_keys) <= 4, false)])
    error_message = "global_secondary_indexes key counts ${jsonencode({ for name, gsi in var.global_secondary_indexes : name => { hash_keys = try(length(gsi.hash_keys), 0), range_keys = try(length(gsi.range_keys), 0) } })} are invalid. Allowed: 1 to 4 hash_keys and at most 4 range_keys per index."
  }

  validation {
    condition = alltrue(flatten([
      for gsi in values(var.global_secondary_indexes) : [
        for attr in try(concat(gsi.hash_keys, gsi.range_keys), [null]) : try(length(attr.name) > 0 && contains(["S", "N", "B"], attr.type), false)
      ]
    ]))
    error_message = "global_secondary_indexes ${jsonencode([for name, gsi in var.global_secondary_indexes : name if !alltrue([for attr in try(concat(gsi.hash_keys, gsi.range_keys), [null]) : try(length(attr.name) > 0 && contains(["S", "N", "B"], attr.type), false)])])} have invalid keys. Allowed: every hash_keys and range_keys entry with a non-empty name and type S, N or B."
  }

  validation {
    condition = alltrue([
      for gsi in values(var.global_secondary_indexes) : contains(["ALL", "KEYS_ONLY", "INCLUDE"], gsi.projection_type) && (gsi.projection_type == "INCLUDE" ? length(gsi.non_key_attributes) > 0 : length(gsi.non_key_attributes) == 0)
    ])
    error_message = "global_secondary_indexes projections ${jsonencode({ for name, gsi in var.global_secondary_indexes : name => { projection_type = gsi.projection_type, non_key_attributes = length(gsi.non_key_attributes) } })} are invalid. Allowed: projection_type ALL, KEYS_ONLY or INCLUDE; INCLUDE needs non-empty non_key_attributes; ALL and KEYS_ONLY need non_key_attributes = []."
  }

  validation {
    condition     = sum(concat([0], [for gsi in values(var.global_secondary_indexes) : length(gsi.non_key_attributes)], [for lsi in values(var.local_secondary_indexes) : length(lsi.non_key_attributes)])) <= 100
    error_message = "Secondary indexes project ${sum(concat([0], [for gsi in values(var.global_secondary_indexes) : length(gsi.non_key_attributes)], [for lsi in values(var.local_secondary_indexes) : length(lsi.non_key_attributes)]))} non_key_attributes in total. Allowed: at most 100, summed over every global and local secondary index (DynamoDB quota)."
  }

  validation {
    condition = alltrue([
      for gsi in values(var.global_secondary_indexes) : var.capacity.mode == "provisioned" ? (
        gsi.read_units != null && gsi.write_units != null && gsi.on_demand_max_read_units == null && gsi.on_demand_max_write_units == null ? floor(gsi.read_units) == gsi.read_units && floor(gsi.write_units) == gsi.write_units && gsi.read_units >= 1 && gsi.write_units >= 1 : false
      ) : gsi.read_units == null && gsi.write_units == null
    ])
    error_message = "global_secondary_indexes capacity ${jsonencode({ for name, gsi in var.global_secondary_indexes : name => { read_units = gsi.read_units, write_units = gsi.write_units, on_demand_max_read_units = gsi.on_demand_max_read_units, on_demand_max_write_units = gsi.on_demand_max_write_units } })} does not fit capacity.mode = ${jsonencode(var.capacity.mode)}. Allowed: in provisioned every index sets read_units and write_units (whole numbers, 1 or more) and no on_demand_max_*; in on_demand read_units and write_units are null."
  }

  validation {
    condition = alltrue(flatten([
      for gsi in values(var.global_secondary_indexes) : [
        for units in [gsi.on_demand_max_read_units, gsi.on_demand_max_write_units] : units == null ? true : floor(units) == units && (units == -1 || units >= 1)
      ]
    ]))
    error_message = "global_secondary_indexes on-demand maximums ${jsonencode({ for name, gsi in var.global_secondary_indexes : name => { on_demand_max_read_units = gsi.on_demand_max_read_units, on_demand_max_write_units = gsi.on_demand_max_write_units } })} are invalid. Allowed: null (unset), -1 (remove the maximum) or a whole number of 1 or more."
  }
}

variable "local_secondary_indexes" {
  description = "Local secondary indexes keyed by index name (3 to 255 characters from A-Z a-z 0-9 _ . -; not a global_secondary_indexes name). At most 5; the table needs a sort key (key.range). range_key = { name, type }; projection_type ALL (default), KEYS_ONLY or INCLUDE; non_key_attributes only with INCLUDE. Create-time only: adding, changing or removing an LSI replaces the table."
  type = map(object({
    range_key = object({
      name = string
      type = string
    })
    projection_type    = optional(string, "ALL")
    non_key_attributes = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.local_secondary_indexes) <= 5
    error_message = "local_secondary_indexes has ${length(var.local_secondary_indexes)} entries. Allowed: at most 5 per table (fixed DynamoDB quota)."
  }

  validation {
    condition     = alltrue([for name in keys(var.local_secondary_indexes) : can(regex("^[A-Za-z0-9_.-]{3,255}$", name))])
    error_message = "local_secondary_indexes names ${jsonencode([for name in keys(var.local_secondary_indexes) : name if !can(regex("^[A-Za-z0-9_.-]{3,255}$", name))])} are invalid. Allowed: 3 to 255 characters from A-Z a-z 0-9 _ . -."
  }

  validation {
    condition     = alltrue([for lsi in values(var.local_secondary_indexes) : try(length(lsi.range_key.name) > 0 && contains(["S", "N", "B"], lsi.range_key.type), false)])
    error_message = "local_secondary_indexes ${jsonencode([for name, lsi in var.local_secondary_indexes : name if !try(length(lsi.range_key.name) > 0 && contains(["S", "N", "B"], lsi.range_key.type), false)])} have an invalid range_key. Allowed: a non-empty name and type S, N or B."
  }

  validation {
    condition = alltrue([
      for lsi in values(var.local_secondary_indexes) : contains(["ALL", "KEYS_ONLY", "INCLUDE"], lsi.projection_type) && (lsi.projection_type == "INCLUDE" ? length(lsi.non_key_attributes) > 0 : length(lsi.non_key_attributes) == 0)
    ])
    error_message = "local_secondary_indexes projections ${jsonencode({ for name, lsi in var.local_secondary_indexes : name => { projection_type = lsi.projection_type, non_key_attributes = length(lsi.non_key_attributes) } })} are invalid. Allowed: projection_type ALL, KEYS_ONLY or INCLUDE; INCLUDE needs non-empty non_key_attributes; ALL and KEYS_ONLY need non_key_attributes = []."
  }
}

variable "capacity" {
  description = "Capacity. mode: on_demand (default, PAY_PER_REQUEST) or provisioned. read_units and write_units: required (whole numbers, 1 or more) in provisioned, null in on_demand. on_demand_max_read_units and on_demand_max_write_units: on_demand only; null (unset), -1 (remove) or 1 or more. warm_read_units (12000 or more) and warm_write_units (4000 or more): pre-warm the table (charged); leave null unless raising. Autoscaling is not in this release; see the README."
  type = object({
    mode                      = optional(string, "on_demand")
    read_units                = optional(number)
    write_units               = optional(number)
    on_demand_max_read_units  = optional(number)
    on_demand_max_write_units = optional(number)
    warm_read_units           = optional(number)
    warm_write_units          = optional(number)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["on_demand", "provisioned"], var.capacity.mode)
    error_message = "capacity.mode is ${jsonencode(var.capacity.mode)}. Allowed values: on_demand, provisioned."
  }

  validation {
    condition = var.capacity.mode == "provisioned" ? (
      var.capacity.read_units != null && var.capacity.write_units != null ? floor(var.capacity.read_units) == var.capacity.read_units && floor(var.capacity.write_units) == var.capacity.write_units && var.capacity.read_units >= 1 && var.capacity.write_units >= 1 : false
    ) : var.capacity.read_units == null && var.capacity.write_units == null
    error_message = "capacity has mode = ${jsonencode(var.capacity.mode)}, read_units = ${jsonencode(var.capacity.read_units)}, write_units = ${jsonencode(var.capacity.write_units)}. Allowed: provisioned needs read_units and write_units (whole numbers, 1 or more); on_demand needs both null."
  }

  validation {
    condition = alltrue([
      for units in [var.capacity.on_demand_max_read_units, var.capacity.on_demand_max_write_units] : units == null ? true : var.capacity.mode == "on_demand" && floor(units) == units && (units == -1 || units >= 1)
    ])
    error_message = "capacity has mode = ${jsonencode(var.capacity.mode)}, on_demand_max_read_units = ${jsonencode(var.capacity.on_demand_max_read_units)}, on_demand_max_write_units = ${jsonencode(var.capacity.on_demand_max_write_units)}. Allowed: on_demand_max_* only with mode on_demand, each null (unset), -1 (remove the maximum) or a whole number of 1 or more."
  }

  validation {
    condition     = (var.capacity.warm_read_units == null ? true : floor(var.capacity.warm_read_units) == var.capacity.warm_read_units && var.capacity.warm_read_units >= 12000) && (var.capacity.warm_write_units == null ? true : floor(var.capacity.warm_write_units) == var.capacity.warm_write_units && var.capacity.warm_write_units >= 4000)
    error_message = "capacity has warm_read_units = ${jsonencode(var.capacity.warm_read_units)}, warm_write_units = ${jsonencode(var.capacity.warm_write_units)}. Allowed: null, or whole numbers of at least 12000 (read) and 4000 (write) units per second."
  }
}

variable "table" {
  description = "Table settings. table_class: STANDARD (default) or STANDARD_INFREQUENT_ACCESS. deletion_protection: true (default); set false and apply before a destroy or a replacement. pitr_recovery_days: point-in-time recovery window, 1 to 35 days (default 35). PITR itself is always on."
  type = object({
    table_class         = optional(string, "STANDARD")
    deletion_protection = optional(bool, true)
    pitr_recovery_days  = optional(number, 35)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["STANDARD", "STANDARD_INFREQUENT_ACCESS"], var.table.table_class)
    error_message = "table.table_class is ${jsonencode(var.table.table_class)}. Allowed values: STANDARD, STANDARD_INFREQUENT_ACCESS."
  }

  validation {
    condition     = floor(var.table.pitr_recovery_days) == var.table.pitr_recovery_days && var.table.pitr_recovery_days >= 1 && var.table.pitr_recovery_days <= 35
    error_message = "table.pitr_recovery_days is ${jsonencode(var.table.pitr_recovery_days)}. Allowed: a whole number from 1 to 35."
  }
}

variable "stream" {
  description = "DynamoDB Streams. enabled: false (default). view_type: KEYS_ONLY, NEW_IMAGE, OLD_IMAGE or NEW_AND_OLD_IMAGES (default); sent only when enabled. Turning the stream off and on gives a new stream_arn; the view type of a live stream cannot be changed in place."
  type = object({
    enabled   = optional(bool, false)
    view_type = optional(string, "NEW_AND_OLD_IMAGES")
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["KEYS_ONLY", "NEW_IMAGE", "OLD_IMAGE", "NEW_AND_OLD_IMAGES"], var.stream.view_type)
    error_message = "stream.view_type is ${jsonencode(var.stream.view_type)}. Allowed values: KEYS_ONLY, NEW_IMAGE, OLD_IMAGE, NEW_AND_OLD_IMAGES."
  }
}

variable "replicas" {
  description = "Global table replicas (version 2019.11.21, multi-Region eventual consistency), keyed by AWS Region name (for example us-west-2; not the table's own Region). Default {}: a single-Region table. kms_key_arn: required, not null; ARN of a customer managed symmetric key in that Region and in the caller's account (key/<id> or key/mrk-<id>; for example the replica of a multi-Region key). deletion_protection: true (default). point_in_time_recovery: true (default; 35-day window). Replicas need stream.enabled = true with view_type NEW_AND_OLD_IMAGES and capacity.mode = on_demand. The table's tags, governance tags included, are copied to every replica; a replica uses the table's table class. Changing a replica's kms_key_arn deletes and recreates that replica."
  type = map(object({
    kms_key_arn            = string
    deletion_protection    = optional(bool, true)
    point_in_time_recovery = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for region in keys(var.replicas) : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]{1,2}$", region))])
    error_message = "replicas Regions ${jsonencode([for region in keys(var.replicas) : region if !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]{1,2}$", region))])} are invalid. Allowed: AWS Region names in lowercase, for example us-west-2, eu-central-1, ap-southeast-2."
  }

  # Map keys are unique, so a repeat can only differ in case or spacing; the Region format rule above
  # rejects those as well.
  validation {
    condition     = length(distinct([for region in keys(var.replicas) : lower(trimspace(region))])) == length(var.replicas)
    error_message = "replicas names Regions more than once: ${jsonencode(keys(var.replicas))} (compared in lowercase without spaces). Allowed: each Region once."
  }

  validation {
    condition     = length(var.replicas) == 0 || (var.stream.enabled && var.stream.view_type == "NEW_AND_OLD_IMAGES")
    error_message = "replicas has ${length(var.replicas)} entries with stream.enabled = ${var.stream.enabled} and stream.view_type = ${jsonencode(var.stream.view_type)}. Allowed: replicas only with stream.enabled = true and stream.view_type = \"NEW_AND_OLD_IMAGES\" (global tables replicate through DynamoDB Streams)."
  }

  validation {
    condition     = length(var.replicas) == 0 || var.capacity.mode == "on_demand"
    error_message = "replicas has ${length(var.replicas)} entries with capacity.mode = ${jsonencode(var.capacity.mode)}. Allowed: replicas only with capacity.mode = \"on_demand\". A provisioned global table needs write auto scaling, which this module does not manage."
  }

  validation {
    condition     = alltrue([for replica in values(var.replicas) : replica.kms_key_arn != null])
    error_message = "replicas ${jsonencode([for region, replica in var.replicas : region if replica.kms_key_arn == null])} have kms_key_arn = null. Allowed: a customer managed KMS key ARN in the replica's Region for every replica (the table uses a customer managed key, and every replica must use the same key type)."
  }

  validation {
    condition     = alltrue([for replica in values(var.replicas) : replica.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", replica.kms_key_arn))])
    error_message = "replicas kms_key_arn values ${jsonencode({ for region, replica in var.replicas : region => replica.kms_key_arn if replica.kms_key_arn != null && !can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", coalesce(replica.kms_key_arn, "-"))) })} are invalid. Allowed: a KMS key ARN arn:<partition>:kms:<region>:<account>:key/<key-id> (or key/mrk-<id>). Key IDs, aliases and AWS managed keys are not accepted."
  }

  validation {
    condition     = alltrue([for region, replica in var.replicas : try(split(":", replica.kms_key_arn)[3] == region, true)])
    error_message = "replicas kms_key_arn values ${jsonencode({ for region, replica in var.replicas : region => replica.kms_key_arn if !try(split(":", replica.kms_key_arn)[3] == region, true) })} are not in the replica's Region. Allowed: for each replica a key in the Region named by its map key (DynamoDB uses a key in the replica's own Region)."
  }
}

variable "ttl" {
  description = "Time to Live. attribute_name: null = TTL off (default); a name turns TTL on for that attribute. enabled: true (default); to turn TTL off on a live table keep attribute_name and set enabled = false (AWS needs the attribute name to disable)."
  type = object({
    attribute_name = optional(string)
    enabled        = optional(bool, true)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.ttl.attribute_name == null ? true : length(var.ttl.attribute_name) > 0
    error_message = "ttl.attribute_name is ${jsonencode(var.ttl.attribute_name)}. Allowed: null (TTL off) or a non-empty attribute name."
  }
}

variable "contributor_insights" {
  description = "CloudWatch Contributor Insights. enabled: false (default); when true the table is always included. mode: THROTTLED_KEYS (default) or ACCESSED_AND_THROTTLED_KEYS. gsi_names: global secondary index names to include as well (default []; ignored while enabled = false). Reports show key values and are encrypted with an AWS owned key."
  type = object({
    enabled   = optional(bool, false)
    mode      = optional(string, "THROTTLED_KEYS")
    gsi_names = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["THROTTLED_KEYS", "ACCESSED_AND_THROTTLED_KEYS"], var.contributor_insights.mode)
    error_message = "contributor_insights.mode is ${jsonencode(var.contributor_insights.mode)}. Allowed values: THROTTLED_KEYS, ACCESSED_AND_THROTTLED_KEYS."
  }

  validation {
    condition     = length(setsubtract(var.contributor_insights.gsi_names, keys(var.global_secondary_indexes))) == 0
    error_message = "contributor_insights.gsi_names ${jsonencode(setsubtract(var.contributor_insights.gsi_names, keys(var.global_secondary_indexes)))} are not global secondary indexes of this table. Allowed: keys of global_secondary_indexes (${jsonencode(keys(var.global_secondary_indexes))})."
  }

  validation {
    condition     = !contains(var.contributor_insights.gsi_names, "table")
    error_message = "contributor_insights.gsi_names contains \"table\". Allowed: any index name except table, which is the key of the table-level insights resource."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys; thresholds overrides a default threshold by key. Keys: read_key_range_throttle and write_key_range_throttle (always); read_provisioned_throttle, write_provisioned_throttle, read_capacity_utilization and write_capacity_utilization (capacity.mode = provisioned); read_max_on_demand_throttle and write_max_on_demand_throttle (on_demand with the matching capacity.on_demand_max_*_units of 1 or more)."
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
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), local.alarm_keys_known)) == 0
    error_message = "alarms.thresholds and alarms.disabled name unknown keys ${jsonencode(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), local.alarm_keys_known))}. Allowed keys: ${join(", ", local.alarm_keys_known)}."
  }

  validation {
    condition     = length(setsubtract(setintersection(setunion(keys(var.alarms.thresholds), var.alarms.disabled), local.alarm_keys_known), local.alarm_keys)) == 0
    error_message = "alarms.thresholds and alarms.disabled name keys ${jsonencode(setsubtract(setintersection(setunion(keys(var.alarms.thresholds), var.alarms.disabled), local.alarm_keys_known), local.alarm_keys))} that do not exist with capacity.mode = ${jsonencode(var.capacity.mode)}. Allowed for this configuration: ${join(", ", local.alarm_keys)}. The *_provisioned_* and *_capacity_utilization keys need provisioned; read_max_on_demand_throttle and write_max_on_demand_throttle need on_demand with the matching capacity.on_demand_max_*_units of 1 or more."
  }
}
