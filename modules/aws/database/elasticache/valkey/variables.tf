variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag. Lowercase letters, digits and single hyphens, starting with a letter (ElastiCache identifier rules). The cache name can appear in public Certificate Transparency logs: no secrets or customer names."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.application))
    error_message = "application is \"${var.application}\". Allowed: lowercase letters, digits and single hyphens, starting with a letter and not ending with a hyphen (^[a-z][a-z0-9]*(-[a-z0-9]+)*$)."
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
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>. Lowercase letters, digits and single hyphens. The replication group ID is the rendered name, hash-truncated to 40 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name))
    error_message = "name is \"${var.name}\". Allowed: lowercase letters, digits and single hyphens, not starting or ending with a hyphen (^[a-z0-9]+(-[a-z0-9]+)*$)."
  }

  # Alarm names are <rendered>-<key> (key up to 39 characters, limit 255) and the Name tag is limited to 256.
  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 200, so alarm names (<rendered>-<alarm key>) stay within 255 characters."
  }
}

variable "tags" {
  description = "Caller tags for every taggable resource, merged under the four mandatory tags (Application, Environment, Name, ManagedBy), which cannot be overridden. At most 46 entries; provider default_tags count against the same 50-tag limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 tags per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed, symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT) KMS key that encrypts the cache at rest, its snapshots and its log groups. Required. The key must be in the caller's account, partition and Region; aliases and AWS managed keys are not accepted. The module passes the key ARN read back by the key check to ElastiCache. Changing the key replaces the cache. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted. Got \"${var.kms_key_arn}\"."
  }
}

variable "network" {
  description = "VPC placement. subnet_ids (for example network/vpc subnet_ids[\"private\"]) form the module-owned subnet group; with ha.multi_az they must span at least two Availability Zones. The module creates a default-deny security group: TCP 6379 is allowed only from ingress_security_group_ids (map of label to sg- ID) and ingress_cidr_ipv4 (map of label to IPv4 CIDR, no /0). With both maps empty no client can connect. additional_security_group_ids are attached as they are. Client security groups need their own egress on TCP 6379 to security_group_id."
  type = object({
    vpc_id                        = string
    subnet_ids                    = list(string)
    ingress_security_group_ids    = optional(map(string), {})
    ingress_cidr_ipv4             = optional(map(string), {})
    additional_security_group_ids = optional(list(string), [])
  })
  nullable = false

  validation {
    condition     = can(regex("^vpc-([0-9a-f]{8}|[0-9a-f]{17})$", var.network.vpc_id))
    error_message = "network.vpc_id is \"${var.network.vpc_id}\". Allowed: a VPC ID (vpc- followed by 8 or 17 hex characters)."
  }

  validation {
    condition     = length(var.network.subnet_ids) >= 1 && alltrue([for id in var.network.subnet_ids : can(regex("^subnet-([0-9a-f]{8}|[0-9a-f]{17})$", id))])
    error_message = "network.subnet_ids is ${jsonencode(var.network.subnet_ids)}. Allowed: at least one subnet ID (subnet- followed by 8 or 17 hex characters)."
  }

  validation {
    condition     = length(distinct(var.network.subnet_ids)) == length(var.network.subnet_ids)
    error_message = "network.subnet_ids holds duplicates: ${jsonencode(var.network.subnet_ids)}. Allowed: each subnet once."
  }

  validation {
    condition     = !var.ha.multi_az || length(var.network.subnet_ids) >= 2
    error_message = "ha.multi_az = true needs at least 2 subnets in different Availability Zones. Got ${length(var.network.subnet_ids)} subnet(s) in network.subnet_ids."
  }

  validation {
    condition     = alltrue([for key, id in var.network.ingress_security_group_ids : can(regex("^[a-z0-9][a-z0-9_-]{0,63}$", key)) && can(regex("^sg-([0-9a-f]{8}|[0-9a-f]{17})$", id))])
    error_message = "network.ingress_security_group_ids entries are invalid: ${jsonencode([for key, id in var.network.ingress_security_group_ids : key if !(can(regex("^[a-z0-9][a-z0-9_-]{0,63}$", key)) && can(regex("^sg-([0-9a-f]{8}|[0-9a-f]{17})$", id)))])}. Allowed: keys matching ^[a-z0-9][a-z0-9_-]{0,63}$ and values that are security group IDs (sg- followed by 8 or 17 hex characters)."
  }

  validation {
    condition = alltrue([
      for key, cidr in var.network.ingress_cidr_ipv4 :
      can(regex("^[a-z0-9][a-z0-9_-]{0,63}$", key)) && can(regex("^[0-9]{1,3}(\\.[0-9]{1,3}){3}/[0-9]{1,2}$", cidr)) && can(cidrnetmask(cidr)) && try(tonumber(split("/", cidr)[1]) > 0, false)
    ])
    error_message = "network.ingress_cidr_ipv4 entries are invalid: ${jsonencode({ for key, cidr in var.network.ingress_cidr_ipv4 : key => cidr if !(can(regex("^[a-z0-9][a-z0-9_-]{0,63}$", key)) && can(regex("^[0-9]{1,3}(\\.[0-9]{1,3}){3}/[0-9]{1,2}$", cidr)) && can(cidrnetmask(cidr)) && try(tonumber(split("/", cidr)[1]) > 0, false)) })}. Allowed: keys matching ^[a-z0-9][a-z0-9_-]{0,63}$ and IPv4 CIDRs with a prefix of /1 to /32 (0.0.0.0/0 and any /0 are rejected: public exposure is not offered)."
  }

  validation {
    condition     = alltrue([for id in var.network.additional_security_group_ids : can(regex("^sg-([0-9a-f]{8}|[0-9a-f]{17})$", id))])
    error_message = "network.additional_security_group_ids is ${jsonencode(var.network.additional_security_group_ids)}. Allowed: security group IDs (sg- followed by 8 or 17 hex characters)."
  }
}

variable "engine_version" {
  description = "Valkey engine version: 7.2, or major.minor for Valkey 8 and 9 (for example 8.1, 9.2). The parameter group family (valkey7, valkey8, valkey9) is derived from it. AWS rejects downgrades; a major version change replaces the parameter group."
  type        = string
  default     = "9.2"
  nullable    = false

  validation {
    condition     = can(regex("^(7\\.2|[89]\\.[0-9]+)$", var.engine_version))
    error_message = "engine_version is \"${var.engine_version}\". Allowed: 7.2, or 8.<minor> or 9.<minor> (for example 8.1, 9.2)."
  }
}

variable "node_type" {
  description = "Node type, cache.<family>.<size>. The family must support at-rest encryption: r8g, r8gd, r7g, r7gd, r6g, r6gd, r5, r4, m8g, m7g, m6g, m5, m4, t4g, t3, c8gn, c7gn. Data tiering is turned on for the *gd families. cache.i8ge is rejected (no replicas, backups or Multi-AZ)."
  type        = string
  default     = "cache.t4g.small"
  nullable    = false

  validation {
    condition     = can(regex("^cache\\.[a-z0-9]+\\.[a-z0-9]+$", var.node_type)) && contains(["r8g", "r8gd", "r7g", "r7gd", "r6g", "r6gd", "r5", "r4", "m8g", "m7g", "m6g", "m5", "m4", "t4g", "t3", "c8gn", "c7gn"], try(split(".", var.node_type)[1], ""))
    error_message = "node_type is \"${var.node_type}\". Allowed: cache.<family>.<size> with a family that supports at-rest encryption, replicas and backups: r8g, r8gd, r7g, r7gd, r6g, r6gd, r5, r4, m8g, m7g, m6g, m5, m4, t4g, t3, c8gn, c7gn."
  }
}

variable "topology" {
  description = "Cluster layout. cluster_mode = \"disabled\" (default): one shard of 1 + replicas_per_shard nodes; endpoint is the primary endpoint and reader_endpoint the reader endpoint. cluster_mode = \"enabled\": shards shards of 1 + replicas_per_shard nodes; endpoint is the configuration endpoint. Switching cluster_mode on an existing cache is not supported in place (restore from a snapshot into a new cache)."
  type = object({
    cluster_mode       = optional(string, "disabled")
    shards             = optional(number, 1)
    replicas_per_shard = optional(number, 1)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["disabled", "enabled"], var.topology.cluster_mode)
    error_message = "topology.cluster_mode is \"${var.topology.cluster_mode}\". Allowed values: disabled, enabled."
  }

  validation {
    condition     = var.topology.shards >= 1 && var.topology.shards <= 500 && floor(var.topology.shards) == var.topology.shards
    error_message = "topology.shards is ${var.topology.shards}. Allowed: a whole number from 1 to 500."
  }

  validation {
    condition     = var.topology.replicas_per_shard >= 0 && var.topology.replicas_per_shard <= 5 && floor(var.topology.replicas_per_shard) == var.topology.replicas_per_shard
    error_message = "topology.replicas_per_shard is ${var.topology.replicas_per_shard}. Allowed: a whole number from 0 to 5."
  }

  validation {
    condition     = var.topology.cluster_mode == "enabled" || var.topology.shards == 1
    error_message = "topology.cluster_mode = \"disabled\" allows only 1 shard. Got shards = ${var.topology.shards}. Set cluster_mode = \"enabled\" for more shards."
  }
}

variable "ha" {
  description = "High availability. multi_az (default true) turns on Multi-AZ and automatic failover; it needs topology.replicas_per_shard >= 1 and subnets in at least two Availability Zones. With cluster mode enabled automatic failover is always on."
  type = object({
    multi_az = optional(bool, true)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.ha.multi_az || var.topology.replicas_per_shard >= 1
    error_message = "ha.multi_az = true needs topology.replicas_per_shard >= 1 (a replica to fail over to). Got replicas_per_shard = ${var.topology.replicas_per_shard}."
  }
}

variable "durability" {
  description = "Durability mode: null (default, argument unset), default, async, sync or disabled. Any value needs topology.cluster_mode = \"enabled\" and Valkey 9.0 or later. default, async and sync also need a durability-capable family (r8g, r7g, r6g, m8g, m7g, m6g, c8gn, c7gn), ha.multi_az = true and replicas_per_shard >= 1. Changing it replaces the cache."
  type        = string
  default     = null

  validation {
    condition     = var.durability == null ? true : contains(["default", "async", "sync", "disabled"], var.durability)
    error_message = "durability is \"${coalesce(var.durability, "null")}\". Allowed: null, default, async, sync, disabled."
  }

  validation {
    condition     = var.durability == null ? true : var.topology.cluster_mode == "enabled" && try(tonumber(split(".", var.engine_version)[0]) >= 9, false)
    error_message = "durability = \"${coalesce(var.durability, "null")}\" needs topology.cluster_mode = \"enabled\" and Valkey 9.0 or later. Got cluster_mode = \"${var.topology.cluster_mode}\", engine_version = \"${var.engine_version}\"."
  }

  validation {
    condition = var.durability == null ? true : (!contains(["default", "async", "sync"], var.durability) ? true : (
      contains(["r8g", "r7g", "r6g", "m8g", "m7g", "m6g", "c8gn", "c7gn"], try(split(".", var.node_type)[1], "")) && var.ha.multi_az && var.topology.replicas_per_shard >= 1
    ))
    error_message = "durability = \"${coalesce(var.durability, "null")}\" needs a node family in r8g, r7g, r6g, m8g, m7g, m6g, c8gn, c7gn (no data tiering), ha.multi_az = true and topology.replicas_per_shard >= 1. Got node_type = \"${var.node_type}\", multi_az = ${var.ha.multi_az}, replicas_per_shard = ${var.topology.replicas_per_shard}."
  }
}

variable "parameters" {
  description = "Custom engine parameters for the module-owned parameter group, map of name to value. cluster-enabled is reserved: the module sets it from topology.cluster_mode. Set reserved-memory-percent here to leave memory for snapshots."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = !contains(keys(var.parameters), "cluster-enabled")
    error_message = "parameters must not set cluster-enabled; the module sets it from topology.cluster_mode."
  }

  validation {
    condition     = alltrue([for key, value in var.parameters : length(trimspace(key)) > 0 && length(trimspace(value)) > 0])
    error_message = "parameters keys and values must be non-empty. Empty entries: ${jsonencode([for key, value in var.parameters : key if !(length(trimspace(key)) > 0 && length(trimspace(value)) > 0)])}."
  }
}

variable "access" {
  description = "RBAC access, required. Set exactly one of users or user_group_id. users (map of key to user) creates one ElastiCache user per key (ID <rendered>-<key>, hash-truncated to 40 characters) and one user group for this cache. authentication is iam (default; clients sign a token with elasticache:Connect, see connect_policy_json) or password (the password comes from user_passwords and password_version, a number >= 1 the caller bumps to rotate). access_string defaults to read-only (on ~* -@all +@read); grant write access explicitly. user_group_id attaches an existing Valkey user group instead; the module then creates no user."
  type = object({
    user_group_id = optional(string)
    users = optional(map(object({
      access_string    = optional(string, "on ~* -@all +@read")
      authentication   = optional(string, "iam")
      password_version = optional(number)
    })), {})
  })
  nullable = false

  validation {
    condition     = (length(var.access.users) > 0) != (var.access.user_group_id != null)
    error_message = "access must set exactly one of users (a non-empty map) or user_group_id. Got ${length(var.access.users)} user(s) and user_group_id = ${var.access.user_group_id == null ? "null" : "\"${var.access.user_group_id}\""}."
  }

  validation {
    condition     = length(var.access.users) <= 100
    error_message = "access.users has ${length(var.access.users)} entries. Allowed: at most 100 (users per user group, AWS limit)."
  }

  validation {
    condition     = alltrue([for key in keys(var.access.users) : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) <= 24])
    error_message = "access.users keys ${jsonencode([for key in keys(var.access.users) : key if !(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) <= 24)])} are invalid. Allowed: lowercase letters, digits and single hyphens, starting with a letter, at most 24 characters."
  }

  validation {
    condition     = alltrue([for user in values(var.access.users) : contains(["iam", "password"], user.authentication)])
    error_message = "access.users[*].authentication is invalid for ${jsonencode([for key, user in var.access.users : key if !contains(["iam", "password"], user.authentication)])}. Allowed values: iam, password."
  }

  validation {
    condition = alltrue([
      for user in values(var.access.users) : user.authentication == "password" ? (
        user.password_version == null ? false : user.password_version >= 1 && floor(user.password_version) == user.password_version
      ) : user.password_version == null
    ])
    error_message = "access.users[*].password_version is wrong for ${jsonencode([
      for key, user in var.access.users : key
      if user.authentication == "password" ? (user.password_version == null ? true : !(user.password_version >= 1 && floor(user.password_version) == user.password_version)) : user.password_version != null
    ])}. Allowed: a whole number >= 1 when authentication = \"password\", and null when authentication = \"iam\"."
  }

  validation {
    condition     = alltrue([for user in values(var.access.users) : length(trimspace(user.access_string)) > 0 && !startswith(trimspace(user.access_string), "off")])
    error_message = "access.users[*].access_string is empty or starts with off for ${jsonencode([for key, user in var.access.users : key if !(length(trimspace(user.access_string)) > 0 && !startswith(trimspace(user.access_string), "off"))])}. Allowed: a non-empty access string that starts with on (for example \"on ~* -@all +@read\")."
  }

  validation {
    condition     = var.access.user_group_id == null ? true : can(regex("^[a-zA-Z][a-zA-Z0-9]*(-[a-zA-Z0-9]+)*$", var.access.user_group_id)) && length(var.access.user_group_id) <= 40
    error_message = "access.user_group_id is \"${coalesce(var.access.user_group_id, "null")}\". Allowed: 1 to 40 letters, digits and single hyphens, starting with a letter and not ending with a hyphen."
  }
}

variable "user_passwords" {
  description = "Passwords for access.users with authentication = \"password\", map of user key to password. Ephemeral and sensitive: sent to the write-only passwords_wo argument and never stored in plan or state. Pass an ephemeral value (for example from an ephemeral resource), not a literal. Each password is 16 to 128 characters without , \" / or @. Bump access.users[<key>].password_version to apply a new value."
  type        = map(string)
  default     = {}
  nullable    = false
  ephemeral   = true
  sensitive   = true

  # Messages name only the expected keys from var.access, never a value.
  validation {
    condition = (
      length(setsubtract(keys(var.user_passwords), [for key, user in var.access.users : key if user.authentication == "password"])) == 0 &&
      length(setsubtract([for key, user in var.access.users : key if user.authentication == "password"], keys(var.user_passwords))) == 0
    )
    error_message = "user_passwords keys must equal the access.users keys with authentication = \"password\": ${jsonencode([for key, user in var.access.users : key if user.authentication == "password"])}. A key is missing or names a user that is not a password user."
  }

  validation {
    condition     = alltrue([for password in values(var.user_passwords) : length(password) >= 16 && length(password) <= 128 && !can(regex("[,\"/@]", password))])
    error_message = "Every user_passwords value must be 16 to 128 characters and must not contain , \" / or @. The values are not shown."
  }
}

variable "logging" {
  description = "Log delivery to CloudWatch Logs, on by default. slow_log and engine_log each create a log group /aws/vendedlogs/elasticache/<rendered>/<slow-log|engine-log> through observability/cloudwatch/log-group, encrypted with kms_key_arn, with retention_in_days (default 30; 0 never expires) and a resource policy for delivery.logs.amazonaws.com. log_format is json or text."
  type = object({
    slow_log          = optional(bool, true)
    engine_log        = optional(bool, true)
    log_format        = optional(string, "json")
    retention_in_days = optional(number, 30)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["json", "text"], var.logging.log_format)
    error_message = "logging.log_format is \"${var.logging.log_format}\". Allowed values: json, text."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days is ${var.logging.retention_in_days}. Allowed: 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653."
  }
}

variable "backup" {
  description = "Native ElastiCache snapshots (AWS Backup does not support ElastiCache). retention_days (1 to 35, default 7) keeps daily automatic snapshots; window (hh24:mi-hh24:mi UTC, at least 60 minutes, null lets AWS choose) sets when they start. final_snapshot (default true) takes a snapshot on destroy named final_snapshot_name or <replication group ID>-final; an existing snapshot with that name blocks the destroy. restore_snapshot_name creates the cache from a named snapshot (changing it replaces the cache)."
  type = object({
    retention_days        = optional(number, 7)
    window                = optional(string)
    final_snapshot        = optional(bool, true)
    final_snapshot_name   = optional(string)
    restore_snapshot_name = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.backup.retention_days >= 1 && var.backup.retention_days <= 35 && floor(var.backup.retention_days) == var.backup.retention_days
    error_message = "backup.retention_days is ${var.backup.retention_days}. Allowed: a whole number from 1 to 35 (0 turns automatic backups off and is not offered)."
  }

  validation {
    condition = var.backup.window == null ? true : can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup.window)) && try(
      (tonumber(substr(var.backup.window, 6, 2)) * 60 + tonumber(substr(var.backup.window, 9, 2)) - tonumber(substr(var.backup.window, 0, 2)) * 60 - tonumber(substr(var.backup.window, 3, 2)) + 1440) % 1440 >= 60,
      false
    )
    error_message = "backup.window is \"${coalesce(var.backup.window, "null")}\". Allowed: null or hh24:mi-hh24:mi in UTC (for example 03:00-04:00) spanning at least 60 minutes."
  }

  validation {
    condition = alltrue([
      for snapshot in [var.backup.final_snapshot_name, var.backup.restore_snapshot_name] : snapshot == null ? true : can(regex("^[a-zA-Z][a-zA-Z0-9-]{0,254}$", snapshot))
    ])
    error_message = "backup.final_snapshot_name and backup.restore_snapshot_name must be null or 1 to 255 letters, digits and hyphens starting with a letter. Got final_snapshot_name = ${jsonencode(var.backup.final_snapshot_name)}, restore_snapshot_name = ${jsonencode(var.backup.restore_snapshot_name)}."
  }

  validation {
    condition     = var.backup.final_snapshot_name == null || var.backup.restore_snapshot_name == null ? true : var.backup.final_snapshot_name != var.backup.restore_snapshot_name
    error_message = "backup.final_snapshot_name must differ from backup.restore_snapshot_name (both are \"${coalesce(var.backup.final_snapshot_name, "null")}\"); a destroy would collide with the snapshot the cache was restored from."
  }

  validation {
    condition     = var.backup.final_snapshot || var.backup.final_snapshot_name == null
    error_message = "backup.final_snapshot_name is set but backup.final_snapshot = false, so the name would be ignored. Set final_snapshot = true or remove final_snapshot_name."
  }
}

variable "maintenance" {
  description = "Maintenance settings. window is ddd:hh24:mi-ddd:hh24:mi in UTC (for example sun:05:00-sun:06:00), at least 60 minutes; null lets AWS choose. auto_minor_version_upgrade defaults to true. apply_immediately defaults to true because AWS needs it to change log delivery; parameter or version changes can then cause a brief failover outside the window."
  type = object({
    window                     = optional(string)
    auto_minor_version_upgrade = optional(bool, true)
    apply_immediately          = optional(bool, true)
  })
  default  = {}
  nullable = false

  validation {
    condition = var.maintenance.window == null ? true : can(regex("^(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]-(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]$", var.maintenance.window)) && try(
      (
        (index(["sun", "mon", "tue", "wed", "thu", "fri", "sat"], substr(var.maintenance.window, 10, 3)) * 1440 + tonumber(substr(var.maintenance.window, 14, 2)) * 60 + tonumber(substr(var.maintenance.window, 17, 2))) -
        (index(["sun", "mon", "tue", "wed", "thu", "fri", "sat"], substr(var.maintenance.window, 0, 3)) * 1440 + tonumber(substr(var.maintenance.window, 4, 2)) * 60 + tonumber(substr(var.maintenance.window, 7, 2))) +
        10080
      ) % 10080 >= 60,
      false
    )
    error_message = "maintenance.window is \"${coalesce(var.maintenance.window, "null")}\". Allowed: null or ddd:hh24:mi-ddd:hh24:mi in UTC with ddd in mon, tue, wed, thu, fri, sat, sun (for example sun:05:00-sun:06:00), spanning at least 60 minutes."
  }
}

variable "notification_topic_arn" {
  description = "SNS standard topic for ElastiCache events, null (default) for none. The topic must be in the caller's account and Region, and must NOT be encrypted: ElastiCache cannot publish to a topic encrypted with an AWS managed key or a CMK, so integration/sns topics (always encrypted) do not work here. Prefer EventBridge routing of ElastiCache events to an encrypted topic."
  type        = string
  default     = null

  validation {
    condition     = var.notification_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.notification_topic_arn))
    error_message = "notification_topic_arn is \"${coalesce(var.notification_topic_arn, "null")}\". Allowed: null or an SNS standard topic ARN (arn:<partition>:sns:<region>:<account>:<topic>; FIFO topics are not accepted)."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them: one alarm per kind and node (key <kind>_<node suffix>, for example cpu_utilization_001 or cpu_utilization_0001_001). disabled skips a whole kind or a single alarm key (for example cpu_utilization or cpu_utilization_001); thresholds overrides the threshold of a whole kind or of a single alarm key (a key wins over its kind), and is required to turn on evictions and curr_connections (by kind, or per node by key). topology must be known at plan when create is true. Kinds: cpu_utilization, engine_cpu_utilization, database_memory_usage, freeable_memory, evictions, curr_connections, replication_lag, traffic_management_active, authentication_failures, key_authorization_failures, command_authorization_failures. sns_topic_arn receives alarm and OK notifications."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for entry in keys(var.alarms.thresholds) : contains(keys(local.alarm_kinds), entry) || contains(keys(local.alarm_key_nodes), entry)])
    error_message = "alarms.thresholds holds unknown kinds or keys: ${jsonencode([for entry in keys(var.alarms.thresholds) : entry if !contains(keys(local.alarm_kinds), entry) && !contains(keys(local.alarm_key_nodes), entry)])}. Allowed: a kind (${join(", ", keys(local.alarm_kinds))}) or an alarm key <kind>_<node suffix> of the configured topology (for example cpu_utilization_001, or cpu_utilization_0001_001 with cluster mode enabled)."
  }

  validation {
    condition     = alltrue([for entry in var.alarms.disabled : contains(keys(local.alarm_kinds), entry) || contains(keys(local.alarm_key_nodes), entry)])
    error_message = "alarms.disabled holds unknown kinds or keys: ${jsonencode([for entry in var.alarms.disabled : entry if !contains(keys(local.alarm_kinds), entry) && !contains(keys(local.alarm_key_nodes), entry)])}. Allowed: a kind (${join(", ", keys(local.alarm_kinds))}) or an alarm key <kind>_<node suffix> of the configured topology (for example cpu_utilization_001, or cpu_utilization_0001_001 with cluster mode enabled)."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : value >= 0])
    error_message = "alarms.thresholds values must be >= 0. Negative: ${jsonencode([for entry, value in var.alarms.thresholds : entry if value < 0])}."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN (arn:<partition>:sns:<region>:<account>:<topic>)."
  }
}
