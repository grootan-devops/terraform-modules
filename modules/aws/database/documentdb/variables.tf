variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. Cannot change for a running cluster."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. Cannot change for a running cluster."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. Cannot change for a running cluster."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 100
    error_message = "The name <application>-<environment>-<name> must be at most 100 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "cluster_name" {
  description = "Own name of the cluster, for when <application>-<environment>-<name> is too long. AWS allows 63 characters, and the label of each instance is added to it. It is part of the host names. Cannot change for a running cluster."
  type        = string
  default     = null

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", coalesce(var.cluster_name, local.rendered_name)))
    error_message = "The cluster name \"${coalesce(var.cluster_name, local.rendered_name)}\" must start with a lowercase letter and have only lowercase letters, digits and single -, not at the end. Change application and name, or set cluster_name."
  }

  validation {
    condition     = alltrue([for suffix in concat([""], [for label in keys(var.instances) : "-${label}"]) : length("${coalesce(var.cluster_name, local.rendered_name)}${suffix}") <= 63])
    error_message = "AWS allows 63 characters for the name of a cluster or instance. The cluster name \"${coalesce(var.cluster_name, local.rendered_name)}\" has ${length(coalesce(var.cluster_name, local.rendered_name))}, and each label in instances is added to it. Set cluster_name to a shorter name, or use shorter labels."
  }
}

variable "tags" {
  description = "Additional tags of all resources. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries, because AWS allows 50 and the module adds 4. Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags must not use keys that start with aws:. Got ${join(", ", keys(var.tags))}."
  }
}

variable "engine_version" {
  description = "Version of DocumentDB with all three parts: 8.0.3 is the newest line, and 5.0.0 the one that AWS supports the longest (LTS). 5.0.0 or newer. A higher version starts the upgrade, with an outage. AWS installs patches by itself, and never a new version."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{1,3}([.][0-9]{1,3}){2}$", var.engine_version))
    error_message = "engine_version must have three numbers, such as 8.0.3. Got \"${var.engine_version}\"."
  }

  validation {
    condition     = try(tonumber(split(".", var.engine_version)[0]) >= 5, true)
    error_message = "engine_version must be 5.0.0 or newer. AWS ended the support of 3.6, and 4.0 has no serverless, vector search and I/O-Optimized storage. Got \"${var.engine_version}\"."
  }
}

variable "updates" {
  description = "immediately: change the cluster and its instances at once, for example a new instance_class, with a short outage; false (default) waits for the maintenance window. allow_major: allows the step to a new major version, such as from 5.0 to 8.0, which AWS refuses without it. There is no way back, and it does not work in a global database."
  type = object({
    immediately = optional(bool, false)
    allow_major = optional(bool, false)
  })
  default  = {}
  nullable = false
}

variable "instance_class" {
  description = "Size of the instances: db.serverless, or a fixed size such as db.r8g.large. db.t3.medium and db.t4g.medium are for tests. r6gd has a fast local disk, for data that does not fit into memory. You pay for each instance and hour, also without traffic."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex(local.instance_class_pattern, var.instance_class))
    error_message = "instance_class must be db.serverless, db.t3.medium, db.t4g.medium, or a size of r5, r6g, r6gd or r8g, such as db.r8g.large. Got \"${var.instance_class}\"."
  }
}

variable "instances" {
  description = "Instances of the cluster by your own label, 1 to 16. By default one, which writes and reads: when it fails, the database is down until AWS has made a new one. For high availability add a second entry: it goes to another zone, reads, and takes over. AWS decides which one writes. instance_class: another size than the others. promotion_tier: 0 to 15, the lowest takes over first; 1 is the default. {} only with global.id: a copy of the data without any instance."
  type = map(object({
    instance_class = optional(string, null)
    promotion_tier = optional(number, 1)
  }))
  default  = { a = {} }
  nullable = false

  validation {
    condition     = length(var.instances) <= 16 && (length(var.instances) >= 1 || var.global.id != null)
    error_message = "instances needs 1 to 16 entries. Only a cluster that joins with global.id can have none. Got ${length(var.instances)}."
  }

  validation {
    condition     = alltrue([for label, instance in var.instances : instance != null && can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label))])
    error_message = "instances must not be null, and labels have only lowercase letters, digits and single -, not at the start or end. Got ${join(", ", keys(var.instances))}."
  }

  validation {
    condition     = alltrue([for instance in values(var.instances) : try(instance.instance_class, null) == null || can(regex(local.instance_class_pattern, instance.instance_class))])
    error_message = "instances[*].instance_class must be a size as in instance_class, such as db.serverless or db.r8g.large. Got ${jsonencode({ for label, instance in var.instances : label => try(instance.instance_class, null) })}."
  }

  validation {
    condition     = alltrue([for instance in values(var.instances) : try(contains(range(16), instance.promotion_tier), false)])
    error_message = "instances[*].promotion_tier must be a whole number from 0 to 15. Got ${jsonencode({ for label, instance in var.instances : label => try(instance.promotion_tier, null) })}."
  }

  validation {
    condition     = !(var.global.create || var.global.id != null) || !anytrue([for instance in values(var.instances) : startswith(coalesce(try(instance.instance_class, null), var.instance_class), "db.t")])
    error_message = "A global database does not work with db.t3 and db.t4g instances. Got instance_class ${var.instance_class} and ${jsonencode({ for label, instance in var.instances : label => try(instance.instance_class, null) })}."
  }
}

variable "serverless" {
  description = "Smallest and largest size of each serverless instance, in capacity units (DCU) of 2 GiB of memory: min_capacity 0.5 to 256, max_capacity 1 to 256, in steps of 0.5. 0.5 and 16 when an instance is db.serverless and you set nothing. You pay at least min_capacity for each instance, all the time. NEVER take it out again, also not after a change to fixed sizes: AWS would replace the cluster. A change needs a restart of each instance."
  type = object({
    min_capacity = optional(number, 0.5)
    max_capacity = optional(number, 16)
  })
  default = null

  validation {
    condition     = var.serverless == null ? true : var.serverless.min_capacity >= 0.5 && var.serverless.max_capacity >= 1 && var.serverless.max_capacity <= 256 && var.serverless.min_capacity <= var.serverless.max_capacity && floor(var.serverless.min_capacity * 2) == var.serverless.min_capacity * 2 && floor(var.serverless.max_capacity * 2) == var.serverless.max_capacity * 2
    error_message = "serverless.min_capacity must be 0.5 to 256, max_capacity 1 to 256, both in steps of 0.5, and min_capacity not above max_capacity. Got ${jsonencode(var.serverless)}."
  }
}

variable "master_user" {
  description = "Main user. name: cannot change later. secret_arn: your secret, as JSON with the key password, or only the password (8 to 100 characters). secret_version_id: one version, else the newest. password_version: raise it to send a new password. The password is never in the state. Required, except with restore or global.id."
  type = object({
    name              = string
    secret_arn        = string
    secret_version_id = optional(string, null)
    password_version  = optional(number, 1)
  })
  default = null

  validation {
    condition     = var.master_user != null || var.restore != null || var.global.id != null
    error_message = "master_user is required for a new cluster. Only a restored cluster keeps its user and password."
  }

  validation {
    condition     = var.master_user == null || var.restore == null && var.global.id == null
    error_message = "master_user must be left out with restore and global.id: the cluster has the users of the snapshot or of the first cluster."
  }

  validation {
    condition     = var.master_user == null ? true : can(regex("^[A-Za-z][A-Za-z0-9]{0,62}$", var.master_user.name)) && !contains(["admin", "serviceadmin"], lower(var.master_user.name))
    error_message = "master_user.name must start with a letter and have at most 63 letters and digits. admin and serviceadmin are reserved. Got \"${try(var.master_user.name, "null")}\"."
  }

  validation {
    condition     = var.master_user == null ? true : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", var.master_user.secret_arn))
    error_message = "master_user.secret_arn must be the ARN of a secret in Secrets Manager. Got \"${try(var.master_user.secret_arn, "null")}\"."
  }

  validation {
    condition     = var.master_user == null ? true : var.master_user.password_version >= 1 && floor(var.master_user.password_version) == var.master_user.password_version
    error_message = "master_user.password_version must be a whole number from 1. Got ${try(var.master_user.password_version, 0)}."
  }
}

variable "subnet_ids" {
  description = "Private subnets, all in one VPC and in at least two zones, better three. The instances spread over their zones in the order of the list. Subnets of another VPC need a new cluster."
  type        = list(string)
  nullable    = false

  validation {
    condition     = alltrue([for subnet in var.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", subnet))])
    error_message = "subnet_ids must be subnet IDs. Got ${jsonencode(var.subnet_ids)}."
  }

  validation {
    condition     = length(var.subnet_ids) >= 2 && length(var.subnet_ids) <= 20 && length(distinct(var.subnet_ids)) == length(var.subnet_ids)
    error_message = "subnet_ids needs 2 to 20 different subnets. Got ${length(var.subnet_ids)}: ${jsonencode(var.subnet_ids)}."
  }
}

variable "security_group_ids" {
  description = "Your security groups for the cluster, at most 5. They must allow the port from the apps, TCP 27017 by default. The module opens nothing itself."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) >= 1 && length(var.security_group_ids) <= 5 && alltrue([for group in var.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", group))])
    error_message = "security_group_ids needs 1 to 5 security group IDs. Without one, AWS takes the default group of the VPC. Got ${jsonencode(var.security_group_ids)}."
  }

  validation {
    condition     = length(distinct(var.security_group_ids)) == length(var.security_group_ids)
    error_message = "security_group_ids must not name a group twice. Got ${jsonencode(var.security_group_ids)}."
  }
}

variable "port" {
  description = "TCP port of the cluster, 1150 to 65535. Cannot change for a running cluster."
  type        = number
  default     = 27017
  nullable    = false

  validation {
    condition     = var.port >= 1150 && var.port <= 65535 && floor(var.port) == var.port
    error_message = "port must be a whole number from 1150 to 65535. Got ${var.port}."
  }
}

variable "ip_type" {
  description = "Addresses of the cluster: ipv4 (default) or dualstack, for which all subnets need IPv6 too. It is never public."
  type        = string
  default     = "ipv4"
  nullable    = false

  validation {
    condition     = contains(["ipv4", "dualstack"], var.ip_type)
    error_message = "ip_type must be ipv4 or dualstack. Got \"${var.ip_type}\"."
  }
}

variable "minimum_tls" {
  description = "Oldest encryption that a client may use: 1.2 (default), 1.3, or fips for the rules of the US government, which only a few Regions have. TLS cannot be off. A change needs a restart of every instance, by hand."
  type        = string
  default     = "1.2"
  nullable    = false

  validation {
    condition     = contains(["1.2", "1.3", "fips"], var.minimum_tls)
    error_message = "minimum_tls must be 1.2, 1.3 or fips. Got \"${var.minimum_tls}\"."
  }
}

variable "ca_certificate" {
  description = "Certificate authority of the instances. Null (default) takes the one that AWS chooses: rds-ca-rsa2048-g1, rds-ca-rsa4096-g1 or rds-ca-ecc384-g1."
  type        = string
  default     = null

  validation {
    condition     = var.ca_certificate == null ? true : contains(["rds-ca-rsa2048-g1", "rds-ca-rsa4096-g1", "rds-ca-ecc384-g1"], var.ca_certificate)
    error_message = "ca_certificate must be rds-ca-rsa2048-g1, rds-ca-rsa4096-g1 or rds-ca-ecc384-g1."
  }
}

variable "encryption" {
  description = "Encryption at rest of the cluster, its backups and its log groups: customer_key uses kms_key_arn, aws_key uses the AWS key aws/rds. Cannot be off, and cannot change for a running cluster."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. Create it with security/kms. Cannot change for a running cluster."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "io_optimized" {
  description = "I/O-Optimized storage: no charge for reads and writes, but a higher price for instances and storage. Worth it when they are more than a quarter of the bill. Off by default. AWS allows a change to it once in 30 days."
  type        = bool
  default     = false
  nullable    = false
}

variable "parameters" {
  description = "More parameters of DocumentDB by name: change_stream_log_retention_duration (seconds, 3600 to 604800), default_collection_compression (compression of new collections: enabled or disabled on 5.0, where the module sets enabled; zstd, lz4 or disabled on 8.0, where AWS uses zstd), planner_version, profiler_sampling_rate (0 to 1) and ttl_monitor. Those for TLS and logs have their own inputs. They count at once."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setsubtract(keys(var.parameters), ["change_stream_log_retention_duration", "default_collection_compression", "planner_version", "profiler_sampling_rate", "ttl_monitor"])) == 0
    error_message = "parameters takes change_stream_log_retention_duration, default_collection_compression, planner_version, profiler_sampling_rate and ttl_monitor. For tls use minimum_tls, and for audit_logs, profiler and profiler_threshold_ms use logs. Got ${join(", ", keys(var.parameters))}."
  }

  validation {
    condition     = try(contains(startswith(var.engine_version, "5.") ? ["enabled", "disabled"] : ["zstd", "lz4", "disabled"], var.parameters["default_collection_compression"]), !contains(keys(var.parameters), "default_collection_compression"))
    error_message = "parameters: default_collection_compression must be enabled or disabled on 5.0, and zstd, lz4 or disabled on 8.0. Got ${jsonencode(var.parameters)} with engine_version ${var.engine_version}."
  }

  validation {
    condition     = try(tonumber(var.parameters["change_stream_log_retention_duration"]) >= 3600 && tonumber(var.parameters["change_stream_log_retention_duration"]) <= 604800, !contains(keys(var.parameters), "change_stream_log_retention_duration")) && try(tonumber(var.parameters["profiler_sampling_rate"]) >= 0 && tonumber(var.parameters["profiler_sampling_rate"]) <= 1, !contains(keys(var.parameters), "profiler_sampling_rate"))
    error_message = "parameters: change_stream_log_retention_duration must be from 3600 to 604800 seconds, and profiler_sampling_rate from 0 to 1. Got ${jsonencode(var.parameters)}."
  }
}

variable "backup_retention_days" {
  description = "Days that AWS keeps the automatic backups, 1 to 35. They cannot be off. You can go back to any time in these days, into a new cluster."
  type        = number
  default     = 7
  nullable    = false

  validation {
    condition     = contains(range(1, 36), var.backup_retention_days)
    error_message = "backup_retention_days must be a whole number from 1 to 35. Got ${var.backup_retention_days}."
  }
}

variable "backup_window" {
  description = "Daily time for the backup in UTC, at least 30 minutes, such as 01:00-02:00. By default AWS picks it. Removing it later keeps the last window."
  type        = string
  default     = null

  validation {
    condition = var.backup_window == null ? true : can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup_window)) && try((
      tonumber(substr(var.backup_window, 6, 2)) * 60 + tonumber(substr(var.backup_window, 9, 2))
      -tonumber(substr(var.backup_window, 0, 2)) * 60 - tonumber(substr(var.backup_window, 3, 2))
      + 1440
    ) % 1440 >= 30, false)
    error_message = "backup_window must look like 01:00-02:00, in UTC, and be at least 30 minutes long. Got \"${coalesce(var.backup_window, "null")}\"."
  }

  validation {
    condition = var.backup_window == null || var.maintenance_window == null ? true : try(alltrue([
      for backup in [{
        start = tonumber(substr(var.backup_window, 0, 2)) * 60 + tonumber(substr(var.backup_window, 3, 2))
        end   = tonumber(substr(var.backup_window, 6, 2)) * 60 + tonumber(substr(var.backup_window, 9, 2))
      }] :
      (local.maintenance_start - backup.start + 10080) % 1440 >= (backup.end - backup.start + 1440) % 1440
      && (local.maintenance_start - backup.start + 10080) % 1440 + local.maintenance_minutes <= 1440
    ]), true)
    error_message = "backup_window and maintenance_window must not overlap. Got \"${coalesce(var.backup_window, "null")}\" and \"${coalesce(var.maintenance_window, "null")}\"."
  }
}

variable "maintenance_window" {
  description = "Weekly time for updates in UTC, 30 minutes to 24 hours, such as sun:03:00-sun:04:00. By default AWS picks it. Removing it later keeps the last window."
  type        = string
  default     = null

  validation {
    condition = var.maintenance_window == null ? true : can(regex("^(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]-(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]$", var.maintenance_window)) && try(alltrue([
      for minutes in [(
        index(local.weekdays, substr(var.maintenance_window, 10, 3)) * 1440
        -index(local.weekdays, substr(var.maintenance_window, 0, 3)) * 1440
        + tonumber(substr(var.maintenance_window, 14, 2)) * 60 + tonumber(substr(var.maintenance_window, 17, 2))
        -tonumber(substr(var.maintenance_window, 4, 2)) * 60 - tonumber(substr(var.maintenance_window, 7, 2))
        + 10080
      ) % 10080] : minutes >= 30 && minutes <= 1440
    ]), false)
    error_message = "maintenance_window must look like sun:03:00-sun:04:00, in lowercase and in UTC, and be 30 minutes to 24 hours long. Got \"${coalesce(var.maintenance_window, "null")}\"."
  }
}

variable "deletion_protection" {
  description = "AWS refuses to delete the cluster and its data, on by default. It does not protect single instances. To delete the cluster, set it to false and apply first: a refused delete still removes the instances, and takes a cluster out of its global database for good."
  type        = bool
  default     = true
  nullable    = false
}

variable "final_snapshot" {
  description = "Makes the snapshot <cluster name>-final when the cluster is deleted, on by default. It stays and costs money. To change it, apply before the delete."
  type        = bool
  default     = true
  nullable    = false
}

variable "snapshots" {
  description = "Snapshots by hand, by your own label, such as before-upgrade: the module makes <cluster name>-<label> once, and keeps it until you take the label out. They have no end and cost money. AWS allows 100 for each account and Region."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for label in var.snapshots : can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && label != "final"])
    error_message = "snapshots labels must have only lowercase letters, digits and single -, not at the start or end, and final is for final_snapshot. Got ${join(", ", var.snapshots)}."
  }
}

variable "restore" {
  description = "Makes the new cluster from old data: snapshot_id, the name or ARN of a snapshot, or source_cluster, the name of a running cluster in this account and Region, at a time such as 2026-12-31T10:00:00Z, or at the newest one without it. clone = true copies in minutes and shares the storage until something changes. Only for a new cluster: later changes are ignored. Not with global.id."
  type = object({
    snapshot_id    = optional(string, null)
    source_cluster = optional(string, null)
    time           = optional(string, null)
    clone          = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.restore == null ? true : (var.restore.snapshot_id == null) != (var.restore.source_cluster == null)
    error_message = "restore needs exactly one of snapshot_id and source_cluster."
  }

  validation {
    condition     = var.restore == null ? true : (var.restore.time == null ? true : var.restore.source_cluster != null && !var.restore.clone && can(formatdate("YYYY", var.restore.time))) && (!var.restore.clone || var.restore.source_cluster != null)
    error_message = "restore.time must look like 2026-12-31T10:00:00Z. time and clone need source_cluster, and a clone is always from now, without a time."
  }

  validation {
    condition     = var.restore == null ? true : var.restore.snapshot_id == null || can(regex("^(arn:aws[a-z-]*:rds:[a-z0-9-]+:[0-9]{12}:cluster-snapshot:)?(rds:)?[A-Za-z][A-Za-z0-9-]{0,254}$", var.restore.snapshot_id))
    error_message = "restore.snapshot_id must be the name or ARN of a snapshot of a DocumentDB cluster."
  }

  validation {
    condition     = var.restore == null || var.global.id == null
    error_message = "restore does not work with global.id: a joined cluster gets its data from the primary cluster."
  }
}

variable "global" {
  description = "Global cluster, off by default: the same data in up to 11 Regions, one of them writes. create = true makes one from this cluster. id joins the one of another call in another Region, only for a new cluster. Not with db.t3 and db.t4g. All Regions need the same engine_version."
  type = object({
    create = optional(bool, false)
    id     = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !(var.global.create && var.global.id != null)
    error_message = "global takes create = true for the first Region, or id for the others, not both."
  }

  validation {
    condition     = var.global.id == null || can(regex("^[A-Za-z][0-9A-Za-z-]{0,254}$", var.global.id))
    error_message = "global.id must be the ID of a global database, the output global_id of the first call. Got \"${coalesce(var.global.id, "null")}\"."
  }
}

variable "logs" {
  description = "Logs in CloudWatch, off by default and PAID by size. types: audit (who did what) and profiler (slow queries), default both. audit_events: ddl (changes of users, collections and indexes, default), dml_read and dml_write (every query) or all. slow_ms: a query is slow after 100 milliseconds (50 or more). retention_days: 3 by default, 0 never ends."
  type = object({
    create         = optional(bool, false)
    types          = optional(set(string), ["audit", "profiler"])
    audit_events   = optional(set(string), ["ddl"])
    slow_ms        = optional(number, 100)
    retention_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(var.logs.types) > 0 && length(setsubtract(var.logs.types, ["audit", "profiler"])) == 0
    error_message = "logs.types takes audit and profiler, at least one. Got ${join(", ", var.logs.types)}."
  }

  validation {
    condition     = length(var.logs.audit_events) > 0 && length(setsubtract(var.logs.audit_events, ["ddl", "dml_read", "dml_write", "all"])) == 0 && (!contains(var.logs.audit_events, "all") || length(var.logs.audit_events) == 1)
    error_message = "logs.audit_events takes ddl, dml_read and dml_write, or only all. Got ${join(", ", var.logs.audit_events)}."
  }

  validation {
    condition     = var.logs.slow_ms >= 50 && var.logs.slow_ms <= 2147483646 && floor(var.logs.slow_ms) == var.logs.slow_ms
    error_message = "logs.slow_ms must be a whole number of 50 or more. Got ${var.logs.slow_ms}."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_days)
    error_message = "logs.retention_days must be 0 (never ends) or a number of days that CloudWatch Logs allows, such as 3, 30 or 365. Got ${var.logs.retention_days}."
  }
}

variable "performance_insights" {
  description = "Shows which queries make the load, for the last 7 days. Off by default. Encrypted with the key of the cluster. A serverless cluster needs more than the smallest min_capacity for it."
  type        = bool
  default     = false
  nullable    = false
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them. cache_hit_ratio, connections, free_memory and timed_out_cursors exist only with an entry in thresholds, because only you know what is normal. The README lists all keys."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["cache_hit_ratio", "capacity", "connections", "cpu", "free_memory", "low_memory", "replica_lag", "stored_bytes", "surplus_credits", "timed_out_cursors"])) == 0
    error_message = "alarms.disabled and thresholds take cache_hit_ratio, capacity, connections, cpu, free_memory, low_memory, replica_lag, stored_bytes, surplus_credits and timed_out_cursors. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }

  validation {
    condition     = alltrue([for key, threshold in var.alarms.thresholds : try(threshold >= 0 && (threshold <= 100 || !contains(["cache_hit_ratio", "capacity", "cpu"], key)), false)])
    error_message = "alarms.thresholds must be 0 or more, and at most 100 for cache_hit_ratio, capacity and cpu, which are percent. Got ${jsonencode(var.alarms.thresholds)}."
  }

  validation {
    condition     = (!contains(keys(var.alarms.thresholds), "capacity") || local.uses_serverless) && (!contains(keys(var.alarms.thresholds), "surplus_credits") || local.uses_burstable)
    error_message = "alarms.thresholds.capacity works only with db.serverless, and surplus_credits only with db.t3 or db.t4g. Got ${jsonencode(local.instance_classes)}."
  }
}

variable "alerts" {
  description = "Messages about the cluster and its instances to an SNS topic, by your own label, off by default. events: categories of AWS, by default availability, failover, failure, maintenance and notification. The README lists all. enabled = false pauses it. The topic and its key must allow events.rds.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["availability", "failover", "failure", "maintenance", "notification"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && length(label) <= 100])
    error_message = "alerts must not be null, and labels have at most 100 lowercase letters, digits and single -, not at the start or end. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. DocumentDB cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, flatten(values(local.alert_events)))) == 0, false)])
    error_message = "alerts[*].events takes ${join(", ", sort(distinct(flatten(values(local.alert_events)))))}, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }
}
