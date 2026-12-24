variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change stops the plan: it needs a new cache."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. No default depends on it. A change stops the plan: it needs a new cache."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change stops the plan: it needs a new cache."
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
  description = "Own name of the cache, for when <application>-<environment>-<name> is longer than the 40 characters that AWS allows. It is part of the endpoint, of the user names and of public certificate logs, so never write a secret or customer name in it. A change stops the plan: it needs a new cache."
  type        = string
  default     = null

  validation {
    condition     = length(coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")) <= 40
    error_message = "The name of the cache \"${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}\" has ${length(coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}"))} characters. AWS allows at most 40. Set cluster_name to a shorter name, such as \"shop-prod-orders\"."
  }

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")))
    error_message = "The name of the cache \"${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}\" must start with a lowercase letter and have only lowercase letters, digits and single -, not at the end. Change application and name, or set cluster_name."
  }
}

variable "tags" {
  description = "Additional tags of the cache, the users, the alarms and everything else with tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "description" {
  description = "Text about the cache, at most 255 characters. The default is \"Cache <name of the cache>\"."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) >= 1 && length(var.description) <= 255
    error_message = "description must be 1 to 255 characters. Got ${length(coalesce(var.description, "-"))}."
  }
}

variable "engine" {
  description = "valkey (default, cheaper and the choice of AWS), redis (Redis OSS) or memcached. From redis to valkey the data stays, but in two steps: see the README. A change from or to memcached stops the plan: it needs a new cache."
  type        = string
  default     = "valkey"
  nullable    = false

  validation {
    condition     = contains(["valkey", "redis", "memcached"], var.engine)
    error_message = "engine must be valkey, redis or memcached. Got \"${var.engine}\"."
  }
}

variable "engine_version" {
  description = "Major version: 7, 8 or 9 for Valkey, 7 for Redis OSS, 1.6 for Memcached. AWS keeps the minor version new by itself. A higher number for Valkey is in place and cannot be undone. For a lower number the apply fails, and the cache stays."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex({ valkey = "^([7-9]|[1-9][0-9])$", redis = "^7$", memcached = "^1\\.6$" }[var.engine], var.engine_version))
    error_message = "engine_version must be only the major version: 7, 8, 9 or later for valkey, 7 for redis and 1.6 for memcached. Got \"${var.engine_version}\" for ${var.engine}."
  }
}

variable "encryption" {
  description = "Encryption at rest: customer_key (default) uses kms_key_arn, aws_key uses the key that AWS owns. It can never be off. A change stops the plan: it needs a new cache."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key in this account and Region. Required while encryption is customer_key. Create it with security/kms. A change stops the plan: it needs a new cache."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an ID or an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "public_access" {
  description = "false (default): the cache has only private addresses in your VPC. true: it has an address on the internet, without subnets and security groups, so only the IAM login protects it. Needs Valkey 9 and only IAM users. A change stops the plan: it needs a new cache."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.public_access || var.engine == "valkey" && try(tonumber(var.engine_version) >= 9, false)
    error_message = "public_access works only with engine valkey and engine_version 9 or later. Got ${var.engine} ${var.engine_version}."
  }

  validation {
    condition     = !var.public_access || alltrue([for user in values(var.users) : user.password == null])
    error_message = "public_access works only with IAM users. Take password out of these users: ${join(", ", [for label, user in var.users : label if user.password != null])}."
  }
}

variable "subnet_ids" {
  description = "Two or three private subnets of one VPC, each in another zone. Each needs at least three free addresses. Required, except with public_access. A change stops the plan: it needs a new cache."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for subnet in var.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", subnet))])
    error_message = "subnet_ids must be subnet IDs. Got ${jsonencode(var.subnet_ids)}."
  }

  validation {
    condition     = var.public_access ? length(var.subnet_ids) == 0 : contains([2, 3], length(var.subnet_ids)) && length(distinct(var.subnet_ids)) == length(var.subnet_ids)
    error_message = "subnet_ids needs two or three different subnets, and none with public_access. Got ${length(var.subnet_ids)}: ${jsonencode(var.subnet_ids)}."
  }
}

variable "security_group_ids" {
  description = "Your security groups for the cache. They must allow the ports from the apps: 6379 and 6380, or 11211 and 11212 for Memcached. The module opens nothing itself. Required, except with public_access."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = (length(var.security_group_ids) == 0) == var.public_access && alltrue([for group in var.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", group))])
    error_message = "security_group_ids needs at least one security group ID, and none with public_access. Without one, AWS takes the default group of the VPC. Got ${jsonencode(var.security_group_ids)}."
  }

  validation {
    condition     = length(distinct(var.security_group_ids)) == length(var.security_group_ids)
    error_message = "security_group_ids must not name a group twice. Got ${jsonencode(var.security_group_ids)}."
  }
}

variable "network_type" {
  description = "ipv4 (default), ipv6 or dual_stack. The subnets must fit: ipv6 needs subnets with only IPv6, dual_stack needs both. A change stops the plan: it needs a new cache."
  type        = string
  default     = "ipv4"
  nullable    = false

  validation {
    condition     = contains(["ipv4", "ipv6", "dual_stack"], var.network_type)
    error_message = "network_type must be ipv4, ipv6 or dual_stack. Got \"${var.network_type}\"."
  }
}

variable "users" {
  description = "Users for Valkey and Redis OSS, by a label of yours. AWS gets the name <name of the cache>-<label>. access_string says what the user may do, such as \"on ~* +@all\" for everything; write it in the order on, keys, channels, -@all or +@all, commands. Without password the user logs in with IAM: give the role of the app connect_policy_json[<label>]. password = { secret_arn, secret_version_id, password_version } reads the password from your secret: JSON with the key password, or only the password. Raise password_version to send the new value. At least one user, or user_group_id."
  type = map(object({
    access_string = string
    password = optional(object({
      secret_arn        = string
      secret_version_id = optional(string, null)
      password_version  = optional(number, 1)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = var.engine == "memcached" ? length(var.users) == 0 && var.user_group_id == null : (length(var.users) > 0) != (var.user_group_id != null)
    error_message = "Valkey and Redis OSS need either users or user_group_id, or everybody in the network could read the cache. Memcached has no users: leave both out. Got engine \"${var.engine}\", ${length(var.users)} users and user_group_id \"${coalesce(var.user_group_id, "null")}\"."
  }

  validation {
    condition     = length(var.users) <= 99
    error_message = "users allows at most 99 entries: AWS takes 100 for one cache, and one can be the locked default user. Got ${length(var.users)}."
  }

  validation {
    condition     = alltrue([for label in keys(var.users) : can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && label != "default" && length("${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}-${label}") <= 40])
    error_message = "users labels must have only lowercase letters, digits and single -, must not be default, and <name of the cache>-<label> is at most 40 characters. Got ${join(", ", [for label in keys(var.users) : "${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}-${label}"])}. Shorten the label or set cluster_name."
  }

  validation {
    condition     = length(var.users) == 0 || var.engine != "redis" || length("${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}-default") <= 40
    error_message = "With Redis OSS the module adds the locked user <name of the cache>-default, so the name of the cache is at most 32 characters. Got \"${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}\". Set cluster_name."
  }

  validation {
    condition     = alltrue([for user in values(var.users) : try(can(regex("^(on|off) ", user.access_string)) && can(regex(" [+-]@all( |$)", user.access_string)), false)])
    error_message = "users[*].access_string must start with on or off and must have +@all or -@all, because AWS adds them itself and every plan would show a change. Got ${jsonencode({ for label, user in var.users : label => try(user.access_string, null) })}."
  }

  validation {
    condition     = alltrue([for user in values(var.users) : try(!can(regex("(^| )(nopass|resetpass|reset|[><#!][^ ]*)( |$)", user.access_string)), false)])
    error_message = "users[*].access_string must not have a password, nopass, resetpass or reset: AWS refuses them. Use password with the ARN of a secret. Check the labels ${join(", ", keys(var.users))}."
  }

  validation {
    condition     = alltrue([for user in values(var.users) : try(user.password, null) == null ? true : try(can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", user.password.secret_arn)), false)])
    error_message = "users[*].password.secret_arn must be the ARN of a secret. Got ${jsonencode({ for label, user in var.users : label => try(user.password.secret_arn, null) })}."
  }

  validation {
    condition     = alltrue([for user in values(var.users) : try(user.password, null) == null ? true : try(user.password.password_version >= 1 && floor(user.password.password_version) == user.password.password_version, false)])
    error_message = "users[*].password.password_version must be a whole number from 1. Got ${jsonencode({ for label, user in var.users : label => try(user.password.password_version, null) })}."
  }
}

variable "user_group_id" {
  description = "ID of a user group that you made, in place of users, for example to use the same users for several caches. Its engine must fit: a Redis OSS cache needs a REDIS group. The module does not check who is in it."
  type        = string
  default     = null

  validation {
    condition     = var.user_group_id == null ? true : can(regex("^[a-zA-Z][a-zA-Z0-9.]*(-[a-zA-Z0-9.]+)*$", var.user_group_id)) && length(var.user_group_id) <= 40
    error_message = "user_group_id must be the ID of a user group, at most 40 characters. Got \"${coalesce(var.user_group_id, "null")}\"."
  }
}

variable "usage_limits" {
  description = "Limits for the size and the traffic. By default there are none, and the cache grows with the use and the bill. storage_gb: 1 to 5000. ecpu_per_second: 1000 to 15000000. max is the most you pay for: above it AWS removes items or slows down requests. min is always ready, and you pay for it also without traffic. To take away one number, see the README."
  type = object({
    storage_gb      = optional(object({ min = optional(number, null), max = optional(number, null) }), null)
    ecpu_per_second = optional(object({ min = optional(number, null), max = optional(number, null) }), null)
  })
  default = null

  validation {
    condition     = var.usage_limits == null ? true : anytrue([for limit in [var.usage_limits.storage_gb, var.usage_limits.ecpu_per_second] : limit != null]) && alltrue([for limit in [var.usage_limits.storage_gb, var.usage_limits.ecpu_per_second] : limit == null ? true : limit.min != null || limit.max != null])
    error_message = "usage_limits needs storage_gb or ecpu_per_second, each with min or max. Leave it out for no limits. Got ${jsonencode(var.usage_limits)}."
  }

  validation {
    condition     = alltrue([for value in [try(var.usage_limits.storage_gb.min, null), try(var.usage_limits.storage_gb.max, null)] : value == null ? true : value >= 1 && value <= 5000 && floor(value) == value])
    error_message = "usage_limits.storage_gb takes whole numbers from 1 to 5000. Got ${jsonencode(try(var.usage_limits.storage_gb, null))}."
  }

  validation {
    condition     = alltrue([for value in [try(var.usage_limits.ecpu_per_second.min, null), try(var.usage_limits.ecpu_per_second.max, null)] : value == null ? true : value >= 1000 && value <= 15000000 && floor(value) == value])
    error_message = "usage_limits.ecpu_per_second takes whole numbers from 1000 to 15000000. Got ${jsonencode(try(var.usage_limits.ecpu_per_second, null))}."
  }

  validation {
    condition     = alltrue([for limit in [try(var.usage_limits.storage_gb, null), try(var.usage_limits.ecpu_per_second, null)] : try(limit.min <= limit.max, true)])
    error_message = "usage_limits: min must not be more than max. Got ${jsonencode(var.usage_limits)}."
  }
}

variable "backup_retention_days" {
  description = "Days that the daily backup is kept, 0 to 35. 0 turns the backups off. The default is 1. Count on it that AWS deletes them together with the cache."
  type        = number
  default     = 1
  nullable    = false

  validation {
    condition     = var.backup_retention_days >= 0 && var.backup_retention_days <= 35 && floor(var.backup_retention_days) == var.backup_retention_days
    error_message = "backup_retention_days must be a whole number from 0 to 35. Got ${var.backup_retention_days}."
  }
}

variable "backup_window" {
  description = "Time in UTC when the daily backup starts, such as 03:00. By default AWS picks it. Removing it later keeps the last time."
  type        = string
  default     = null

  validation {
    condition     = var.backup_window == null ? true : can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup_window))
    error_message = "backup_window must be one time such as 03:00, in UTC. Got \"${coalesce(var.backup_window, "null")}\"."
  }

  validation {
    condition     = var.backup_window == null || var.backup_retention_days > 0
    error_message = "backup_window needs backups. Set backup_retention_days to 1 or more, or leave backup_window out."
  }
}

variable "restore" {
  description = "Fills a new cache from backups: snapshot_arns are ARNs of ElastiCache snapshots of this account and Region, or of RDB files in S3. It counts only when the cache is made; later changes are ignored."
  type        = object({ snapshot_arns = list(string) })
  default     = null

  validation {
    condition     = var.restore == null ? true : try(length(var.restore.snapshot_arns) > 0 && alltrue([for arn in var.restore.snapshot_arns : can(regex("^arn:aws[a-z-]*:(elasticache:[a-z0-9-]+:[0-9]{12}:(serverlesscachesnapshot|snapshot):[A-Za-z0-9.:-]+|s3:::[^,]+/[^,]+)$", arn))]), false)
    error_message = "restore.snapshot_arns needs at least one ARN of an ElastiCache snapshot or of an RDB file in S3, without a comma. Got ${jsonencode(try(var.restore.snapshot_arns, null))}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them. storage and ecpu exist with a max in usage_limits or an entry in thresholds; connections, evictions, hit_rate, read_latency and write_latency only with an entry in thresholds. The README lists all keys."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), concat(["connections", "ecpu", "evictions", "read_latency", "storage", "throttled", "write_latency", "hit_rate"], var.engine == "memcached" ? [] : ["denied_commands", "denied_keys", "iam_throttled", "login_failures"]))) == 0
    error_message = "alarms.disabled and thresholds take connections, ecpu, evictions, hit_rate, read_latency, storage, throttled and write_latency, and for Valkey and Redis OSS also denied_commands, denied_keys, iam_throttled and login_failures. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))} for ${var.engine}."
  }

  validation {
    condition     = alltrue([for key, threshold in var.alarms.thresholds : try(threshold >= 0 && (threshold <= 100 || !contains(["hit_rate"], key)), false)])
    error_message = "alarms.thresholds must be 0 or more, and at most 100 for percent values. Got ${jsonencode(var.alarms.thresholds)}."
  }
}

variable "alerts" {
  description = "Messages about this cache to an SNS topic, by your own label, off by default. events: failed (a change did not work), deleted, limit_near, snapshot_failed and changed (made, changed, backup done); default all but changed. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["deleted", "failed", "limit_near", "snapshot_failed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-elasticache-serverless-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-elasticache-serverless-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["changed", "deleted", "failed", "limit_near", "snapshot_failed"])) == 0, false)])
    error_message = "alerts[*].events takes failed, deleted, limit_near, snapshot_failed and changed, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }
}
