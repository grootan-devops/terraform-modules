variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change would need a new, empty table, so the plan stops: keep the old name with table_name."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change would need a new, empty table, so the plan stops: keep the old name with table_name."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change would need a new, empty table, so the plan stops: keep the old name with table_name."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 90
    error_message = "The name <application>-<environment>-<name> must be at most 90 characters, because it is also part of other names. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the table, its copies and the alert rules. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "table_name" {
  description = "Own name of the table in place of <application>-<environment>-<name>, such as the name of a table that exists already. It cannot change later: the plan stops."
  type        = string
  default     = null

  validation {
    condition     = var.table_name == null || can(regex("^[A-Za-z0-9_.-]{3,255}$", var.table_name))
    error_message = "table_name must be 3 to 255 letters, digits, _ . and -. Got \"${coalesce(var.table_name, "null")}\"."
  }
}

variable "partition_key" {
  description = "Attribute that finds an item, such as { name = \"customer_id\" }. type is S (text, default), N (number) or B (binary). Choose one with many different values. It cannot change later: the plan stops."
  type = object({
    name = string
    type = optional(string, "S")
  })
  nullable = false

  validation {
    condition     = length(var.partition_key.name) >= 1 && length(var.partition_key.name) <= 255 && contains(["S", "N", "B"], var.partition_key.type)
    error_message = "partition_key needs a name of 1 to 255 characters and the type S, N or B. Got ${jsonencode(var.partition_key)}."
  }
}

variable "sort_key" {
  description = "Second key that sorts items with the same partition key, such as { name = \"created_at\", type = \"N\" }. Null is none. It cannot change later, also not from or to null: the plan stops."
  type = object({
    name = string
    type = optional(string, "S")
  })
  default = null

  validation {
    condition     = var.sort_key == null ? true : try(length(var.sort_key.name) >= 1 && length(var.sort_key.name) <= 255 && contains(["S", "N", "B"], var.sort_key.type) && var.sort_key.name != var.partition_key.name, false)
    error_message = "sort_key needs a name of 1 to 255 characters that is not the partition key, and the type S, N or B. Got ${jsonencode(var.sort_key)}."
  }
}

variable "global_indexes" {
  description = "Other ways to find items, by index name; can be added later. partition_keys and sort_keys have 1 to 4 and 0 to 4 entries of { name, type }. attributes is what the index copies: null (default) all, [] only the keys, or a list. read_units and write_units are needed with provisioned capacity and stay fixed. max_read_units and max_write_units limit on_demand, only both together; to take them away set both to -1, apply, then remove them. New keys or attributes build the index again, and it is gone in the meantime."
  type = map(object({
    partition_keys  = list(object({ name = string, type = optional(string, "S") }))
    sort_keys       = optional(list(object({ name = string, type = optional(string, "S") })), [])
    attributes      = optional(set(string), null)
    read_units      = optional(number, null)
    write_units     = optional(number, null)
    max_read_units  = optional(number, null)
    max_write_units = optional(number, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.global_indexes) <= 20 && alltrue([for name, index in var.global_indexes : index != null && can(regex("^[A-Za-z0-9_.-]{3,255}$", name))])
    error_message = "global_indexes takes at most 20 entries, with names of 3 to 255 letters, digits, _ . and -, and no null. Got ${join(", ", keys(var.global_indexes))}."
  }

  validation {
    condition = alltrue([for index in values(var.global_indexes) : try(
      length(index.partition_keys) >= 1 && length(index.partition_keys) <= 4 && length(index.sort_keys) <= 4 &&
      alltrue([for key in concat(index.partition_keys, index.sort_keys) : length(key.name) >= 1 && length(key.name) <= 255 && contains(["S", "N", "B"], key.type)]) &&
      length(distinct([for key in concat(index.partition_keys, index.sort_keys) : key.name])) == length(index.partition_keys) + length(index.sort_keys), false)
    ])
    error_message = "global_indexes[*] needs 1 to 4 partition_keys and at most 4 sort_keys, each one once, with a name of 1 to 255 characters and the type S, N or B."
  }

  validation {
    condition = alltrue(flatten([for index in values(var.global_indexes) : [
      for units in [try(index.read_units, null), try(index.write_units, null)] : var.capacity.mode == "provisioned" ? try(units >= 1 && floor(units) == units, false) : units == null
    ]]))
    error_message = "global_indexes[*].read_units and write_units must be whole numbers of 1 or more with capacity.mode provisioned, and are not allowed with on_demand."
  }

  validation {
    condition = alltrue(flatten([for index in values(var.global_indexes) : [
      for units in [try(index.max_read_units, null), try(index.max_write_units, null)] : units == null ? true : var.capacity.mode == "on_demand" && (units == -1 || units >= 1) && floor(units) == units
    ]]))
    error_message = "global_indexes[*].max_read_units and max_write_units need capacity.mode on_demand and a whole number of 1 or more, or -1 to take a limit away."
  }

  validation {
    condition     = alltrue([for index in values(var.global_indexes) : (try(index.max_read_units, null) == null) == (try(index.max_write_units, null) == null)])
    error_message = "global_indexes[*] needs both max_read_units and max_write_units, or none: with one the provider shows a change at every plan."
  }
}

variable "local_indexes" {
  description = "Other sort keys for the same partition key, by index name. They can only be made together with the table: with any later change the plan stops. Use global_indexes when you can. sort_key is { name, type }, attributes as in global_indexes."
  type = map(object({
    sort_key   = object({ name = string, type = optional(string, "S") })
    attributes = optional(set(string), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.local_indexes) <= 5 && alltrue([for name, index in var.local_indexes : index != null && can(regex("^[A-Za-z0-9_.-]{3,255}$", name)) && !contains(keys(var.global_indexes), name)])
    error_message = "local_indexes takes at most 5 entries, with names of 3 to 255 letters, digits, _ . and - that no global index has, and no null. Got ${join(", ", keys(var.local_indexes))}."
  }

  validation {
    condition     = length(var.local_indexes) == 0 || var.sort_key != null
    error_message = "local_indexes need a table with a sort_key."
  }

  validation {
    condition     = alltrue([for index in values(var.local_indexes) : try(length(index.sort_key.name) >= 1 && length(index.sort_key.name) <= 255 && contains(["S", "N", "B"], index.sort_key.type) && index.sort_key.name != var.partition_key.name, false)])
    error_message = "local_indexes[*].sort_key needs a name of 1 to 255 characters that is not the partition key, and the type S, N or B."
  }

  validation {
    condition = alltrue([
      for types in values({
        for key in concat(
          [var.partition_key],
          var.sort_key == null ? [] : [var.sort_key],
          flatten([for index in values(var.global_indexes) : try(concat(index.partition_keys, index.sort_keys), [])]),
          [for index in values(var.local_indexes) : index.sort_key if try(index.sort_key.name, null) != null],
        ) : key.name => key.type...
      }) : length(distinct(types)) == 1
    ])
    error_message = "The same attribute has two types in partition_key, sort_key, global_indexes and local_indexes. Give it one type everywhere."
  }

  validation {
    condition     = sum(concat([0], [for index in concat(values(var.global_indexes), values(var.local_indexes)) : try(length(index.attributes), 0)])) <= 100
    error_message = "All indexes together can list at most 100 attributes. Use null to copy all attributes."
  }
}

variable "capacity" {
  description = "How the table handles load. mode on_demand (default) scales by itself and costs per request; max_read_units and max_write_units limit it and the cost, and -1 takes a limit away again. mode provisioned costs per hour and is for steady load: read and write are { min, max, target_percent = 70 }, and auto scaling moves between min and max. wait_after_adding_seconds and wait_after_removing_seconds (0 to 3600) are pauses before the next change of the same kind; null does not wait. For a fixed number set min and max to the same. schedules in read and write set another min and max at the time in expression, such as cron(0 7 ? * MON-FRI *), in timezone, by a label of yours, and only between start_time and end_time when you set them, such as 2026-11-20T00:00:00Z."
  type = object({
    mode            = optional(string, "on_demand")
    max_read_units  = optional(number, null)
    max_write_units = optional(number, null)
    read = optional(object({
      min            = number
      max            = number
      target_percent = optional(number, 70)

      wait_after_adding_seconds   = optional(number)
      wait_after_removing_seconds = optional(number)

      schedules = optional(map(object({
        expression = string
        timezone   = optional(string, "UTC")
        min        = number
        max        = number
        start_time = optional(string)
        end_time   = optional(string)
      })), {})
    }), null)
    write = optional(object({
      min            = number
      max            = number
      target_percent = optional(number, 70)

      wait_after_adding_seconds   = optional(number)
      wait_after_removing_seconds = optional(number)

      schedules = optional(map(object({
        expression = string
        timezone   = optional(string, "UTC")
        min        = number
        max        = number
        start_time = optional(string)
        end_time   = optional(string)
      })), {})
    }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["on_demand", "provisioned"], var.capacity.mode)
    error_message = "capacity.mode must be on_demand or provisioned. Got \"${var.capacity.mode}\"."
  }

  validation {
    condition     = alltrue([for scaling in [var.capacity.read, var.capacity.write] : (var.capacity.mode == "provisioned") == (scaling != null)])
    error_message = "capacity.read and capacity.write are both needed with mode provisioned, and not allowed with on_demand."
  }

  validation {
    condition     = alltrue([for scaling in [var.capacity.read, var.capacity.write] : scaling == null ? true : try(scaling.min >= 1 && scaling.max >= scaling.min && floor(scaling.min) == scaling.min && floor(scaling.max) == scaling.max && scaling.target_percent >= 20 && scaling.target_percent <= 90, false)])
    error_message = "capacity.read and capacity.write need whole numbers with 1 <= min <= max, and target_percent from 20 to 90. Got ${jsonencode({ read = var.capacity.read, write = var.capacity.write })}."
  }

  validation {
    condition     = alltrue(flatten([for scaling in [var.capacity.read, var.capacity.write] : [for label, item in try(scaling.schedules, {}) : try(can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && length(label) <= 64 && can(regex("^(cron|rate|at)[(].+[)]$", item.expression)) && can(regex("^[A-Za-z0-9_+/-]{1,50}$", item.timezone)) && floor(item.min) == item.min && floor(item.max) == item.max && item.min <= item.max && item.min >= 1, false)]]))
    error_message = "capacity.read.schedules and capacity.write.schedules need labels of lowercase letters, digits and single -, expression cron(...), rate(...) or at(...), a timezone such as Europe/Berlin, and whole numbers min and max from 1. Got ${jsonencode({ read = try(var.capacity.read.schedules, null), write = try(var.capacity.write.schedules, null) })}."
  }

  validation {
    condition     = alltrue(flatten([for scaling in [var.capacity.read, var.capacity.write] : [for seconds in(scaling == null ? [] : [scaling.wait_after_adding_seconds, scaling.wait_after_removing_seconds]) : seconds == null ? true : floor(seconds) == seconds && seconds >= 0 && seconds <= 3600]]))
    error_message = "capacity.read and capacity.write take whole numbers from 0 to 3600 in wait_after_adding_seconds and wait_after_removing_seconds."
  }

  validation {
    condition     = alltrue(flatten([for scaling in [var.capacity.read, var.capacity.write] : [for item in values(try(scaling.schedules, {})) : try(alltrue([for time in [item.start_time, item.end_time] : time == null ? true : can(timeadd(time, "0s"))]) && (item.start_time == null || item.end_time == null ? true : timecmp(item.start_time, item.end_time) < 0), false)]]))
    error_message = "capacity.read.schedules and capacity.write.schedules take start_time and end_time such as 2026-11-20T00:00:00Z, with start_time before end_time."
  }

  validation {
    condition     = alltrue([for units in [var.capacity.max_read_units, var.capacity.max_write_units] : units == null ? true : var.capacity.mode == "on_demand" && (units == -1 || units >= 1) && floor(units) == units])
    error_message = "capacity.max_read_units and max_write_units need mode on_demand and a whole number of 1 or more, or -1 to take a limit away. Got ${jsonencode([var.capacity.max_read_units, var.capacity.max_write_units])}."
  }
}

variable "table_class" {
  description = "STANDARD (default), or STANDARD_INFREQUENT_ACCESS for data that is mostly stored and seldom read: cheaper storage, dearer requests."
  type        = string
  default     = "STANDARD"
  nullable    = false

  validation {
    condition     = contains(["STANDARD", "STANDARD_INFREQUENT_ACCESS"], var.table_class)
    error_message = "table_class must be STANDARD or STANDARD_INFREQUENT_ACCESS. Got \"${var.table_class}\"."
  }
}

variable "ttl" {
  description = "Deletes old items by itself and for free: attribute_name is an attribute with the end time in Unix seconds, as a number. Null (default) is off. To turn it off again keep attribute_name, set enabled = false and apply; null alone fails. AWS allows one change in an hour. Not with strong_consistency."
  type = object({
    attribute_name = string
    enabled        = optional(bool, true)
  })
  default = null

  validation {
    condition     = var.ttl == null ? true : try(length(var.ttl.attribute_name) >= 1 && length(var.ttl.attribute_name) <= 255, false)
    error_message = "ttl.attribute_name must have 1 to 255 characters."
  }
}

variable "deletion_protection" {
  description = "true (default) stops every delete of the table, also by Terraform. To delete it, set false, apply, and only then destroy."
  type        = bool
  default     = true
  nullable    = false
}

variable "point_in_time_recovery" {
  description = "Backup that restores the table to any second of the last days, 1 to 35. On by default. days counts for the first Region, copies always have 35. AWS charges for the size of the table."
  type = object({
    enabled = optional(bool, true)
    days    = optional(number, 35)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(range(1, 36), var.point_in_time_recovery.days)
    error_message = "point_in_time_recovery.days must be a whole number from 1 to 35. Got ${var.point_in_time_recovery.days}."
  }
}

variable "encryption" {
  description = "Encryption of the table, its indexes, streams and backups: customer_key uses kms_key_arn, aws_key uses a free key that AWS owns. AWS always encrypts, so there is no off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. A change works without downtime; keep the old key until it is done, and while backups need it."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "replicas" {
  description = "Copies of the table in other Regions, by Region name, off by default. Apps can read and write every copy. Needs capacity.mode on_demand. kms_key_arn is a key of that Region, needed exactly with customer_key. Removing a Region, or a new key for it, deletes that copy; first set deletion_protection = false for it and apply. To remove the last copy also set stream = {}, or AWS refuses the apply."
  type = map(object({
    kms_key_arn            = optional(string, null)
    deletion_protection    = optional(bool, true)
    point_in_time_recovery = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for region, replica in var.replicas : replica != null && can(regex("^[a-z]{2,}(-[a-z]+)+-[0-9]+$", region))])
    error_message = "replicas need Region names as keys, such as eu-west-1 = { kms_key_arn = \"...\" }, and no null. Got ${join(", ", keys(var.replicas))}."
  }

  validation {
    condition     = length(var.replicas) == 0 || var.capacity.mode == "on_demand"
    error_message = "replicas need capacity.mode on_demand."
  }

  validation {
    condition     = alltrue([for replica in values(var.replicas) : (var.encryption == "customer_key") == (try(replica.kms_key_arn, null) != null)])
    error_message = "replicas[*].kms_key_arn is needed exactly when encryption is customer_key. Wrong for: ${join(", ", [for region, replica in var.replicas : region if(var.encryption == "customer_key") != (try(replica.kms_key_arn, null) != null)])}."
  }

  validation {
    condition     = alltrue([for region, replica in var.replicas : try(replica.kms_key_arn, null) == null || can(regex("^arn:aws[a-z-]*:kms:${region}:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", replica.kms_key_arn))])
    error_message = "replicas[*].kms_key_arn must be the ARN of a KMS key in the Region of the copy. Got ${jsonencode({ for region, replica in var.replicas : region => try(replica.kms_key_arn, null) })}."
  }
}

variable "strong_consistency" {
  description = "Set it, even to {}, and every Region always reads the newest data, and no write is lost when a Region fails. Writes get slower. AWS wants exactly three Regions: two replicas, or one replica and witness_region, which only keeps a log. Not with ttl or local_indexes, and apps cannot use transactions. Apply twice: the copies get their deletion protection only in the second apply. It cannot change on a table with copies: first remove all replicas."
  type = object({
    witness_region = optional(string, null)
  })
  default = null

  validation {
    condition     = var.strong_consistency == null ? true : length(var.replicas) + (var.strong_consistency.witness_region == null ? 0 : 1) == 2 && length(var.replicas) >= 1
    error_message = "strong_consistency needs exactly two replicas, or one replica and a witness_region. Got ${length(var.replicas)} replicas and ${try(var.strong_consistency.witness_region, null) == null ? "no" : "a"} witness_region."
  }

  validation {
    condition     = try(var.strong_consistency.witness_region, null) == null || can(regex("^[a-z]{2,}(-[a-z]+)+-[0-9]+$", var.strong_consistency.witness_region)) && !contains(keys(var.replicas), var.strong_consistency.witness_region)
    error_message = "strong_consistency.witness_region must be the name of a Region that is not in replicas."
  }

  validation {
    condition     = var.strong_consistency == null || !try(var.ttl.enabled, false) && length(var.local_indexes) == 0
    error_message = "strong_consistency does not work with ttl or local_indexes."
  }
}

variable "stream" {
  description = "A stream of all changes, kept 24 hours, for a Lambda function or a pipe. {} turns it on. view_type is what a record has: NEW_AND_OLD_IMAGES (default), NEW_IMAGE, OLD_IMAGE or KEYS_ONLY; a change makes a new stream. reader_arns are roles, by your own label, that read it from another account. Null (default) is off. With replicas AWS always needs it, with the default view_type, also while you remove the last copy."
  type = object({
    view_type   = optional(string, "NEW_AND_OLD_IMAGES")
    reader_arns = optional(map(string), {})
  })
  default = null

  validation {
    condition     = var.stream == null ? true : contains(["NEW_AND_OLD_IMAGES", "NEW_IMAGE", "OLD_IMAGE", "KEYS_ONLY"], var.stream.view_type)
    error_message = "stream.view_type must be NEW_AND_OLD_IMAGES, NEW_IMAGE, OLD_IMAGE or KEYS_ONLY."
  }

  validation {
    condition     = var.stream == null || length(var.replicas) == 0 || var.strong_consistency != null || try(var.stream.view_type, "") == "NEW_AND_OLD_IMAGES"
    error_message = "stream.view_type must be NEW_AND_OLD_IMAGES with replicas: AWS copies the changes with this stream."
  }

  validation {
    condition     = alltrue([for arn in values(try(var.stream.reader_arns, {})) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", arn))])
    error_message = "stream.reader_arns must be IAM ARNs of accounts (:root), roles or users. * is not accepted."
  }
}

variable "kinesis_stream" {
  description = "Sends all changes also to your Kinesis data stream in the same account and Region, to keep them longer or for more readers: arn, and time_precision MILLISECOND (default) or MICROSECOND. Null (default) is off."
  type = object({
    arn            = string
    time_precision = optional(string, "MILLISECOND")
  })
  default = null

  validation {
    condition     = var.kinesis_stream == null || can(regex("^arn:aws[a-z-]*:kinesis:[a-z0-9-]+:[0-9]{12}:stream/[A-Za-z0-9_.-]{1,128}$", var.kinesis_stream.arn))
    error_message = "kinesis_stream.arn must be the ARN of a Kinesis data stream."
  }

  validation {
    condition     = var.kinesis_stream == null || try(contains(["MILLISECOND", "MICROSECOND"], var.kinesis_stream.time_precision), false)
    error_message = "kinesis_stream.time_precision must be MILLISECOND or MICROSECOND."
  }
}

variable "import_from_s3" {
  description = "Fills the new table from files in S3. Used only when the table is created; later changes do nothing. Apply twice: protection, tags, stream and table class come only in the second apply. bucket, key_prefix, bucket_owner (account ID, for a bucket of another account), format (CSV, DYNAMODB_JSON or ION), compression (NONE, GZIP or ZSTD) and csv_delimiter. The first line of a CSV file must have the names of the attributes. Not with restore or local_indexes."
  type = object({
    bucket        = string
    key_prefix    = optional(string, null)
    bucket_owner  = optional(string, null)
    format        = optional(string, "DYNAMODB_JSON")
    compression   = optional(string, "NONE")
    csv_delimiter = optional(string, ",")
  })
  default = null

  validation {
    condition     = var.import_from_s3 == null || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.import_from_s3.bucket)) && (try(var.import_from_s3.bucket_owner, null) == null || can(regex("^[0-9]{12}$", var.import_from_s3.bucket_owner)))
    error_message = "import_from_s3 needs the name of a bucket, not an ARN, and bucket_owner is an account ID of 12 digits."
  }

  validation {
    condition     = var.import_from_s3 == null || try(contains(["CSV", "DYNAMODB_JSON", "ION"], var.import_from_s3.format) && contains(["NONE", "GZIP", "ZSTD"], var.import_from_s3.compression) && contains([",", "\t", ":", ";", "|", " "], var.import_from_s3.csv_delimiter), false)
    error_message = "import_from_s3 takes the formats CSV, DYNAMODB_JSON and ION, the compression NONE, GZIP or ZSTD, and as csv_delimiter a comma, tab, colon, semicolon, pipe or space."
  }

  validation {
    condition     = var.import_from_s3 == null || var.restore == null && length(var.local_indexes) == 0
    error_message = "import_from_s3 does not work with restore or local_indexes."
  }
}

variable "restore" {
  description = "Makes the new table from a backup. Used only when the table is created; later changes do nothing. Either table_arn with an optional date_time (such as 2026-12-01T08:00:00Z, default the newest state), also of another Region, or backup_arn. partition_key, sort_key and local_indexes must be the same as in the source, or the apply stops with an error. Apply twice: protection, tags, stream, limits and capacity come only in the second apply."
  type = object({
    table_arn  = optional(string, null)
    date_time  = optional(string, null)
    backup_arn = optional(string, null)
  })
  default = null

  validation {
    condition     = var.restore == null ? true : (var.restore.table_arn == null) != (var.restore.backup_arn == null) && (var.restore.date_time == null || var.restore.table_arn != null)
    error_message = "restore needs exactly one of table_arn and backup_arn, and date_time only with table_arn."
  }

  validation {
    condition     = var.restore == null ? true : (var.restore.table_arn == null || can(regex("^arn:aws[a-z-]*:dynamodb:[a-z0-9-]+:[0-9]{12}:table/[A-Za-z0-9_.-]{3,255}$", var.restore.table_arn))) && (var.restore.backup_arn == null || can(regex("^arn:aws[a-z-]*:(dynamodb:[a-z0-9-]+:[0-9]{12}:table/[A-Za-z0-9_.-]{3,255}/backup/.+|backup:[a-z0-9-]+:[0-9]{12}:recovery-point:.+)$", var.restore.backup_arn))) && (var.restore.date_time == null || can(formatdate("YYYY", var.restore.date_time)))
    error_message = "restore.table_arn must be the ARN of a table, backup_arn the ARN of a backup, and date_time a time such as 2026-12-01T08:00:00Z. Got ${jsonencode(var.restore)}."
  }
}

variable "reader_arns" {
  description = "Who may read items, by your own label: IAM ARNs of roles, users or accounts (arn:aws:iam::<account>:root), also of other accounts. Written into the policy of the table and of each copy. Everybody here also needs kms:Decrypt on your key, and another account its own IAM policy."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.reader_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", arn))])
    error_message = "reader_arns must be IAM ARNs of accounts (:root), roles or users. * is not accepted: a table is never public. Invalid labels: ${join(", ", [for label, arn in var.reader_arns : label if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", arn))])}."
  }
}

variable "writer_arns" {
  description = "Who may write, change and delete items, by your own label: IAM ARNs of roles, users or accounts, also of other accounts. For somebody who also reads, add reader_arns. They also need kms:Decrypt on your key."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.writer_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", arn))])
    error_message = "writer_arns must be IAM ARNs of accounts (:root), roles or users. * is not accepted. Invalid labels: ${join(", ", [for label, arn in var.writer_arns : label if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", arn))])}."
  }
}

variable "policy_statements" {
  description = "Own statements of the policy of the table and of each copy, by label (letters and digits), for what reader_arns and writer_arns cannot say. Each covers the table and its indexes, and with the action dynamodb:DescribeExport also its exports. principals is a list of { type, identifiers }, with type AWS or Service. Allow with * needs a condition on the organization or account of the caller. A wrong Deny can lock you out."
  type = map(object({
    effect     = optional(string, "Allow")
    actions    = list(string)
    principals = list(object({ type = string, identifiers = list(string) }))
    conditions = optional(list(object({ test = string, variable = string, values = list(string) })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, statement in var.policy_statements : can(regex("^[A-Za-z0-9]{1,64}$", label)) && !contains(["ReadItems", "WriteItems"], label) && try(contains(["Allow", "Deny"], statement.effect), false)])
    error_message = "policy_statements need labels of 1 to 64 letters and digits, not ReadItems or WriteItems, and an effect of Allow or Deny. Got ${jsonencode({ for label, statement in var.policy_statements : label => try(statement.effect, null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex("^dynamodb:[A-Za-z*]+$", action)) && (statement.effect == "Deny" || !strcontains(action, "*"))]), false)])
    error_message = "policy_statements[*].actions must be DynamoDB actions such as dynamodb:GetItem. Only Deny takes *. Got ${jsonencode({ for label, statement in var.policy_statements : label => try(statement.actions, null) })}."
  }

  validation {
    condition = alltrue([for statement in values(var.policy_statements) : try(length(statement.principals) > 0 && alltrue([
      for principal in statement.principals : length(principal.identifiers) > 0 && alltrue([
        for identifier in principal.identifiers :
        principal.type == "AWS" ? identifier == "*" || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", identifier)) : principal.type == "Service" && can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", identifier))
      ])
    ]), false)])
    error_message = "policy_statements[*].principals need type AWS with IAM ARNs or *, or type Service with names such as redshift.amazonaws.com. Got ${jsonencode({ for label, statement in var.policy_statements : label => try(statement.principals, null) })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : try(alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : "${condition.test} ${lower(condition.variable)}"])) == length(statement.conditions), false)])
    error_message = "policy_statements[*].conditions need values, and each pair of test and variable only once. Got ${jsonencode({ for label, statement in var.policy_statements : label => try([for condition in statement.conditions : "${condition.test} ${condition.variable}"], null) })}."
  }

  validation {
    condition = alltrue([for statement in values(var.policy_statements) : try(!anytrue([for principal in statement.principals : contains(principal.identifiers, "*")]) || (statement.effect == "Deny" ? length(statement.conditions) > 0 : anytrue([
      for condition in statement.conditions : contains(["aws:principalorgid", "aws:principalorgpaths", "aws:principalaccount"], lower(condition.variable)) && alltrue([for value in condition.values : can(regex("^([0-9]{12}$|o-[a-z0-9]{10,32}($|/))", value))]) && can(regex("^(ForAnyValue:)?String(Equals|EqualsIgnoreCase|Like)$", condition.test))
    ])), false)])
    error_message = "policy_statements with the principal * need a condition. For Allow it must be a String test on aws:PrincipalOrgID, aws:PrincipalOrgPaths or aws:PrincipalAccount: a table is never public. Deny without a condition would lock out everybody, also you. Got ${jsonencode({ for label, statement in var.policy_statements : label => try([for condition in statement.conditions : "${condition.test} ${condition.variable}"], null) })}."
  }

  validation {
    condition = alltrue([for statement in values(var.policy_statements) : try(statement.effect == "Deny" || !contains(statement.principals[*].type, "Service") || anytrue([
      for condition in statement.conditions :
      contains(["aws:sourcearn", "aws:sourceaccount", "aws:sourceorgid"], lower(condition.variable)) &&
      !can(regex("(?i)(Not|Null|IfExists)", condition.test)) && alltrue([for value in condition.values : can(regex({
        "aws:sourceaccount" = "^[0-9]{12}$"
        "aws:sourceorgid"   = "^o-[a-z0-9]{10,32}$"
        "aws:sourcearn"     = "^arn:[a-z-]+:[a-z0-9-]+:[^:]*:([0-9]{12}:.+|:[^*?:].*)$"
      }[lower(condition.variable)], value))])
    ]), false)])
    error_message = "policy_statements that allow an AWS service need a condition on aws:SourceArn, aws:SourceAccount or aws:SourceOrgID that names an account, an ARN with an account, or an organization, or the service could act for somebody else. Got ${jsonencode({ for label, statement in var.policy_statements : label => try([for condition in statement.conditions : condition.variable], null) })}."
  }
}

variable "contributor_insights" {
  description = "Shows which keys get the most requests, off by default because it costs money. mode THROTTLED_KEYS (default) looks only at refused requests and is cheap, ACCESSED_AND_THROTTLED_KEYS at all. indexes are names from global_indexes that it also covers."
  type = object({
    enabled = optional(bool, false)
    mode    = optional(string, "THROTTLED_KEYS")
    indexes = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["THROTTLED_KEYS", "ACCESSED_AND_THROTTLED_KEYS"], var.contributor_insights.mode)
    error_message = "contributor_insights.mode must be THROTTLED_KEYS or ACCESSED_AND_THROTTLED_KEYS. Got \"${var.contributor_insights.mode}\"."
  }

  validation {
    condition     = length(setsubtract(var.contributor_insights.indexes, keys(var.global_indexes))) == 0
    error_message = "contributor_insights.indexes must be names from global_indexes. Got ${join(", ", var.contributor_insights.indexes)}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: read_throttles, write_throttles, system_errors; index_read_throttles and index_write_throttles with global_indexes; read_capacity and write_capacity (percent of max) with provisioned; replication_delay (milliseconds) with replicas; kinesis_delay (milliseconds) with kinesis_stream. disabled skips single keys, thresholds changes a value."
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
    condition = length(setsubtract(concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds)), concat(
      ["read_throttles", "write_throttles", "system_errors"],
      length(var.global_indexes) > 0 ? ["index_read_throttles", "index_write_throttles"] : [],
      var.capacity.mode == "provisioned" ? ["read_capacity", "write_capacity"] : [],
      length(var.replicas) > 0 && var.strong_consistency == null ? ["replication_delay"] : [],
      var.kinesis_stream == null ? [] : ["kinesis_delay"],
    ))) == 0
    error_message = "alarms.disabled or alarms.thresholds names an alarm that this table does not have. See the description of alarms. Got ${join(", ", distinct(concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds))))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold > 0, false)])
    error_message = "alarms.thresholds must be above 0. Got ${jsonencode(var.alarms.thresholds)}."
  }
}

variable "alerts" {
  description = "Messages about this table to an SNS topic, by your own label, off by default. events: deleted, backup_changed (point-in-time recovery), policy_changed and changed (all other settings, also by auto scaling); default all but changed. enabled = false pauses it. They need a CloudTrail trail in this Region. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["backup_changed", "deleted", "policy_changed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-dynamodb-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-dynamodb-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["backup_changed", "changed", "deleted", "policy_changed"])) == 0, false)])
    error_message = "alerts[*].events takes deleted, backup_changed, policy_changed and changed, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }
}

variable "items" {
  description = "Small and important items that belong to the infrastructure, such as a mapping, by your own label. Each is JSON from jsonencode({...}) with the keys of the table. Values are text, numbers, true or false, null, and lists or maps of these. Terraform sets these attributes back at each apply, and taking an entry away deletes the item. They are in the Terraform state: no secrets and no personal data."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for text in values(var.items) : can(keys(jsondecode(text)))])
    error_message = "Each entry of items must be one JSON object, from jsonencode({...}). Wrong: ${join(", ", [for label, text in var.items : label if !can(keys(jsondecode(text)))])}."
  }

  validation {
    condition     = alltrue([for text in values(var.items) : length(text) <= 300000])
    error_message = "items has an entry with more than 300,000 characters. AWS allows 400 KB for an item, and such data does not belong into Terraform."
  }

  validation {
    condition = alltrue([for text in values(var.items) : alltrue([for key in concat([var.partition_key], var.sort_key == null ? [] : [var.sort_key]) :
      try(can(regex(key.type == "S" ? "^\".+\"$" : key.type == "N" ? "^-?[0-9]" : "^$", jsonencode(jsondecode(text)[key.name]))), false)
    ])])
    error_message = "Each entry of items needs a value for ${join(" and ", concat([var.partition_key.name], var.sort_key == null ? [] : [var.sort_key.name]))}: text for type S, and a number without quotes for type N. Tables with a binary key take no items."
  }

  validation {
    condition     = length(distinct([for text in values(var.items) : try(jsonencode([jsondecode(text)[var.partition_key.name], var.sort_key == null ? null : jsondecode(text)[var.sort_key.name]]), text)])) == length(var.items)
    error_message = "Two entries of items have the same key. They would overwrite each other."
  }

  validation {
    condition     = alltrue(flatten([for text in values(var.items) : [for value in try(values(jsondecode(text)), []) : try([for part in value : !can(regex("^[\\[{]", jsonencode(part)))], [true])]]))
    error_message = "items takes lists and maps only one level deep. Let the app write items with deeper data, or keep that part as text with jsonencode."
  }
}
