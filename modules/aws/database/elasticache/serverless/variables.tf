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
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>. Lowercase letters, digits and single hyphens. The cache name is the rendered name, hash-truncated to 40 characters."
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
  description = "ARN of the customer managed, symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT) KMS key that encrypts the cache and its snapshots at rest. Required. The key must be in the caller's account, partition and Region; aliases and AWS managed keys are not accepted. Changing the key replaces the cache. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key id>). Aliases and AWS managed keys are not accepted. Got \"${var.kms_key_arn}\"."
  }
}

variable "engine" {
  description = "Cache engine: valkey (default) or memcached. Valkey uses RBAC users (access) and TCP 6379 and 6380 (reader). Memcached has no users: anyone the security group admits can read and write, over TCP 11211 and 11212 (reader). Changing the engine replaces the cache."
  type        = string
  default     = "valkey"
  nullable    = false

  validation {
    condition     = contains(["valkey", "memcached"], var.engine)
    error_message = "engine is \"${var.engine}\". Allowed values: valkey, memcached."
  }
}

variable "major_engine_version" {
  description = "Major engine version. null (default) means 8 for valkey and 1.6 for memcached. AWS applies minor versions itself, and rejects downgrades."
  type        = string
  default     = null

  validation {
    condition     = var.major_engine_version == null ? true : contains(var.engine == "memcached" ? ["1.6"] : ["7", "8", "9"], var.major_engine_version)
    error_message = "major_engine_version is \"${coalesce(var.major_engine_version, "null")}\" for engine ${var.engine}. Allowed: null, or 7, 8, 9 for valkey, or 1.6 for memcached."
  }
}

variable "network" {
  description = "VPC placement. subnet_ids are 2 or 3 private subnets in different Availability Zones of vpc_id (for example network/vpc subnet_ids[\"private\"]); changing them replaces the cache. The module creates a default-deny security group: the engine's two ports are allowed only from ingress_security_group_ids (map of label to sg- ID) and ingress_cidr_ipv4 (map of label to IPv4 CIDR, no /0). With both maps empty no client can connect. additional_security_group_ids are attached as they are. Client security groups need their own egress on both ports to security_group_id."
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
    condition     = length(var.network.subnet_ids) >= 2 && length(var.network.subnet_ids) <= 3 && alltrue([for id in var.network.subnet_ids : can(regex("^subnet-([0-9a-f]{8}|[0-9a-f]{17})$", id))])
    error_message = "network.subnet_ids is ${jsonencode(var.network.subnet_ids)}. Allowed: 2 or 3 subnet IDs (subnet- followed by 8 or 17 hex characters)."
  }

  validation {
    condition     = length(distinct(var.network.subnet_ids)) == length(var.network.subnet_ids)
    error_message = "network.subnet_ids holds duplicates: ${jsonencode(var.network.subnet_ids)}. Allowed: each subnet once."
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

variable "usage_limits" {
  description = "Cache usage limits, all unset by default: the cache then scales, and bills, without a cap. Maximums cap cost: at data_storage_gb.maximum (1 to 5000 GB) AWS evicts keys, and at ecpu_per_second.maximum (1000 to 15000000) it throttles requests. Minimums pre-scale the cache and are billed even when idle."
  type = object({
    data_storage_gb = optional(object({
      minimum = optional(number)
      maximum = optional(number)
    }), {})
    ecpu_per_second = optional(object({
      minimum = optional(number)
      maximum = optional(number)
    }), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for value in [var.usage_limits.data_storage_gb.minimum, var.usage_limits.data_storage_gb.maximum] : value == null ? true : value >= 1 && value <= 5000 && floor(value) == value])
    error_message = "usage_limits.data_storage_gb is ${jsonencode(var.usage_limits.data_storage_gb)}. Allowed: null or whole numbers from 1 to 5000."
  }

  validation {
    condition     = alltrue([for value in [var.usage_limits.ecpu_per_second.minimum, var.usage_limits.ecpu_per_second.maximum] : value == null ? true : value >= 1000 && value <= 15000000 && floor(value) == value])
    error_message = "usage_limits.ecpu_per_second is ${jsonencode(var.usage_limits.ecpu_per_second)}. Allowed: null or whole numbers from 1000 to 15000000."
  }

  validation {
    condition     = alltrue([for limit in [var.usage_limits.data_storage_gb, var.usage_limits.ecpu_per_second] : limit.minimum == null || limit.maximum == null ? true : limit.minimum <= limit.maximum])
    error_message = "usage_limits has a minimum above its maximum: ${jsonencode(var.usage_limits)}. Allowed: minimum at most maximum."
  }
}

variable "access" {
  description = "Valkey RBAC access. Required for engine valkey, and must be null for memcached, which has no users. Set exactly one of users or user_group_id. users (map of key to user) creates one IAM-authenticated ElastiCache user per key (ID <rendered>-<key>, hash-truncated to 40 characters) and one user group; clients sign a token with elasticache:Connect, see connect_policy_json. access_string defaults to read-only (on ~* -@all +@read); grant write access explicitly. user_group_id attaches an existing Valkey user group instead, for example one with password users."
  type = object({
    user_group_id = optional(string)
    users = optional(map(object({
      access_string = optional(string, "on ~* -@all +@read")
    })), {})
  })
  default = null

  validation {
    condition     = (var.access != null) == (var.engine == "valkey")
    error_message = "access is ${var.access == null ? "null" : "set"} for engine ${var.engine}. Allowed: set for valkey (a cache without RBAC users would accept unauthenticated clients), null for memcached (it has no users)."
  }

  validation {
    condition     = var.access == null ? true : (length(var.access.users) > 0) != (var.access.user_group_id != null)
    error_message = "access must set exactly one of users (a non-empty map) or user_group_id. Got ${try(length(var.access.users), 0)} user(s) and user_group_id = ${try(coalesce(var.access.user_group_id), "null")}."
  }

  validation {
    condition     = var.access == null ? true : length(var.access.users) <= 100
    error_message = "access.users has ${try(length(var.access.users), 0)} entries. Allowed: at most 100 (users per user group, AWS limit)."
  }

  validation {
    condition     = alltrue([for key in try(keys(var.access.users), []) : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) <= 24])
    error_message = "access.users keys ${jsonencode([for key in try(keys(var.access.users), []) : key if !(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) <= 24)])} are invalid. Allowed: lowercase letters, digits and single hyphens, starting with a letter, at most 24 characters."
  }

  validation {
    condition     = alltrue([for user in try(values(var.access.users), []) : startswith(trimspace(user.access_string), "on ")])
    error_message = "access.users[*].access_string is invalid for ${jsonencode([for key, user in try(var.access.users, {}) : key if !startswith(trimspace(user.access_string), "on ")])}. Allowed: an access string that starts with on (for example \"on ~* -@all +@read\")."
  }

  validation {
    condition     = try(var.access.user_group_id, null) == null ? true : can(regex("^[a-zA-Z][a-zA-Z0-9]*(-[a-zA-Z0-9]+)*$", var.access.user_group_id)) && length(var.access.user_group_id) <= 40
    error_message = "access.user_group_id is \"${try(coalesce(var.access.user_group_id), "null")}\". Allowed: 1 to 40 letters, digits and single hyphens, starting with a letter and not ending with a hyphen."
  }
}

variable "backup" {
  description = "Native snapshots (AWS Backup does not support ElastiCache). retention_days (1 to 35, default 7) keeps daily automatic snapshots; daily_time (hh24:mi UTC, null lets AWS choose) sets when they start. restore_snapshot_arns creates the cache from snapshots or RDB files (changing it replaces the cache). There is no final snapshot: take a manual one before a destroy."
  type = object({
    retention_days        = optional(number, 7)
    daily_time            = optional(string)
    restore_snapshot_arns = optional(list(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.backup.retention_days >= 1 && var.backup.retention_days <= 35 && floor(var.backup.retention_days) == var.backup.retention_days
    error_message = "backup.retention_days is ${var.backup.retention_days}. Allowed: a whole number from 1 to 35 (0 turns automatic backups off and is not offered)."
  }

  validation {
    condition     = var.backup.daily_time == null ? true : can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup.daily_time))
    error_message = "backup.daily_time is \"${coalesce(var.backup.daily_time, "null")}\". Allowed: null or hh24:mi in UTC (for example 03:00)."
  }

  validation {
    condition     = alltrue([for arn in var.backup.restore_snapshot_arns : can(regex("^arn:aws[a-z-]*:(elasticache:[a-z0-9-]+:[0-9]{12}:(serverlesscachesnapshot|snapshot):.+|s3:::.+/.+)$", arn))])
    error_message = "backup.restore_snapshot_arns is ${jsonencode(var.backup.restore_snapshot_arns)}. Allowed: ElastiCache snapshot ARNs (arn:<partition>:elasticache:<region>:<account>:serverlesscachesnapshot:<name>, or snapshot:<name>) or S3 object ARNs of RDB files."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips an alarm key; thresholds overrides a threshold. throttled_cmds is always created; bytes_used and ecpu default to 80 percent of their usage_limits maximum and need a threshold when that maximum is unset; evictions, curr_connections, read_latency and write_latency need a threshold. sns_topic_arn receives alarm and OK notifications."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in setunion(keys(var.alarms.thresholds), var.alarms.disabled) : contains(keys(local.alarm_catalogue), key)])
    error_message = "alarms.thresholds or alarms.disabled holds unknown keys: ${jsonencode([for key in setunion(keys(var.alarms.thresholds), var.alarms.disabled) : key if !contains(keys(local.alarm_catalogue), key)])}. Allowed: ${join(", ", keys(local.alarm_catalogue))}."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : value >= 0])
    error_message = "alarms.thresholds values must be >= 0. Negative: ${jsonencode([for key, value in var.alarms.thresholds : key if value < 0])}."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN (arn:<partition>:sns:<region>:<account>:<topic>)."
  }
}
