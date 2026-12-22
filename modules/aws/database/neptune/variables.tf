variable "application" {
  description = "Application label: first part of the rendered name <application>-<environment>-<name> and the Application tag. Lowercase letters and digits with single hyphens, first a letter, no trailing hyphen (the Neptune identifier rules)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.application))
    error_message = "application is \"${var.application}\". Allowed: ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ (lowercase letters and digits, single hyphens, first a letter, no trailing hyphen)."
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
  description = "Component name: last part of the rendered name <application>-<environment>-<name>. Same character rules as application. The rendered name is at most 236 characters (alarm names append up to 19 characters to a limit of 255). Cluster and instance identifiers longer than 63 characters are truncated with a hash (README)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.name))
    error_message = "name is \"${var.name}\". Allowed: ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ (lowercase letters and digits, single hyphens, first a letter, no trailing hyphen)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 236
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 236 (alarm names append up to 19 characters to a limit of 255)."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource. At most 46 entries; keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -; no aws: prefix; keys unique ignoring case and not a case variant of Application, Environment, Name or ManagedBy. Governance tags are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} distinct keys with the 4 governance tags. Allowed: at most 46 (AWS allows 50 tags per resource; leave room for the stack's default_tags)."
  }

  validation {
    condition = alltrue([
      for key, value in var.tags :
      can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))
    ])
    error_message = "tags entries ${jsonencode([for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)))])} are invalid. Allowed: keys of 1 to 128 and values of 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }

  validation {
    condition     = length(distinct([for key in keys(var.tags) : lower(key)])) == length(var.tags)
    error_message = "tags keys ${jsonencode(keys(var.tags))} repeat a key ignoring case. Allowed: keys unique ignoring case."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !contains(["application", "environment", "name", "managedby"], lower(key)) || contains(["Application", "Environment", "Name", "ManagedBy"], key)])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if contains(["application", "environment", "name", "managedby"], lower(key)) && !contains(["Application", "Environment", "Name", "ManagedBy"], key)])} differ only by case from a governance tag. Allowed: Application, Environment, Name and ManagedBy spelled exactly (they are overwritten) or other keys."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed, symmetric KMS key (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT) that encrypts the cluster storage, automated backups, snapshots and every exported log group. Required. The key ARN only: key IDs and aliases are rejected. The key must be enabled and in the caller's account; a multi-Region (mrk-) key is used as a single-Region key. Create the key with security/kms at the root of your stack and pass its arn. Changing the key replaces the cluster."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN arn:<partition>:kms:<region>:<account>:key/<key ID or mrk-<32 hex>>. Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "network" {
  description = "Caller-owned network. subnets maps a stable label (^[a-z][a-z0-9-]*$) to a subnet ID; at least two subnets, all in one VPC and in at least two Availability Zones. security_group_ids lists one or more caller-owned security groups in the same VPC. The module creates no subnet or security group."
  type = object({
    subnets            = map(string)
    security_group_ids = list(string)
  })
  nullable = false

  validation {
    condition     = length(var.network.subnets) >= 2
    error_message = "network.subnets has ${length(var.network.subnets)} entries. Allowed: at least 2 subnets (a Neptune subnet group needs subnets in at least two Availability Zones)."
  }

  validation {
    condition     = alltrue([for label in keys(var.network.subnets) : can(regex("^[a-z][a-z0-9-]*$", label))])
    error_message = "network.subnets labels ${jsonencode([for label in keys(var.network.subnets) : label if !can(regex("^[a-z][a-z0-9-]*$", label))])} are invalid. Allowed: ^[a-z][a-z0-9-]*$."
  }

  validation {
    condition     = alltrue([for id in values(var.network.subnets) : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "network.subnets IDs ${jsonencode([for id in values(var.network.subnets) : id if !can(regex("^subnet-[0-9a-f]{8,17}$", id))])} are invalid. Allowed: ^subnet-[0-9a-f]{8,17}$."
  }

  validation {
    condition     = length(distinct(values(var.network.subnets))) == length(var.network.subnets)
    error_message = "network.subnets lists the same subnet ID under two labels: ${jsonencode(values(var.network.subnets))}. Allowed: each subnet once."
  }

  validation {
    condition     = length(var.network.security_group_ids) >= 1
    error_message = "network.security_group_ids is empty. Allowed: at least one caller-owned security group ID (an empty list would attach the VPC default group)."
  }

  validation {
    condition     = alltrue([for id in var.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "network.security_group_ids entries ${jsonencode([for id in var.network.security_group_ids : id if !can(regex("^sg-[0-9a-f]{8,17}$", id))])} are invalid. Allowed: ^sg-[0-9a-f]{8,17}$."
  }

  validation {
    condition     = length(distinct(var.network.security_group_ids)) == length(var.network.security_group_ids)
    error_message = "network.security_group_ids lists a group twice: ${jsonencode(var.network.security_group_ids)}. Allowed: each group once."
  }
}

variable "database" {
  description = "Engine settings. engine_version is required: a full Neptune engine version such as 1.4.5.0 (^1\\.[0-9]+\\.[0-9]+\\.[0-9]+$). port is the listener port (default 8182; a whole number from 1150 to 65535). Changing port replaces the cluster."
  type = object({
    engine_version = string
    port           = optional(number, 8182)
  })
  nullable = false

  validation {
    condition     = var.database.engine_version == null ? false : can(regex("^1\\.[0-9]+\\.[0-9]+\\.[0-9]+$", var.database.engine_version))
    error_message = "database.engine_version is ${jsonencode(var.database.engine_version)}. Allowed: a full Neptune engine version matching ^1\\.[0-9]+\\.[0-9]+\\.[0-9]+$, for example 1.4.5.0."
  }

  validation {
    condition     = var.database.port == null ? false : var.database.port >= 1150 && var.database.port <= 65535 && floor(var.database.port) == var.database.port
    error_message = "database.port is ${var.database.port == null ? "null" : var.database.port}. Allowed: a whole number from 1150 to 65535 (default 8182)."
  }
}

variable "capacity" {
  description = "Instance capacity. instance_class is db.serverless (Neptune Serverless, default; needs engine_version 1.2.0.1 or later) or a provisioned class such as db.r6g.large; every module instance uses it. serverless sets the scaling range in NCUs (min_capacity 1 to 128, default 1; max_capacity 2.5 to 128, default 16; min_capacity <= max_capacity) and is allowed only with db.serverless. null (default) uses 1 to 16 with db.serverless."
  type = object({
    instance_class = optional(string, "db.serverless")
    serverless = optional(object({
      min_capacity = optional(number, 1)
      max_capacity = optional(number, 16)
    }))
  })
  default  = {}
  nullable = false

  validation {
    condition     = can(regex("^db\\.(serverless|[a-z][a-z0-9]*\\.[0-9a-z]+)$", var.capacity.instance_class))
    error_message = "capacity.instance_class is ${jsonencode(var.capacity.instance_class)}. Allowed: db.serverless or a provisioned Neptune class matching ^db\\.[a-z][a-z0-9]*\\.[0-9a-z]+$ (for example db.r6g.large, db.r7i.xlarge, db.t4g.medium)."
  }

  validation {
    condition     = var.capacity.serverless == null || var.capacity.instance_class == "db.serverless"
    error_message = "capacity.serverless is ${jsonencode(var.capacity.serverless)} with capacity.instance_class = ${jsonencode(var.capacity.instance_class)}. Allowed: serverless only with instance_class = \"db.serverless\"; leave it null with a provisioned class."
  }

  validation {
    condition = var.capacity.instance_class != "db.serverless" || try(
      tonumber(split(".", var.database.engine_version)[0]) * 1000000000 + tonumber(split(".", var.database.engine_version)[1]) * 1000000 + tonumber(split(".", var.database.engine_version)[2]) * 1000 + tonumber(split(".", var.database.engine_version)[3]) >= 1002000001,
      true
    )
    error_message = "capacity.instance_class is db.serverless with database.engine_version = ${jsonencode(var.database.engine_version)}. Allowed: db.serverless only with engine_version 1.2.0.1 or later; use a provisioned class on older engines."
  }

  validation {
    condition     = var.capacity.serverless == null ? true : var.capacity.serverless.min_capacity != null && var.capacity.serverless.min_capacity >= 1 && var.capacity.serverless.min_capacity <= 128
    error_message = "capacity.serverless.min_capacity is ${jsonencode(try(var.capacity.serverless.min_capacity, null))}. Allowed: a number from 1.0 to 128 NCUs."
  }

  validation {
    condition     = var.capacity.serverless == null ? true : var.capacity.serverless.max_capacity != null && var.capacity.serverless.max_capacity >= 2.5 && var.capacity.serverless.max_capacity <= 128
    error_message = "capacity.serverless.max_capacity is ${jsonencode(try(var.capacity.serverless.max_capacity, null))}. Allowed: a number from 2.5 to 128 NCUs."
  }

  validation {
    condition     = var.capacity.serverless == null ? true : try(var.capacity.serverless.min_capacity <= var.capacity.serverless.max_capacity, true)
    error_message = "capacity.serverless has min_capacity = ${jsonencode(try(var.capacity.serverless.min_capacity, null))} and max_capacity = ${jsonencode(try(var.capacity.serverless.max_capacity, null))}. Allowed: min_capacity <= max_capacity."
  }
}

variable "ha" {
  description = "High availability. multi_az = true (default) needs reader_count >= 1; multi_az = false needs reader_count = 0 (a single writer). reader_count is 0 to 15 readers (i2..iN), placed round-robin over the sorted subnet Availability Zones after the writer i1. reader_promotion_tier (0 to 15) is the failover priority of the readers; the writer has tier 0."
  type = object({
    multi_az              = optional(bool, true)
    reader_count          = optional(number, 1)
    reader_promotion_tier = optional(number, 1)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.ha.reader_count >= 0 && var.ha.reader_count <= 15 && floor(var.ha.reader_count) == var.ha.reader_count
    error_message = "ha.reader_count is ${var.ha.reader_count}. Allowed: a whole number from 0 to 15 (Neptune allows 15 read replicas per cluster)."
  }

  validation {
    condition     = var.ha.reader_promotion_tier >= 0 && var.ha.reader_promotion_tier <= 15 && floor(var.ha.reader_promotion_tier) == var.ha.reader_promotion_tier
    error_message = "ha.reader_promotion_tier is ${var.ha.reader_promotion_tier}. Allowed: a whole number from 0 to 15."
  }

  validation {
    condition     = var.ha.multi_az ? var.ha.reader_count >= 1 : var.ha.reader_count == 0
    error_message = "ha.multi_az is ${var.ha.multi_az} with ha.reader_count = ${var.ha.reader_count}. Allowed: multi_az = true with reader_count >= 1 (a reader in another AZ to fail over to); multi_az = false with reader_count = 0."
  }
}

variable "backup" {
  description = "Native Neptune automated backups (continuous, point-in-time recovery). retention_days 1 to 35 (default 7). preferred_window hh:mm-hh:mm UTC, at least 30 minutes (null lets AWS pick). copy_tags_to_snapshot copies cluster tags to snapshots. skip_final_snapshot = false (default) takes the final snapshot <cluster_identifier>-final on delete. Automated backups are deleted with the cluster."
  type = object({
    retention_days        = optional(number, 7)
    preferred_window      = optional(string)
    copy_tags_to_snapshot = optional(bool, true)
    skip_final_snapshot   = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.backup.retention_days >= 1 && var.backup.retention_days <= 35 && floor(var.backup.retention_days) == var.backup.retention_days
    error_message = "backup.retention_days is ${var.backup.retention_days}. Allowed: a whole number from 1 to 35."
  }

  validation {
    condition     = var.backup.preferred_window == null ? true : can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup.preferred_window))
    error_message = "backup.preferred_window is ${jsonencode(var.backup.preferred_window)}. Allowed: null or hh:mm-hh:mm in UTC, for example 03:00-04:00."
  }

  validation {
    condition = var.backup.preferred_window == null ? true : try(
      (
        1440 + tonumber(substr(var.backup.preferred_window, 6, 2)) * 60 + tonumber(substr(var.backup.preferred_window, 9, 2)) -
        tonumber(substr(var.backup.preferred_window, 0, 2)) * 60 - tonumber(substr(var.backup.preferred_window, 3, 2))
      ) % 1440 >= 30,
      true
    )
    error_message = "backup.preferred_window is ${jsonencode(var.backup.preferred_window)}. Allowed: a window of at least 30 minutes."
  }
}

variable "protection" {
  description = "Deletion protection, on by default: terraform destroy fails with an AWS error until a prior apply sets deletion_protection = false."
  type = object({
    deletion_protection = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "maintenance" {
  description = "Maintenance. preferred_window ddd:hh:mm-ddd:hh:mm UTC with lowercase days, at least 30 minutes (null lets AWS pick); set on the cluster and every instance. auto_minor_version_upgrade (instances) applies minor versions in the window. allow_major_version_upgrade must be true for a major engine_version change. apply_immediately applies changes now instead of in the next window."
  type = object({
    preferred_window            = optional(string)
    auto_minor_version_upgrade  = optional(bool, true)
    allow_major_version_upgrade = optional(bool, false)
    apply_immediately           = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.maintenance.preferred_window == null ? true : can(regex("^(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]-(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]$", var.maintenance.preferred_window))
    error_message = "maintenance.preferred_window is ${jsonencode(var.maintenance.preferred_window)}. Allowed: null or ddd:hh:mm-ddd:hh:mm in UTC with lowercase days, for example sun:04:00-sun:05:00."
  }

  validation {
    condition = var.maintenance.preferred_window == null ? true : try(
      (
        10080 + index(["mon", "tue", "wed", "thu", "fri", "sat", "sun"], substr(var.maintenance.preferred_window, 10, 3)) * 1440 +
        tonumber(substr(var.maintenance.preferred_window, 14, 2)) * 60 + tonumber(substr(var.maintenance.preferred_window, 17, 2)) -
        index(["mon", "tue", "wed", "thu", "fri", "sat", "sun"], substr(var.maintenance.preferred_window, 0, 3)) * 1440 -
        tonumber(substr(var.maintenance.preferred_window, 4, 2)) * 60 - tonumber(substr(var.maintenance.preferred_window, 7, 2))
      ) % 10080 >= 30,
      true
    )
    error_message = "maintenance.preferred_window is ${jsonencode(var.maintenance.preferred_window)}. Allowed: a window of at least 30 minutes."
  }
}

variable "access" {
  description = "Client access. iam_database_authentication turns on IAM database authentication (default true; the Neptune default is off). With it on, consumer_policy_json carries read and write identity policies for the cluster. Changing it restarts the engine. TLS 1.2 is always enforced by Neptune; there is no TLS input."
  type = object({
    iam_database_authentication = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "associated_roles" {
  description = "Caller-owned IAM roles to associate with the cluster, for example the S3 bulk loader role: stable key (^[a-z][a-z0-9_]{0,63}$) to IAM role ARN. Each role trusts rds.amazonaws.com. The module creates no role."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key, arn in var.associated_roles : can(regex("^[a-z][a-z0-9_]{0,63}$", key)) && can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", arn))])
    error_message = "associated_roles entries ${jsonencode([for key, arn in var.associated_roles : key if !(can(regex("^[a-z][a-z0-9_]{0,63}$", key)) && can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", arn)))])} are invalid. Allowed: keys matching ^[a-z][a-z0-9_]{0,63}$ and values an IAM role ARN arn:<partition>:iam::<account>:role/<path><name>."
  }

  validation {
    condition     = length(distinct(values(var.associated_roles))) == length(var.associated_roles)
    error_message = "associated_roles lists the same role ARN under two keys: ${jsonencode(values(var.associated_roles))}. Allowed: each role once."
  }
}

variable "logging" {
  description = "CloudWatch Logs exports. exports is a subset of audit and slowquery (default [\"audit\"]; [] exports nothing). slowquery also sets neptune_enable_slow_query_log = info. One module log group per type (/aws/neptune/<cluster_identifier>/<type>), encrypted with kms_key_arn, created before the cluster. retention_in_days from the log-group module's list (default 90)."
  type = object({
    exports           = optional(set(string), ["audit"])
    retention_in_days = optional(number, 90)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.logging.exports != null && length(setsubtract(var.logging.exports, ["audit", "slowquery"])) == 0
    error_message = "logging.exports is ${jsonencode(var.logging.exports)}. Allowed: a subset of audit, slowquery."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days is ${var.logging.retention_in_days}. Allowed: 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653."
  }
}

variable "parameters" {
  description = "Extra cluster parameters: name to value. Allowed names: neptune_query_timeout (milliseconds, 10 to 2147483647; static, applied at the next reboot) and neptune_slow_query_log_threshold (milliseconds; dynamic). neptune_enable_audit_log and neptune_enable_slow_query_log are set by the module."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setsubtract(keys(var.parameters), ["neptune_query_timeout", "neptune_slow_query_log_threshold"])) == 0
    error_message = "parameters keys ${jsonencode(setsubtract(keys(var.parameters), ["neptune_query_timeout", "neptune_slow_query_log_threshold"]))} are not allowed. Allowed: neptune_query_timeout, neptune_slow_query_log_threshold."
  }

  validation {
    condition = alltrue([
      for key, value in var.parameters : try(can(regex("^[0-9]{1,10}$", value)) && tonumber(value) >= (key == "neptune_query_timeout" ? 10 : 1) && tonumber(value) <= 2147483647, false)
    ])
    error_message = "parameters values ${jsonencode(var.parameters)} are invalid. Allowed: whole numbers of milliseconds; neptune_query_timeout 10 to 2147483647, neptune_slow_query_log_threshold 1 to 2147483647."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. thresholds overrides a default threshold by key. Keys: cpu_utilization, freeable_memory, volume_bytes_left, replica_lag (reader_count >= 1), ncu_utilization (db.serverless), main_request_queue; a key that does not apply to the cluster is rejected in thresholds and disabled."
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
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["cpu_utilization", "freeable_memory", "volume_bytes_left", "replica_lag", "ncu_utilization", "main_request_queue"])) == 0
    error_message = "alarms keys ${jsonencode(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["cpu_utilization", "freeable_memory", "volume_bytes_left", "replica_lag", "ncu_utilization", "main_request_queue"]))} in thresholds or disabled are unknown. Allowed: cpu_utilization, freeable_memory, volume_bytes_left, replica_lag, ncu_utilization, main_request_queue."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : value >= 0])
    error_message = "alarms.thresholds ${jsonencode({ for key, value in var.alarms.thresholds : key => value if value < 0 })} are negative. Allowed: numbers >= 0."
  }

  validation {
    condition = length(setintersection(setunion(keys(var.alarms.thresholds), var.alarms.disabled), concat(
      var.capacity.instance_class == "db.serverless" ? [] : ["ncu_utilization"],
      var.ha.reader_count >= 1 ? [] : ["replica_lag"],
    ))) == 0
    error_message = "alarms keys ${jsonencode(setintersection(setunion(keys(var.alarms.thresholds), var.alarms.disabled), concat(var.capacity.instance_class == "db.serverless" ? [] : ["ncu_utilization"], var.ha.reader_count >= 1 ? [] : ["replica_lag"])))} in thresholds or disabled do not apply to this cluster (instance_class ${var.capacity.instance_class}, reader_count ${var.ha.reader_count}). Allowed: ncu_utilization only with db.serverless, replica_lag only with reader_count >= 1."
  }
}
