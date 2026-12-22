variable "application" {
  description = "Application label: first part of the rendered name <application>-<environment>-<name> and the Application tag. Lowercase letters and digits with single hyphens, first a letter, no trailing hyphen (the DocumentDB identifier rules). Not sg (a security group name cannot start with sg-)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.application))
    error_message = "application is \"${var.application}\". Allowed: ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ (lowercase letters and digits, single hyphens, first a letter, no trailing hyphen)."
  }

  validation {
    condition     = var.application != "sg" && !startswith(var.application, "sg-")
    error_message = "application is ${jsonencode(var.application)}. Allowed: any value that is not sg and does not start with sg- (the rendered name would start with sg-, which AWS rejects for security groups)."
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
  description = "Component name: last part of the rendered name <application>-<environment>-<name>. Same character rules as application. The rendered name is at most 227 characters (alarm names append up to 28). Cluster identifiers above 63 characters and instance identifier bases above 57 are truncated with a hash (README, Naming)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.name))
    error_message = "name is \"${var.name}\". Allowed: ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ (lowercase letters and digits, single hyphens, first a letter, no trailing hyphen)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 227
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 227 (alarm names <rendered>-<key>_<n> append up to 28 characters to a limit of 255)."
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
  description = "ARN of the customer managed, symmetric KMS key (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT) that encrypts the cluster storage, instances, automated backups, snapshots and the audit and profiler log groups. Required. The key ARN only: the provider validates kms_key_id as an ARN, so key IDs and aliases are rejected. The key must be in the caller's account and the stack's Region. Create the key with security/kms at the root of your stack and pass its arn. Changing the key replaces the cluster."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f-]{36})$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN arn:<partition>:kms:<region>:<account>:key/<36-character key ID or mrk-<32 hex>>. Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "engine_version" {
  description = "Fully qualified DocumentDB engine version, 5.0.x or 8.0.x (for example 5.0.0 or 8.0.0). A short form such as 5.0 is rejected because AWS reads back the full version and the plan would never settle. A change is an outage; a major version change is not supported in place (allow_major_version_upgrade is fixed false)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^(5|8)\\.0\\.[0-9]+$", var.engine_version))
    error_message = "engine_version is \"${var.engine_version}\". Allowed: ^(5|8)\\.0\\.[0-9]+$, a fully qualified 5.0 or 8.0 version such as 5.0.0 or 8.0.0 (3.6 and 4.0 are not supported by this module)."
  }
}

variable "instance_class" {
  description = "Instance class of every instance in the cluster, for example db.r6g.large (default), db.r7g.large or db.t4g.medium. db.serverless and the NVMe-backed db.r6gd classes are not supported. Checked against the orderable classes for engine_version at plan."
  type        = string
  default     = "db.r6g.large"
  nullable    = false

  validation {
    condition     = can(regex("^db\\.[a-z0-9]+\\.[a-z0-9]+$", var.instance_class)) && var.instance_class != "db.serverless" && !startswith(var.instance_class, "db.r6gd.")
    error_message = "instance_class is \"${var.instance_class}\". Allowed: ^db\\.[a-z0-9]+\\.[a-z0-9]+$ (for example db.r6g.large), not db.serverless and not a db.r6gd (NVMe-backed) class."
  }
}

variable "master_username" {
  description = "Master user name: 1 to 63 letters and digits, first a letter. Required unless restore is set (a restored cluster keeps the snapshot's user; a non-null value that differs from it replaces the cluster). Changing it replaces the cluster."
  type        = string
  default     = null

  validation {
    condition     = var.master_username == null ? true : can(regex("^[A-Za-z][A-Za-z0-9]{0,62}$", var.master_username))
    error_message = "master_username is ${jsonencode(var.master_username)}. Allowed: 1 to 63 letters and digits, first a letter (^[A-Za-z][A-Za-z0-9]{0,62}$). Reserved words are rejected by AWS at apply."
  }

  validation {
    condition     = var.restore != null || var.master_username != null
    error_message = "master_username is null and restore is null. Allowed: a master_username when the cluster is created new; null only with restore set."
  }
}

variable "master_password" {
  description = "Master user password, ephemeral and sensitive: sent through the write-only master_password_wo argument and never stored in plan or state. 8 to 100 printable ASCII characters without / \" @ or space. Required when restore is null; must be null when restore is set (README, Restore). Bump master_password_version to rotate."
  type        = string
  default     = null
  ephemeral   = true
  sensitive   = true

  validation {
    condition     = var.master_password == null ? true : length(var.master_password) >= 8 && length(var.master_password) <= 100 && can(regex("^[!-~]+$", var.master_password)) && !can(regex("[/\"@]", var.master_password))
    error_message = "master_password is invalid (value not shown). Allowed: 8 to 100 printable ASCII characters without / \" @ or space."
  }

  validation {
    condition     = var.restore == null ? var.master_password != null : var.master_password == null
    error_message = "master_password is ${var.restore == null ? "null with restore = null" : "set with restore set"} (value not shown). Allowed: a master_password when the cluster is created new; null with restore (the restored cluster keeps the snapshot's password; to change it later set restore = null and pass master_password)."
  }
}

variable "master_password_version" {
  description = "Version of master_password, a whole number of at least 1 (default 1). Bump it to send a new master_password; Terraform cannot see a change in the write-only value itself."
  type        = number
  default     = 1
  nullable    = false

  validation {
    condition     = var.master_password_version >= 1 && floor(var.master_password_version) == var.master_password_version
    error_message = "master_password_version is ${var.master_password_version}. Allowed: a whole number of at least 1."
  }
}

variable "network" {
  description = "Caller-owned network. vpc_id is the VPC of the module security group. subnet_ids lists at least two private subnets of that VPC in at least two Availability Zones. ingress_security_group_ids lists the client security groups allowed to reach the cluster on TCP port; nothing else is allowed in and no egress rule is created. port is 1150 to 65535 (default 27017); changing it replaces the cluster."
  type = object({
    vpc_id                     = string
    subnet_ids                 = list(string)
    ingress_security_group_ids = optional(list(string), [])
    port                       = optional(number, 27017)
  })
  nullable = false

  validation {
    condition     = can(regex("^vpc-[0-9a-f]{8,17}$", var.network.vpc_id))
    error_message = "network.vpc_id is \"${var.network.vpc_id}\". Allowed: ^vpc-[0-9a-f]{8,17}$."
  }

  validation {
    condition     = length(var.network.subnet_ids) >= 2
    error_message = "network.subnet_ids has ${length(var.network.subnet_ids)} entries. Allowed: at least 2 subnets (a DocumentDB subnet group needs subnets in at least two Availability Zones)."
  }

  validation {
    condition     = alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "network.subnet_ids entries ${jsonencode([for id in var.network.subnet_ids : id if !can(regex("^subnet-[0-9a-f]{8,17}$", id))])} are invalid. Allowed: ^subnet-[0-9a-f]{8,17}$."
  }

  validation {
    condition     = length(distinct(var.network.subnet_ids)) == length(var.network.subnet_ids)
    error_message = "network.subnet_ids lists a subnet twice: ${jsonencode(var.network.subnet_ids)}. Allowed: each subnet once."
  }

  validation {
    condition     = alltrue([for id in var.network.ingress_security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "network.ingress_security_group_ids entries ${jsonencode([for id in var.network.ingress_security_group_ids : id if !can(regex("^sg-[0-9a-f]{8,17}$", id))])} are invalid. Allowed: ^sg-[0-9a-f]{8,17}$."
  }

  validation {
    condition     = length(distinct(var.network.ingress_security_group_ids)) == length(var.network.ingress_security_group_ids)
    error_message = "network.ingress_security_group_ids lists a group twice: ${jsonencode(var.network.ingress_security_group_ids)}. Allowed: each group once."
  }

  validation {
    condition     = var.network.port >= 1150 && var.network.port <= 65535 && floor(var.network.port) == var.network.port
    error_message = "network.port is ${var.network.port}. Allowed: a whole number from 1150 to 65535 (the provider rejects ports below 1150)."
  }
}

variable "ha" {
  description = "High availability. instance_count is 1 to 16 instances (default 3: one primary and two replicas that DocumentDB spreads over the subnet group's Availability Zones and fails over to). 1 has no failover target."
  type = object({
    instance_count = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.ha.instance_count >= 1 && var.ha.instance_count <= 16 && floor(var.ha.instance_count) == var.ha.instance_count
    error_message = "ha.instance_count is ${var.ha.instance_count}. Allowed: a whole number from 1 to 16 (one primary and up to 15 replicas)."
  }
}

variable "backup" {
  description = "Native DocumentDB automated backups (continuous, point-in-time recovery). retention_days 1 to 35 (default 7). preferred_window hh:mm-hh:mm UTC, at least 30 minutes and not overlapping maintenance.preferred_window (null lets AWS pick)."
  type = object({
    retention_days   = optional(number, 7)
    preferred_window = optional(string)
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

variable "deletion" {
  description = "Deletion safeguards, both on by default. protection = true makes terraform destroy fail until an apply sets it false. final_snapshot = true takes the snapshot <cluster_identifier>-final on delete; a second destroy of a cluster with the same name fails while that snapshot exists (README)."
  type = object({
    protection     = optional(bool, true)
    final_snapshot = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "maintenance" {
  description = "Maintenance. preferred_window ddd:hh:mm-ddd:hh:mm UTC with lowercase days, at least 30 minutes (null lets AWS pick). apply_immediately applies cluster and instance changes now instead of in the next window (default false)."
  type = object({
    preferred_window  = optional(string)
    apply_immediately = optional(bool, false)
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

variable "restore" {
  description = "Restore from a cluster snapshot instead of creating an empty cluster. snapshot_identifier is a snapshot name in this account and Region or a shared snapshot ARN. The snapshot keeps its master user and password (master_password must be null). null (default) creates a new cluster. Removing restore later does not replace the cluster."
  type = object({
    snapshot_identifier = string
  })
  default = null

  validation {
    condition     = var.restore == null ? true : can(regex("^((rds:)?[A-Za-z][A-Za-z0-9-]{0,254}|arn:aws[a-z-]*:rds:[a-z0-9-]+:[0-9]{12}:cluster-snapshot:(rds:)?[A-Za-z][A-Za-z0-9-]{0,254})$", var.restore.snapshot_identifier))
    error_message = "restore.snapshot_identifier is ${jsonencode(var.restore == null ? null : var.restore.snapshot_identifier)}. Allowed: a cluster snapshot name (letters, digits and hyphens, first a letter, optional rds: prefix) or a cluster snapshot ARN arn:<partition>:rds:<region>:<account>:cluster-snapshot:<name>."
  }
}

variable "tls" {
  description = "Minimum TLS for client connections, set as the tls cluster parameter: tls1.2+ (default), tls1.3+ or enabled (TLS 1.0 and later on 5.0; TLS 1.2 and later on 8.0). disabled is not accepted."
  type        = string
  default     = "tls1.2+"
  nullable    = false

  validation {
    condition     = contains(["enabled", "tls1.2+", "tls1.3+"], var.tls)
    error_message = "tls is \"${var.tls}\". Allowed values: enabled, tls1.2+, tls1.3+ (disabled is not accepted)."
  }
}

variable "logging" {
  description = "CloudWatch Logs exports. exports is a subset of audit and profiler (default [\"audit\"]); each exported type gets a module log group /aws/docdb/<cluster_identifier>/<type>, encrypted with kms_key_arn and created before the cluster. audit_events sets the audit_logs parameter: a comma-separated list of ddl, dml_read and dml_write, or all, or none (default ddl); audit must be exported exactly when audit_events is not none. profiler in exports sets the profiler parameter to enabled. retention_in_days is one of the log-group module values (default 365)."
  type = object({
    exports           = optional(set(string), ["audit"])
    audit_events      = optional(string, "ddl")
    retention_in_days = optional(number, 365)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(var.logging.exports, ["audit", "profiler"])) == 0
    error_message = "logging.exports has ${jsonencode(setsubtract(var.logging.exports, ["audit", "profiler"]))}. Allowed: a subset of audit, profiler."
  }

  validation {
    condition = contains(["all", "none"], var.logging.audit_events) || (
      length(split(",", var.logging.audit_events)) == length(distinct(split(",", var.logging.audit_events))) &&
      alltrue([for event in split(",", var.logging.audit_events) : contains(["ddl", "dml_read", "dml_write"], event)])
    )
    error_message = "logging.audit_events is \"${var.logging.audit_events}\". Allowed: all, none, or a comma-separated list without spaces or repeats of ddl, dml_read, dml_write (for example ddl,dml_write)."
  }

  validation {
    condition     = contains(var.logging.exports, "audit") == (var.logging.audit_events != "none")
    error_message = "logging.exports is ${jsonencode(var.logging.exports)} with audit_events = \"${var.logging.audit_events}\". Allowed: audit in exports with audit_events other than none, or audit not in exports with audit_events = none."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days is ${var.logging.retention_in_days}. Allowed: 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653."
  }
}

variable "parameters" {
  description = "Extra cluster parameter group parameters: name to value, applied at the next reboot (pending-reboot). tls, audit_logs and profiler are set by the module (tls and logging inputs) and rejected here."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setintersection([for key in keys(var.parameters) : lower(key)], ["tls", "audit_logs", "profiler"])) == 0
    error_message = "parameters keys ${jsonencode([for key in keys(var.parameters) : key if contains(["tls", "audit_logs", "profiler"], lower(key))])} are set by the module. Allowed: any parameter except tls (use tls), audit_logs (use logging.audit_events) and profiler (use logging.exports)."
  }

  validation {
    condition     = alltrue([for key, value in var.parameters : can(regex("^[A-Za-z][A-Za-z0-9_.-]{0,254}$", key)) && value != null])
    error_message = "parameters entries ${jsonencode([for key, value in var.parameters : key if !(can(regex("^[A-Za-z][A-Za-z0-9_.-]{0,254}$", key)) && value != null)])} are invalid. Allowed: names matching ^[A-Za-z][A-Za-z0-9_.-]{0,254}$ with a non-null value."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. thresholds overrides a default threshold by key. Keys: cpu_utilization, freeable_memory, connections_used_percent, free_local_storage, low_mem_throttled (one alarm per instance), replica_lag (cluster, only with ha.instance_count > 1), volume_bytes_used (cluster). Unknown keys fail."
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
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["cpu_utilization", "freeable_memory", "connections_used_percent", "free_local_storage", "low_mem_throttled", "replica_lag", "volume_bytes_used"])) == 0
    error_message = "alarms keys ${jsonencode(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["cpu_utilization", "freeable_memory", "connections_used_percent", "free_local_storage", "low_mem_throttled", "replica_lag", "volume_bytes_used"]))} in thresholds or disabled are unknown. Allowed: cpu_utilization, freeable_memory, connections_used_percent, free_local_storage, low_mem_throttled, replica_lag, volume_bytes_used."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : value >= 0])
    error_message = "alarms.thresholds ${jsonencode({ for key, value in var.alarms.thresholds : key => value if value < 0 })} are negative. Allowed: numbers >= 0."
  }
}
