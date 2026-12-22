variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag. Lowercase letters, digits and single hyphens; starts with a letter (the DB identifier must)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.application))
    error_message = "application is \"${var.application}\". Allowed: ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ (lowercase letters, digits and single hyphens, starting with a letter, no trailing hyphen)."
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
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>. The DB identifier is the rendered name; above 63 characters it is the first 57 characters (trailing hyphens trimmed), a hyphen and the first 5 hex characters of the MD5 of the rendered name. The rendered name is at most 256 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name))
    error_message = "name is \"${var.name}\". Allowed: ^[a-z0-9]+(-[a-z0-9]+)*$ (lowercase letters, digits and single hyphens, no leading or trailing hyphen)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 256
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 256 (the Name tag value limit)."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win. After the merge at most 46 keys; keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -; keys must not start with aws: or rds:."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags gives ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} keys after the merge with the 4 governance tags. Allowed: at most 46 (AWS allows 50 per resource; provider default_tags use the rest)."
  }

  validation {
    condition = alltrue([
      for key, value in var.tags :
      can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))
    ])
    error_message = "tags entries ${jsonencode([for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)))])} are invalid. Allowed: keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:") && !startswith(lower(key), "rds:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:") || startswith(lower(key), "rds:")])} use a reserved prefix. Allowed: keys that do not start with aws: or rds: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed symmetric KMS key (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT) that encrypts the DB storage, the RDS-managed master user secret, Performance Insights and the log groups. Required. Key ARN only (key/<uuid> or key/mrk-<32 hex>); key IDs and aliases are not accepted. The key must be in the caller's account, Region and partition. Create it with security/kms at the root of your stack and pass its arn; the README lists the key policy statements."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN arn:<partition>:kms:<region>:<account>:key/<uuid or mrk-32 hex>. Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN set as the permissions boundary of the enhanced-monitoring role. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn)) && length(var.permissions_boundary_arn) <= 2048
    error_message = "permissions_boundary_arn is \"${coalesce(var.permissions_boundary_arn, "null")}\". Allowed: null or an IAM policy ARN arn:<partition>:iam::<aws or account>:policy/<path><name>, at most 2048 characters."
  }
}

variable "network" {
  description = "Placement. subnet_ids: 2 to 20 unique subnet IDs in one VPC across at least 2 AZs (the module creates the DB subnet group from them). security_group_ids: at least 1 unique security group ID in the same VPC, none named default; the module creates no security group. port: listener port, 1150 to 65535."
  type = object({
    subnet_ids         = list(string)
    security_group_ids = list(string)
    port               = optional(number, 5432)
  })
  nullable = false

  validation {
    condition     = length(var.network.subnet_ids) >= 2 && length(var.network.subnet_ids) <= 20
    error_message = "network.subnet_ids has ${length(var.network.subnet_ids)} entries. Allowed: 2 to 20 (a DB subnet group spans at least 2 AZs and holds at most 20 subnets)."
  }

  validation {
    condition     = alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]+$", id))])
    error_message = "network.subnet_ids entries ${jsonencode([for id in var.network.subnet_ids : id if !can(regex("^subnet-[0-9a-f]+$", id))])} are invalid. Allowed: ^subnet-[0-9a-f]+$."
  }

  validation {
    condition     = length(distinct(var.network.subnet_ids)) == length(var.network.subnet_ids)
    error_message = "network.subnet_ids ${jsonencode(var.network.subnet_ids)} has duplicates. Allowed: unique subnet IDs."
  }

  validation {
    condition     = length(var.network.security_group_ids) >= 1
    error_message = "network.security_group_ids is empty. Allowed: at least one security group ID; the module creates none."
  }

  validation {
    condition     = alltrue([for id in var.network.security_group_ids : can(regex("^sg-[0-9a-f]+$", id))])
    error_message = "network.security_group_ids entries ${jsonencode([for id in var.network.security_group_ids : id if !can(regex("^sg-[0-9a-f]+$", id))])} are invalid. Allowed: ^sg-[0-9a-f]+$."
  }

  validation {
    condition     = length(distinct(var.network.security_group_ids)) == length(var.network.security_group_ids)
    error_message = "network.security_group_ids ${jsonencode(var.network.security_group_ids)} has duplicates. Allowed: unique security group IDs."
  }

  validation {
    condition     = var.network.port == null ? false : floor(var.network.port) == var.network.port && var.network.port >= 1150 && var.network.port <= 65535
    error_message = "network.port is ${coalesce(var.network.port, "null")}. Allowed: a whole number from 1150 to 65535."
  }
}

variable "ha" {
  description = "High availability. multi_az (default true) creates a Multi-AZ instance deployment with one standby that serves no reads. availability_zone pins a Single-AZ instance to one AZ of network.subnet_ids and must be null when multi_az is true. Changing availability_zone replaces the instance."
  type = object({
    multi_az          = optional(bool, true)
    availability_zone = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !(var.ha.multi_az && var.ha.availability_zone != null)
    error_message = "ha.multi_az is true and ha.availability_zone is \"${coalesce(var.ha.availability_zone, "null")}\". Allowed: availability_zone = null when multi_az = true (RDS places the standby)."
  }
}

variable "database" {
  description = "Engine and database. instance_class (for example db.t4g.medium) and engine_version (major 17 or major.minor 17.4) are required; changing the major version needs maintenance.allow_major_version_upgrade. master_username defaults to dbadmin; the password is always managed by RDS in Secrets Manager. db_name (null creates no initial database) is fixed at create. iam_authentication defaults to true. parameters maps a PostgreSQL parameter name to { value, apply_method (immediate or pending-reboot, default pending-reboot) }; rds.force_ssl is module-fixed to 1 and rejected here."
  type = object({
    instance_class     = string
    engine_version     = string
    master_username    = optional(string, "dbadmin")
    db_name            = optional(string, null)
    iam_authentication = optional(bool, true)
    parameters = optional(map(object({
      value        = string
      apply_method = optional(string, "pending-reboot")
    })), {})
  })
  nullable = false

  validation {
    condition     = can(regex("^[0-9]{2}(\\.[0-9]+)?$", var.database.engine_version))
    error_message = "database.engine_version is \"${var.database.engine_version}\". Allowed: ^[0-9]{2}(\\.[0-9]+)?$, a major version (17) or major.minor (17.4)."
  }

  validation {
    condition     = can(regex("^db\\.[a-z0-9-]+\\.[a-z0-9]+$", var.database.instance_class))
    error_message = "database.instance_class is \"${var.database.instance_class}\". Allowed: ^db\\.[a-z0-9-]+\\.[a-z0-9]+$ (for example db.t4g.medium, db.r7g.large)."
  }

  validation {
    condition     = var.database.master_username == null ? false : length(var.database.master_username) <= 16 && can(regex("^[a-zA-Z][a-zA-Z0-9_]*$", var.database.master_username))
    error_message = "database.master_username is \"${coalesce(var.database.master_username, "null")}\". Allowed: 1 to 16 characters, ^[a-zA-Z][a-zA-Z0-9_]*$."
  }

  validation {
    condition     = var.database.db_name == null ? true : length(var.database.db_name) <= 63 && can(regex("^[a-zA-Z][a-zA-Z0-9_]*$", var.database.db_name))
    error_message = "database.db_name is \"${coalesce(var.database.db_name, "null")}\". Allowed: null or 1 to 63 characters, ^[a-zA-Z][a-zA-Z0-9_]*$."
  }

  validation {
    condition     = !contains([for key in keys(var.database.parameters) : lower(key)], "rds.force_ssl")
    error_message = "database.parameters sets rds.force_ssl. Allowed: any parameter except rds.force_ssl, which the module fixes to 1 (TLS only)."
  }

  validation {
    condition     = alltrue([for parameter in values(var.database.parameters) : contains(["immediate", "pending-reboot"], parameter.apply_method)])
    error_message = "database.parameters entries ${jsonencode([for key, parameter in var.database.parameters : "${key}=${coalesce(parameter.apply_method, "null")}" if !contains(["immediate", "pending-reboot"], coalesce(parameter.apply_method, "null"))])} have an invalid apply_method. Allowed values: immediate, pending-reboot."
  }
}

variable "storage" {
  description = "Storage. type gp3 (default), io1 or io2. allocated in GiB: gp3 20 to 65536, io1 and io2 100 to 65536; it cannot shrink. max_allocated (default 100) turns storage autoscaling on up to that size; 0 turns it off; otherwise at least 10% above allocated and at most 65536. iops: gp3 only from allocated 400 (12000 to 64000); io1 and io2 required, 1000 to 256000, at least 0.5 per GiB of allocated and, with autoscaling on, of max_allocated; at most 50 per GiB for io1 and 500 per GiB for io2 (AWS allows io2 up to 1000 per GiB on Nitro instances; the module cannot tell Nitro from the class name and uses the non-Nitro bound). throughput (MiBps): gp3 only from allocated 400, 500 to 4000, and at most 0.25 MiBps per IOPS (iops null counts as the 12000 baseline). dedicated_log_volume needs io1 or io2."
  type = object({
    type                 = optional(string, "gp3")
    allocated            = optional(number, 20)
    max_allocated        = optional(number, 100)
    iops                 = optional(number, null)
    throughput           = optional(number, null)
    dedicated_log_volume = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["gp3", "io1", "io2"], var.storage.type)
    error_message = "storage.type is \"${var.storage.type}\". Allowed values: gp3, io1, io2."
  }

  validation {
    condition     = !contains(["gp3", "io1", "io2"], var.storage.type) ? true : floor(var.storage.allocated) == var.storage.allocated && var.storage.allocated >= (var.storage.type == "gp3" ? 20 : 100) && var.storage.allocated <= 65536
    error_message = "storage.allocated is ${var.storage.allocated} GiB for type ${var.storage.type}. Allowed: a whole number, gp3 20 to 65536, io1 and io2 100 to 65536."
  }

  validation {
    condition     = floor(var.storage.max_allocated) == var.storage.max_allocated && (var.storage.max_allocated == 0 || (var.storage.max_allocated >= ceil(var.storage.allocated * 1.1) && var.storage.max_allocated <= 65536))
    error_message = "storage.max_allocated is ${var.storage.max_allocated} with allocated ${var.storage.allocated}. Allowed: 0 (autoscaling off) or a whole number from ${ceil(var.storage.allocated * 1.1)} (10% above allocated) to 65536."
  }

  validation {
    condition = !contains(["gp3", "io1", "io2"], var.storage.type) ? true : (
      var.storage.type == "gp3"
      ? (var.storage.iops == null ? true : var.storage.allocated >= 400 && var.storage.iops >= 12000 && var.storage.iops <= 64000)
      : (var.storage.iops == null ? false : var.storage.iops >= 1000 && var.storage.iops <= 256000 && var.storage.iops >= 0.5 * var.storage.allocated && var.storage.iops <= (var.storage.type == "io1" ? 50 : 500) * var.storage.allocated)
    )
    error_message = "storage.iops is ${coalesce(var.storage.iops, "null")} for type ${var.storage.type} with allocated ${var.storage.allocated} GiB. Allowed: gp3 null, or 12000 to 64000 when allocated is at least 400; io1 and io2 required, 1000 to 256000 and at least 0.5 per GiB; io1 at most 50 per GiB, io2 at most 500 per GiB (the non-Nitro bound; the module cannot tell Nitro from the instance class)."
  }

  # With storage autoscaling on, the provisioned IOPS must still be at least 0.5 per GiB when the
  # storage has grown to max_allocated. The upper bound follows from the allocated check.
  validation {
    condition     = !contains(["io1", "io2"], var.storage.type) || var.storage.iops == null || var.storage.max_allocated == 0 || var.storage.iops < 0.5 * var.storage.allocated ? true : var.storage.iops >= 0.5 * var.storage.max_allocated
    error_message = "storage.iops is ${coalesce(var.storage.iops, "null")} for type ${var.storage.type} with max_allocated ${var.storage.max_allocated} GiB. Allowed: at least 0.5 IOPS per GiB of max_allocated (${ceil(0.5 * var.storage.max_allocated)}), so the ratio still holds after autoscaling, or max_allocated = 0."
  }

  validation {
    condition     = var.storage.throughput == null ? true : var.storage.type == "gp3" && var.storage.allocated >= 400 && var.storage.throughput >= 500 && var.storage.throughput <= 4000
    error_message = "storage.throughput is ${coalesce(var.storage.throughput, "null")} for type ${var.storage.type} with allocated ${var.storage.allocated} GiB. Allowed: null, or 500 to 4000 on gp3 when allocated is at least 400."
  }

  # gp3 throughput is capped at 0.25 MiBps per provisioned IOPS; without iops the gp3 baseline from
  # 400 GiB is 12000 IOPS.
  validation {
    condition     = var.storage.throughput == null || var.storage.type != "gp3" || var.storage.allocated < 400 || var.storage.throughput < 500 || var.storage.throughput > 4000 ? true : var.storage.throughput <= 0.25 * coalesce(var.storage.iops, 12000)
    error_message = "storage.throughput is ${coalesce(var.storage.throughput, "null")} MiBps with iops ${coalesce(var.storage.iops, "null (12000 baseline)")}. Allowed: at most 0.25 MiBps per IOPS (${0.25 * coalesce(var.storage.iops, 12000)} MiBps here); raise storage.iops or lower storage.throughput."
  }

  validation {
    condition     = !var.storage.dedicated_log_volume || contains(["io1", "io2"], var.storage.type)
    error_message = "storage.dedicated_log_volume is true with type ${var.storage.type}. Allowed: dedicated_log_volume = true only with io1 or io2."
  }
}

variable "backup" {
  description = "RDS automated backups (the native recovery path; no AWS Backup plan). retention_in_days 1 to 35, default 7 (0 would turn automated backups off and is rejected). window is the daily backup window hh24:mi-hh24:mi in UTC, at least 30 minutes, not overlapping maintenance.window on any day; null lets AWS pick."
  type = object({
    retention_in_days = optional(number, 7)
    window            = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = floor(var.backup.retention_in_days) == var.backup.retention_in_days && var.backup.retention_in_days >= 1 && var.backup.retention_in_days <= 35
    error_message = "backup.retention_in_days is ${var.backup.retention_in_days}. Allowed: a whole number from 1 to 35 (0 turns automated backups off)."
  }

  validation {
    condition     = var.backup.window == null ? true : can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup.window))
    error_message = "backup.window is \"${coalesce(var.backup.window, "null")}\". Allowed: null or hh24:mi-hh24:mi in UTC, for example 03:00-04:00."
  }

  validation {
    condition     = var.backup.window == null ? true : try((tonumber(substr(var.backup.window, 6, 2)) * 60 + tonumber(substr(var.backup.window, 9, 2)) - tonumber(substr(var.backup.window, 0, 2)) * 60 - tonumber(substr(var.backup.window, 3, 2)) + 1440) % 1440 >= 30, true)
    error_message = "backup.window \"${coalesce(var.backup.window, "null")}\" lasts ${try((tonumber(substr(var.backup.window, 6, 2)) * 60 + tonumber(substr(var.backup.window, 9, 2)) - tonumber(substr(var.backup.window, 0, 2)) * 60 - tonumber(substr(var.backup.window, 3, 2)) + 1440) % 1440, 0)} minutes. Allowed: at least 30 minutes."
  }

  # The daily backup window on each weekday against the weekly maintenance window; shifting the
  # maintenance window one week either way covers the week wrap.
  validation {
    condition = var.backup.window == null || local.maintenance_window_minutes == null ? true : try(alltrue([
      for backup in [{
        start    = tonumber(substr(var.backup.window, 0, 2)) * 60 + tonumber(substr(var.backup.window, 3, 2))
        duration = (tonumber(substr(var.backup.window, 6, 2)) * 60 + tonumber(substr(var.backup.window, 9, 2)) - tonumber(substr(var.backup.window, 0, 2)) * 60 - tonumber(substr(var.backup.window, 3, 2)) + 1440) % 1440
        }] : !anytrue(flatten([
          for day in range(7) : [
            for shift in [-10080, 0, 10080] :
            day * 1440 + backup.start < local.maintenance_window_minutes[0] + shift + local.maintenance_window_minutes[2] &&
            local.maintenance_window_minutes[0] + shift < day * 1440 + backup.start + backup.duration
          ]
      ]))
    ]), true)
    error_message = "backup.window \"${coalesce(var.backup.window, "null")}\" overlaps maintenance.window \"${coalesce(var.maintenance.window, "null")}\" on at least one day. Allowed: a daily backup window that does not overlap the weekly maintenance window."
  }
}

variable "maintenance" {
  description = "Maintenance and upgrades. window is the weekly maintenance window ddd:hh24:mi-ddd:hh24:mi in UTC with lowercase days (mon to sun), at least 30 minutes, not overlapping backup.window; null lets AWS pick. auto_minor_version_upgrade (default true), allow_major_version_upgrade (default false), apply_immediately (default false: changes wait for the window). extended_support (default false) opts into RDS Extended Support, which is charged, after the major version's end of standard support."
  type = object({
    window                      = optional(string, null)
    auto_minor_version_upgrade  = optional(bool, true)
    allow_major_version_upgrade = optional(bool, false)
    apply_immediately           = optional(bool, false)
    extended_support            = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.maintenance.window == null ? true : can(regex("^(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]-(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]$", var.maintenance.window))
    error_message = "maintenance.window is \"${coalesce(var.maintenance.window, "null")}\". Allowed: null or ddd:hh24:mi-ddd:hh24:mi in UTC with lowercase days mon to sun, for example sun:05:00-sun:06:00."
  }

  validation {
    condition     = var.maintenance.window == null ? true : try((index(local.weekdays, substr(var.maintenance.window, 10, 3)) * 1440 + tonumber(substr(var.maintenance.window, 14, 2)) * 60 + tonumber(substr(var.maintenance.window, 17, 2)) - index(local.weekdays, substr(var.maintenance.window, 0, 3)) * 1440 - tonumber(substr(var.maintenance.window, 4, 2)) * 60 - tonumber(substr(var.maintenance.window, 7, 2)) + 10080) % 10080 >= 30, true)
    error_message = "maintenance.window \"${coalesce(var.maintenance.window, "null")}\" lasts ${try((index(local.weekdays, substr(var.maintenance.window, 10, 3)) * 1440 + tonumber(substr(var.maintenance.window, 14, 2)) * 60 + tonumber(substr(var.maintenance.window, 17, 2)) - index(local.weekdays, substr(var.maintenance.window, 0, 3)) * 1440 - tonumber(substr(var.maintenance.window, 4, 2)) * 60 - tonumber(substr(var.maintenance.window, 7, 2)) + 10080) % 10080, 0)} minutes. Allowed: at least 30 minutes."
  }
}

variable "logging" {
  description = "PostgreSQL log exports to CloudWatch Logs. exports: a non-empty subset of postgresql, upgrade and iam-db-auth-error (default postgresql and upgrade); iam-db-auth-error needs database.iam_authentication. One log group /aws/rds/instance/<identifier>/<type> per export, encrypted with kms_key_arn and created before the instance. retention_in_days (default 90) is one of the CloudWatch Logs values; 0 never expires."
  type = object({
    exports           = optional(set(string), ["postgresql", "upgrade"])
    retention_in_days = optional(number, 90)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.logging.exports == null ? false : length(var.logging.exports) > 0 && length(setsubtract(var.logging.exports, ["postgresql", "upgrade", "iam-db-auth-error"])) == 0
    error_message = "logging.exports is ${jsonencode(var.logging.exports)}. Allowed: a non-empty subset of postgresql, upgrade, iam-db-auth-error."
  }

  validation {
    condition     = var.logging.exports == null ? true : !contains(var.logging.exports, "iam-db-auth-error") || var.database.iam_authentication
    error_message = "logging.exports includes iam-db-auth-error with database.iam_authentication = false. Allowed: iam-db-auth-error only when IAM database authentication is on."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days is ${var.logging.retention_in_days}. Allowed: 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653."
  }
}

variable "monitoring" {
  description = "Monitoring. enhanced_interval in seconds (0, 1, 5, 10, 15, 30, 60; default 60; 0 turns Enhanced Monitoring and its role off). performance_insights_enabled (default true) encrypts with kms_key_arn; performance_insights_retention_in_days 7 (default), 31 times 1 to 23, or 731, and 7 when Performance Insights is off. database_insights_mode standard (default) or advanced; advanced needs Performance Insights and a retention of at least 465 days."
  type = object({
    enhanced_interval                      = optional(number, 60)
    performance_insights_enabled           = optional(bool, true)
    performance_insights_retention_in_days = optional(number, 7)
    database_insights_mode                 = optional(string, "standard")
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 5, 10, 15, 30, 60], var.monitoring.enhanced_interval)
    error_message = "monitoring.enhanced_interval is ${var.monitoring.enhanced_interval}. Allowed values: 0, 1, 5, 10, 15, 30, 60."
  }

  validation {
    condition     = contains(concat([7, 731], [for n in range(1, 24) : 31 * n]), var.monitoring.performance_insights_retention_in_days)
    error_message = "monitoring.performance_insights_retention_in_days is ${var.monitoring.performance_insights_retention_in_days}. Allowed: 7, 31 times 1 to 23 (31, 62, ... 713), or 731."
  }

  validation {
    condition     = contains(["standard", "advanced"], var.monitoring.database_insights_mode)
    error_message = "monitoring.database_insights_mode is \"${var.monitoring.database_insights_mode}\". Allowed values: standard, advanced."
  }

  validation {
    condition     = var.monitoring.database_insights_mode != "advanced" || (var.monitoring.performance_insights_enabled && var.monitoring.performance_insights_retention_in_days >= 465)
    error_message = "monitoring.database_insights_mode is advanced with performance_insights_enabled = ${var.monitoring.performance_insights_enabled} and retention ${var.monitoring.performance_insights_retention_in_days} days. Allowed: advanced only with Performance Insights on and a retention of 465 to 713 (31 times 15 to 23) or 731 days."
  }

  validation {
    condition     = var.monitoring.performance_insights_enabled || var.monitoring.performance_insights_retention_in_days == 7
    error_message = "monitoring.performance_insights_enabled is false with performance_insights_retention_in_days ${var.monitoring.performance_insights_retention_in_days}. Allowed: retention 7 (the default) when Performance Insights is off."
  }
}

variable "protection" {
  description = "Deletion safeguards. deletion_protection (default true) blocks DeleteDBInstance; to destroy, apply false first (with maintenance.apply_immediately or after the change is applied), then destroy. skip_final_snapshot (default false) keeps a final snapshot named final_snapshot_identifier, default <identifier>-final (1 to 255 characters, starts with a letter, letters, digits and single hyphens, no trailing hyphen). delete_automated_backups (default false) keeps automated backups after deletion for their retention period."
  type = object({
    deletion_protection       = optional(bool, true)
    skip_final_snapshot       = optional(bool, false)
    final_snapshot_identifier = optional(string, null)
    delete_automated_backups  = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.protection.final_snapshot_identifier == null ? true : length(var.protection.final_snapshot_identifier) <= 255 && can(regex("^[A-Za-z]([A-Za-z0-9]|-[A-Za-z0-9])*$", var.protection.final_snapshot_identifier))
    error_message = "protection.final_snapshot_identifier is \"${coalesce(var.protection.final_snapshot_identifier, "null")}\". Allowed: null or 1 to 255 letters, digits and hyphens, starting with a letter, with no two consecutive hyphens and no trailing hyphen."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. thresholds overrides a default threshold by key. Keys: cpu_utilization, free_storage_space, freeable_memory, database_connections (created only when its threshold is set), read_latency, write_latency, maximum_used_transaction_ids. sns_topic_arn receives alarm and OK notifications."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(keys(var.alarms.thresholds), local.alarm_keys)) == 0
    error_message = "alarms.thresholds has unknown keys ${jsonencode(setsubtract(keys(var.alarms.thresholds), local.alarm_keys))}. Allowed keys: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = length(setsubtract(var.alarms.disabled, local.alarm_keys)) == 0
    error_message = "alarms.disabled has unknown keys ${jsonencode(setsubtract(var.alarms.disabled, local.alarm_keys))}. Allowed keys: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : value == null ? false : value >= 0])
    error_message = "alarms.thresholds values must be numbers of at least 0. Invalid keys: ${jsonencode([for key, value in var.alarms.thresholds : key if value == null ? true : value < 0])}."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN arn:<partition>:sns:<region>:<account>:<topic>."
  }
}
