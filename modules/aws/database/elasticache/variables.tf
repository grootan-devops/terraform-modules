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
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change stops the plan: it needs a new cache."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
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

variable "type" {
  description = "serverless (default) grows and shrinks by itself and is paid by use, without nodes to choose. cluster has nodes of a size that you choose in node_type, paid by the hour. An input that does not fit the type stops the plan. A change of type stops the plan: it needs a new cache."
  type        = string
  default     = "serverless"
  nullable    = false

  validation {
    condition     = contains(["serverless", "cluster"], var.type)
    error_message = "type must be serverless or cluster. Got \"${var.type}\"."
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
  description = "serverless: only the major version, 7, 8 or 9 for Valkey, 7 for Redis OSS, 1.6 for Memcached; AWS keeps the minor version new by itself. cluster: 7.2, 8.0 or later for Valkey, such as 9.1; 7.0 or 7.1 for Redis OSS; 1.6.6 or later for Memcached, such as 1.6.22. A higher version is in place and cannot be undone, but empties Memcached on nodes. For a lower one the apply fails, and the cache stays. Required, except with global.id."
  type        = string
  default     = null

  validation {
    condition     = (var.engine_version == null) == (!try(var.global.create, true))
    error_message = "engine_version is required, except with global.id, where it comes from the first cluster. Got \"${coalesce(var.engine_version, "null")}\"."
  }

  validation {
    condition     = var.type != "serverless" || var.engine_version == null ? true : can(regex({ valkey = "^([7-9]|[1-9][0-9])$", redis = "^7$", memcached = "^1\\.6$" }[var.engine], var.engine_version))
    error_message = "engine_version of a serverless cache must be only the major version: 7, 8, 9 or later for valkey, 7 for redis and 1.6 for memcached. Got \"${coalesce(var.engine_version, "null")}\" for ${var.engine}."
  }

  validation {
    condition     = var.type != "cluster" || var.engine_version == null ? true : can(regex({ valkey = "^(7\\.2|[89]\\.[0-9]+)$", redis = "^7\\.[01]$", memcached = "^1\\.6\\.([6-9]|[1-9][0-9])$" }[var.engine], var.engine_version))
    error_message = "engine_version of a cluster must be 7.2, 8.x or 9.x for valkey, 7.0 or 7.1 for redis, and 1.6.6 or later for memcached. Redis OSS 6 and older are refused: they are in extended support, or go there on 2027-02-01. Got \"${coalesce(var.engine_version, "null")}\" for ${var.engine}."
  }
}

variable "encryption" {
  description = "Encryption at rest: customer_key (default) uses kms_key_arn, aws_key uses the key that AWS owns. off is only for Memcached with type cluster, which takes only off: AWS cannot encrypt it on nodes. A change stops the plan: it needs a new cache."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key", "off"], var.encryption)
    error_message = "encryption must be customer_key, aws_key or off. Got \"${var.encryption}\"."
  }

  validation {
    condition     = (var.encryption == "off") == (var.type == "cluster" && var.engine == "memcached")
    error_message = "Memcached on nodes has no encryption at rest: set encryption = \"off\" to say that you know it, or use type serverless, which encrypts. Everything else is always encrypted, so off is refused. Got \"${var.encryption}\" for ${var.engine} with type ${var.type}."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key in this account and Region, for the cache, its backups and its logs. Required while encryption is customer_key. Create it with security/kms. A change stops the plan: it needs a new cache."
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

variable "subnet_ids" {
  description = "Private subnets of one VPC. serverless: two or three, each in another zone and with at least three free addresses, and a change stops the plan. cluster: at least two in different zones, except for a single node; AWS spreads the nodes over their zones, and a subnet with a node cannot be taken away. Required, except with public_access."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for subnet in var.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", subnet))])
    error_message = "subnet_ids must be subnet IDs. Got ${jsonencode(var.subnet_ids)}."
  }

  validation {
    condition     = var.type != "serverless" ? true : var.public_access ? length(var.subnet_ids) == 0 : contains([2, 3], length(var.subnet_ids)) && length(distinct(var.subnet_ids)) == length(var.subnet_ids)
    error_message = "subnet_ids of a serverless cache needs two or three different subnets, and none with public_access. Got ${length(var.subnet_ids)}: ${jsonencode(var.subnet_ids)}."
  }

  validation {
    condition     = var.type != "cluster" ? true : length(var.subnet_ids) >= ((var.engine == "memcached" ? coalesce(try(var.memcached.nodes, null), 1) > 1 : coalesce(var.replicas, 0) > 0) ? 2 : 1) && length(var.subnet_ids) <= 20 && length(distinct(var.subnet_ids)) == length(var.subnet_ids)
    error_message = "subnet_ids of a cluster needs 1 to 20 different subnets, and at least two in different zones with a replica or with more than one Memcached node. Got ${length(var.subnet_ids)}: ${jsonencode(var.subnet_ids)}."
  }
}

variable "security_group_ids" {
  description = "Your security groups for the cache. They must allow the ports from the apps. serverless: 6379 and 6380, or 11211 and 11212 for Memcached. cluster: 6379, or 11211 for Memcached, or your port. The module opens nothing itself. Required, except with public_access."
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
  description = "ipv4 (default), ipv6 or dual_stack. The subnets must fit: ipv6 needs subnets with only IPv6, dual_stack needs both. Clients find the nodes of a cluster over IPv6 only with ipv6. A change stops the plan: it needs a new cache."
  type        = string
  default     = "ipv4"
  nullable    = false

  validation {
    condition     = contains(["ipv4", "ipv6", "dual_stack"], var.network_type)
    error_message = "network_type must be ipv4, ipv6 or dual_stack. Got \"${var.network_type}\"."
  }

  validation {
    condition     = var.network_type == "ipv4" || var.global == null
    error_message = "A global datastore works only with network_type ipv4. Got \"${var.network_type}\"."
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

variable "backup_retention_days" {
  description = "Days that the daily backup is kept, 0 to 35. The default is 1. 0 turns the backups off. AWS deletes these backups together with the cache; the final_snapshot of a cluster stays. Not for Memcached with type cluster, which has no backups."
  type        = number
  default     = null

  validation {
    condition     = var.backup_retention_days == null ? true : var.backup_retention_days >= 0 && var.backup_retention_days <= 35 && floor(var.backup_retention_days) == var.backup_retention_days
    error_message = "backup_retention_days must be a whole number from 0 to 35. Got ${coalesce(var.backup_retention_days, 0)}."
  }

  validation {
    condition     = var.type != "cluster" || var.engine != "memcached" || var.backup_retention_days == null
    error_message = "backup_retention_days does nothing for Memcached with type cluster. Leave it out."
  }
}

variable "backup_window" {
  description = "Daily time for the backup in UTC. serverless: the start, such as 03:00. cluster: at least 60 minutes, such as 03:00-04:00. By default AWS picks it. Removing it later keeps the last one."
  type        = string
  default     = null

  validation {
    condition     = var.type != "serverless" || var.backup_window == null ? true : can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup_window))
    error_message = "backup_window of a serverless cache must be one time such as 03:00, in UTC. Got \"${coalesce(var.backup_window, "null")}\"."
  }

  validation {
    condition     = var.type != "cluster" || var.backup_window == null ? true : can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup_window)) && try((tonumber(substr(var.backup_window, 6, 2)) * 60 + tonumber(substr(var.backup_window, 9, 2)) - tonumber(substr(var.backup_window, 0, 2)) * 60 - tonumber(substr(var.backup_window, 3, 2)) + 1440) % 1440 >= 60, false)
    error_message = "backup_window of a cluster must look like 03:00-04:00, in UTC, and be at least 60 minutes long. Got \"${coalesce(var.backup_window, "null")}\"."
  }

  validation {
    condition     = var.backup_window == null || coalesce(var.backup_retention_days, 1) > 0
    error_message = "backup_window needs backups. Set backup_retention_days to 1 or more, or leave backup_window out."
  }

  validation {
    condition     = var.type != "cluster" || var.engine != "memcached" || var.backup_window == null
    error_message = "backup_window does nothing for Memcached with type cluster. Leave it out."
  }
}

variable "restore" {
  description = "Fills a new cache from backups. serverless: snapshot_arns are ARNs of ElastiCache snapshots of this account and Region, or of RDB files in S3. cluster: snapshot_name is the name of an ElastiCache snapshot of this account and Region, or s3_arns are RDB files in S3, only with cluster_mode disabled. It counts only when the cache is made; later changes are ignored."
  type = object({
    snapshot_arns = optional(list(string), null)
    snapshot_name = optional(string, null)
    s3_arns       = optional(list(string), null)
  })
  default = null

  validation {
    condition     = var.type != "serverless" || var.restore == null ? true : try(length(var.restore.snapshot_arns) > 0 && alltrue([for arn in var.restore.snapshot_arns : can(regex("^arn:aws[a-z-]*:(elasticache:[a-z0-9-]+:[0-9]{12}:(serverlesscachesnapshot|snapshot):[A-Za-z0-9.:-]+|s3:::[^,]+/[^,]+)$", arn))]) && var.restore.snapshot_name == null && var.restore.s3_arns == null, false)
    error_message = "restore of a serverless cache takes only snapshot_arns, with at least one ARN of an ElastiCache snapshot or of an RDB file in S3, without a comma. Got ${jsonencode(var.restore)}."
  }

  validation {
    condition     = var.type != "cluster" || var.restore == null ? true : var.restore.snapshot_arns == null && (var.restore.snapshot_name != null) != (var.restore.s3_arns != null)
    error_message = "restore of a cluster takes either snapshot_name or s3_arns. Got ${jsonencode(var.restore)}."
  }

  validation {
    condition     = var.type != "cluster" || try(var.restore.s3_arns, null) == null ? true : var.cluster_mode == "disabled" && length(var.restore.s3_arns) > 0 && alltrue([for arn in var.restore.s3_arns : can(regex("^arn:aws[a-z-]*:s3:::[^,]+/[^,]+$", arn))])
    error_message = "restore.s3_arns needs cluster_mode disabled and at least one ARN of a file in S3, without a comma. Got ${jsonencode(try(var.restore.s3_arns, null))} and cluster_mode \"${var.cluster_mode}\"."
  }

  validation {
    condition     = var.type != "cluster" || var.engine != "memcached" || var.restore == null
    error_message = "restore does nothing for Memcached with type cluster. Leave it out."
  }

  validation {
    condition     = try(var.global.create, true) || var.restore == null
    error_message = "restore does nothing: the data comes from the first cluster of the global datastore. Leave it out together with global.id."
  }
}

variable "public_access" {
  description = "Only for type serverless. false (default): the cache has only private addresses in your VPC. true: it has an address on the internet, without subnets and security groups, so only the IAM login protects it. Needs Valkey 9 and only IAM users. A change stops the plan: it needs a new cache."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = var.type == "serverless" || !var.public_access
    error_message = "public_access is only for type serverless. A cluster has only private addresses."
  }

  validation {
    condition     = !var.public_access || var.engine == "valkey" && try(tonumber(var.engine_version) >= 9, false)
    error_message = "public_access works only with engine valkey and engine_version 9 or later. Got ${var.engine} ${coalesce(var.engine_version, "null")}."
  }

  validation {
    condition     = !var.public_access || alltrue([for user in values(var.users) : user.password == null])
    error_message = "public_access works only with IAM users. Take password out of these users: ${join(", ", [for label, user in var.users : label if user.password != null])}."
  }
}

variable "usage_limits" {
  description = "Only for type serverless. Limits for the size and the traffic. By default there are none, and the cache grows with the use and the bill. storage_gb: 1 to 5000. ecpu_per_second: 1000 to 15000000. max is the most you pay for: above it AWS removes items or slows down requests. min is always ready, and you pay for it also without traffic. To take away one number, see the README."
  type = object({
    storage_gb      = optional(object({ min = optional(number, null), max = optional(number, null) }), null)
    ecpu_per_second = optional(object({ min = optional(number, null), max = optional(number, null) }), null)
  })
  default = null

  validation {
    condition     = var.type == "serverless" || var.usage_limits == null
    error_message = "usage_limits is only for type serverless. The size of a cluster comes from node_type, shards and replicas."
  }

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

variable "node_type" {
  description = "Only for type cluster. Size of every node. Start with cache.t4g.micro, the smallest ARM size, and take a larger one, such as cache.r7g.large, when the load needs it. A type with gd, such as cache.r7gd.xlarge, also keeps data on a disk (data tiering). Another size is in place for Valkey and Redis OSS; for Memcached, and between types with and without gd, the plan stops. Required, except with global.id."
  type        = string
  default     = null

  validation {
    condition     = var.type == "cluster" || var.node_type == null
    error_message = "node_type is only for type cluster. A serverless cache has no nodes: use usage_limits, or set type = \"cluster\"."
  }

  validation {
    condition     = var.type != "cluster" || (var.node_type == null) == (!try(var.global.create, true))
    error_message = "node_type is required for type cluster, except with global.id, where it comes from the first cluster. Got \"${coalesce(var.node_type, "null")}\"."
  }

  validation {
    condition     = var.node_type == null ? true : can(regex("^cache\\.(t(3|4g)\\.(micro|small|medium)|(m|r)5\\.(large|xlarge|2xlarge|4xlarge|12xlarge|24xlarge)|(m6g|m7g|m8g|r6g|r7g|r8g|c7gn|c8gn)\\.(large|xlarge|2xlarge|4xlarge|8xlarge|12xlarge|16xlarge)|r[678]gd\\.(xlarge|2xlarge|4xlarge|8xlarge|12xlarge|16xlarge))$", var.node_type))
    error_message = "node_type must be a type of the families t3, t4g, m5, m6g, m7g, m8g, r5, r6g, r7g, r8g, c7gn, c8gn, r6gd, r7gd or r8gd, such as cache.r7g.large. Got \"${coalesce(var.node_type, "null")}\"."
  }

  validation {
    condition     = var.node_type == null ? true : !(var.engine == "redis" && can(regex("^cache\\.([mr]8g|c8gn|r[78]gd)\\.", var.node_type)) || var.engine == "memcached" && can(regex("gd\\.", var.node_type)))
    error_message = "AWS does not offer node_type \"${coalesce(var.node_type, "null")}\" for ${var.engine}. The families m8g, r8g, c8gn, r7gd and r8gd need Valkey, and Memcached has none with gd."
  }

  validation {
    condition     = !try(var.global.create, false) || !can(regex("^cache\\.t", var.node_type))
    error_message = "A global datastore needs a node_type of the size large or more, not t3 or t4g. Got \"${coalesce(var.node_type, "null")}\"."
  }
}

variable "cluster_mode" {
  description = "Only for type cluster. Valkey and Redis OSS: disabled (default) keeps all data on one primary. enabled spreads it over shards, and the app needs a client for clusters. compatible is only the step between them for a running cache. There is no way back from enabled."
  type        = string
  default     = "disabled"
  nullable    = false

  validation {
    condition     = var.type == "cluster" || var.cluster_mode == "disabled"
    error_message = "cluster_mode is only for type cluster. A serverless cache always works like cluster_mode enabled. Leave it out."
  }

  validation {
    condition     = contains(["disabled", "compatible", "enabled"], var.cluster_mode)
    error_message = "cluster_mode must be disabled, compatible or enabled. Got \"${var.cluster_mode}\"."
  }

  validation {
    condition     = var.cluster_mode != "compatible" || coalesce(var.replicas, 0) > 0
    error_message = "cluster_mode compatible needs replicas = 1 or more, because AWS wants the automatic failover for this step."
  }

  validation {
    condition     = var.engine != "memcached" || var.cluster_mode == "disabled"
    error_message = "cluster_mode does nothing for Memcached. Leave it out."
  }
}

variable "shards" {
  description = "Only for type cluster. Number of shards with cluster_mode enabled, 1 to 500. The default is 1. More than 90 nodes in all need a higher quota. Can change at any time. With auto_scaling.shards it is only the number at the start."
  type        = number
  default     = null

  validation {
    condition     = var.type == "cluster" || var.shards == null
    error_message = "shards is only for type cluster. A serverless cache does this by itself. Leave it out."
  }

  validation {
    condition     = var.shards == null ? true : var.shards >= 1 && var.shards <= 500 && floor(var.shards) == var.shards
    error_message = "shards must be a whole number from 1 to 500. Got ${coalesce(var.shards, 0)}."
  }

  validation {
    condition     = var.shards == null || var.cluster_mode == "enabled"
    error_message = "shards needs cluster_mode enabled. Got cluster_mode \"${var.cluster_mode}\"."
  }

  validation {
    condition     = try(var.global.create, true) || var.shards == null
    error_message = "shards comes from the first cluster of the global datastore. Leave it out together with global.id."
  }
}

variable "replicas" {
  description = "Only for type cluster. Copies of the primary, for each shard, 0 to 5, for reads and for a failure. The default is 0: when the only node of a shard or its zone fails, the shard is down until AWS has a new node, and its content is gone. For high availability set 1 or more, with subnets in two or more zones: the nodes are then in several zones, and a replica takes over. With auto_scaling.replicas set it to min or more; it is only the number at the start."
  type        = number
  default     = null

  validation {
    condition     = var.type == "cluster" || var.replicas == null
    error_message = "replicas is only for type cluster. A serverless cache does this by itself. Leave it out."
  }

  validation {
    condition     = var.replicas == null ? true : var.replicas >= 0 && var.replicas <= 5 && floor(var.replicas) == var.replicas
    error_message = "replicas must be a whole number from 0 to 5. Got ${coalesce(var.replicas, 0)}."
  }

  validation {
    condition     = var.engine != "memcached" || var.replicas == null
    error_message = "replicas does nothing for Memcached. Leave it out."
  }
}

variable "memcached" {
  description = "Only for type cluster with Memcached. nodes: 1 (default) to 60; each one has another part of the items, so a lost node loses its part, and with one node everything. More nodes are spread over several zones and need subnets in two or more zones. tls: true (default) encrypts the connection; false when your client has no TLS, then everybody on the network path can read the items. A change of tls stops the plan."
  type = object({
    nodes = optional(number, 1)
    tls   = optional(bool, true)
  })
  default = null

  validation {
    condition     = var.type == "cluster" || var.memcached == null
    error_message = "memcached is only for type cluster. A serverless cache has no nodes to count, and always TLS. Leave it out."
  }

  validation {
    condition     = var.memcached == null || var.engine == "memcached"
    error_message = "memcached is only for engine memcached. For ${var.engine} use replicas and shards."
  }

  validation {
    condition     = var.memcached == null ? true : var.memcached.nodes >= 1 && var.memcached.nodes <= 60 && floor(var.memcached.nodes) == var.memcached.nodes
    error_message = "memcached.nodes must be a whole number from 1 to 60. Got ${try(var.memcached.nodes, 0)}."
  }

  validation {
    condition     = var.engine != "memcached" || !coalesce(try(var.memcached.tls, null), true) || try(tonumber(split(".", var.engine_version)[2]) >= 12, true)
    error_message = "TLS for Memcached needs engine_version 1.6.12 or later. Got \"${coalesce(var.engine_version, "null")}\"."
  }
}

variable "port" {
  description = "Only for type cluster. Port of every node. The default is 6379, or 11211 for Memcached. A change stops the plan: it needs a new cache."
  type        = number
  default     = null

  validation {
    condition     = var.type == "cluster" || var.port == null
    error_message = "port is only for type cluster. A serverless cache has the ports 6379 and 6380, or 11211 and 11212 for Memcached."
  }

  validation {
    condition     = var.port == null ? true : var.port >= 1 && var.port <= 65535 && floor(var.port) == var.port
    error_message = "port must be a whole number from 1 to 65535. Got ${coalesce(var.port, 0)}."
  }
}

variable "parameters" {
  description = "Only for type cluster. Settings of the engine, by name, such as { maxmemory-policy = \"allkeys-lru\" }. Most count at once, some only after a restart of the nodes: see the README. cluster-enabled is set by cluster_mode."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = var.type == "cluster" || length(var.parameters) == 0
    error_message = "parameters is only for type cluster. AWS has no settings of the engine for a serverless cache."
  }

  validation {
    condition     = !contains(keys(var.parameters), "cluster-enabled") && alltrue([for name, value in var.parameters : can(regex("^[a-z0-9_-]+$", name)) && value != null])
    error_message = "parameters takes names in lowercase with a value, and not cluster-enabled: use cluster_mode. Got ${jsonencode(var.parameters)}."
  }

  validation {
    condition     = !can(regex("gd\\.", var.node_type)) || contains(["volatile-lru", "allkeys-lru", "noeviction", "volatile-lfu", "allkeys-lfu"], lookup(var.parameters, "maxmemory-policy", "volatile-lru"))
    error_message = "With data tiering, maxmemory-policy must be volatile-lru, allkeys-lru, noeviction, volatile-lfu or allkeys-lfu. Got \"${coalesce(lookup(var.parameters, "maxmemory-policy", "volatile-lru"), "null")}\"."
  }

  validation {
    condition     = try(var.global.create, true) || length(var.parameters) == 0
    error_message = "parameters come from the first cluster of the global datastore. Leave it out together with global.id."
  }
}

variable "durability" {
  description = "Only for type cluster. Valkey 9 keeps writes also in a log over several zones. sync: no confirmed write is lost, but writes are slower and each node costs more. async: up to 10 seconds can be lost. disabled: off. By default the module sends nothing, and AWS keeps it off. Needs cluster_mode enabled, a replica, and the families m6g, m7g, m8g, r6g, r7g, r8g, c7gn or c8gn. A change stops the plan: see the README."
  type        = string
  default     = null

  validation {
    condition     = var.type == "cluster" || var.durability == null
    error_message = "durability is only for type cluster. AWS does not offer it for a serverless cache."
  }

  validation {
    condition     = var.durability == null ? true : contains(["sync", "async", "disabled"], var.durability)
    error_message = "durability must be sync, async or disabled. Got \"${coalesce(var.durability, "null")}\"."
  }

  validation {
    condition     = var.durability == null ? true : var.engine == "valkey" && try(tonumber(split(".", var.engine_version)[0]) >= 9, false)
    error_message = "durability needs engine valkey with engine_version 9.0 or later. Got ${var.engine} \"${coalesce(var.engine_version, "null")}\"."
  }

  validation {
    condition     = !contains(["sync", "async"], coalesce(var.durability, "disabled")) || var.cluster_mode == "enabled" && coalesce(var.replicas, 0) > 0 && !try(var.global.create, false) && can(regex("^cache\\.([mr][678]g|c[78]gn)\\.", var.node_type))
    error_message = "durability needs cluster_mode enabled, replicas = 1 or more, no global datastore, and a node_type of the families m6g, m7g, m8g, r6g, r7g, r8g, c7gn or c8gn. Got cluster_mode \"${var.cluster_mode}\" and node_type \"${coalesce(var.node_type, "null")}\"."
  }
}

variable "auto_scaling" {
  description = "Only for type cluster. Changes the number of shards or replicas by itself, off by default. min and max: the limits. target_percent: the use that AWS aims at. shards.metric: cpu (default) or memory. scale_in = false never takes nodes away. wait_after_adding_seconds and wait_after_removing_seconds: how long AWS waits after a change, 0 to 86400, 600 by default of 600. Needs cluster_mode enabled, a size of large, xlarge or 2xlarge, and no global datastore. Then shards and replicas are only the numbers at the start. schedules: another min and max at the time in expression, such as cron(0 7 ? * MON-FRI *), in timezone, by a label of yours. start and end, in UTC such as 2027-11-20T00:00:00Z, limit a schedule to these dates."
  type = object({
    shards = optional(object({
      min                         = number
      max                         = number
      metric                      = optional(string, "cpu")
      target_percent              = optional(number, 60)
      wait_after_adding_seconds   = optional(number, 600)
      wait_after_removing_seconds = optional(number, 600)
      scale_in                    = optional(bool, true)
      schedules = optional(map(object({
        expression = string
        timezone   = optional(string, "UTC")
        min        = number
        max        = number
        start      = optional(string, null)
        end        = optional(string, null)
      })), {})
    }), null)
    replicas = optional(object({
      min                         = number
      max                         = number
      target_percent              = optional(number, 60)
      wait_after_adding_seconds   = optional(number, 600)
      wait_after_removing_seconds = optional(number, 600)
      scale_in                    = optional(bool, true)
      schedules = optional(map(object({
        expression = string
        timezone   = optional(string, "UTC")
        min        = number
        max        = number
        start      = optional(string, null)
        end        = optional(string, null)
      })), {})
    }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.type == "cluster" || var.auto_scaling.shards == null && var.auto_scaling.replicas == null
    error_message = "auto_scaling is only for type cluster. A serverless cache does this by itself. Leave it out."
  }

  validation {
    condition     = var.auto_scaling.shards == null && var.auto_scaling.replicas == null || var.cluster_mode == "enabled" && var.global == null && can(regex("^cache\\.([mr][5678]g?d?|c[78]gn)\\.(large|xlarge|2xlarge)$", var.node_type))
    error_message = "auto_scaling needs cluster_mode enabled, no global datastore, and a node_type of the size large, xlarge or 2xlarge. Got cluster_mode \"${var.cluster_mode}\" and node_type \"${coalesce(var.node_type, "null")}\"."
  }

  validation {
    condition     = var.auto_scaling.shards == null ? true : try(var.auto_scaling.shards.min >= 1 && var.auto_scaling.shards.max <= 500 && var.auto_scaling.shards.min <= var.auto_scaling.shards.max && alltrue([for value in [var.auto_scaling.shards.min, var.auto_scaling.shards.max] : floor(value) == value]) && coalesce(var.shards, 1) >= var.auto_scaling.shards.min && coalesce(var.shards, 1) <= var.auto_scaling.shards.max, false)
    error_message = "auto_scaling.shards: min and max are whole numbers from 1 to 500, and shards must be between them. Got ${jsonencode(var.auto_scaling.shards)} and shards ${coalesce(var.shards, 1)}."
  }

  validation {
    condition     = var.auto_scaling.replicas == null ? true : try(var.auto_scaling.replicas.min >= 1 && var.auto_scaling.replicas.max <= 5 && var.auto_scaling.replicas.min <= var.auto_scaling.replicas.max && alltrue([for value in [var.auto_scaling.replicas.min, var.auto_scaling.replicas.max] : floor(value) == value]) && coalesce(var.replicas, 0) >= var.auto_scaling.replicas.min && coalesce(var.replicas, 0) <= var.auto_scaling.replicas.max, false)
    error_message = "auto_scaling.replicas: min and max are whole numbers from 1 to 5, and replicas must be between them, so set replicas to min or more. Got ${jsonencode(var.auto_scaling.replicas)} and replicas ${coalesce(var.replicas, 0)}."
  }

  validation {
    condition     = alltrue(flatten([for part, limit in { shards = 500, replicas = 5 } : [for label, item in try(var.auto_scaling[part].schedules, {}) : try(can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && length(label) <= 64 && can(regex("^(cron|rate|at)[(].+[)]$", item.expression)) && can(regex("^[A-Za-z0-9_+/-]{1,50}$", item.timezone)) && floor(item.min) == item.min && floor(item.max) == item.max && item.min <= item.max && item.min >= 1 && item.max <= limit, false)]]))
    error_message = "auto_scaling.shards.schedules and replicas.schedules need labels of lowercase letters, digits and single -, expression cron(...), rate(...) or at(...), a timezone such as Europe/Berlin, and whole numbers min and max: 1 to 500 for shards, 1 to 5 for replicas. Got ${jsonencode({ for part in ["shards", "replicas"] : part => try(var.auto_scaling[part].schedules, null) })}."
  }

  validation {
    condition     = alltrue(flatten([for scaling in [for part in ["shards", "replicas"] : var.auto_scaling[part] if var.auto_scaling[part] != null] : [for item in values(scaling.schedules) : alltrue([for time in [item.start, item.end] : time == null ? true : can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$", time)) && can(formatdate("YYYY", time))]) && (item.start == null || item.end == null ? true : try(timecmp(item.start, item.end) < 0, false))]]))
    error_message = "auto_scaling.shards.schedules and replicas.schedules take start and end in UTC, such as 2027-11-20T00:00:00Z, and start must be before end. Got ${jsonencode({ for part in ["shards", "replicas"] : part => try(var.auto_scaling[part].schedules, null) })}."
  }

  validation {
    condition     = alltrue([for scaling in [for part in ["shards", "replicas"] : var.auto_scaling[part] if var.auto_scaling[part] != null] : alltrue([for seconds in [scaling.wait_after_adding_seconds, scaling.wait_after_removing_seconds] : seconds == null ? true : seconds >= 0 && seconds <= 86400 && floor(seconds) == seconds])])
    error_message = "auto_scaling wait_after_adding_seconds and wait_after_removing_seconds must be whole numbers from 0 to 86400. Got ${jsonencode(var.auto_scaling)}."
  }

  validation {
    condition     = contains(["cpu", "memory"], coalesce(try(var.auto_scaling.shards.metric, null), "cpu"))
    error_message = "auto_scaling.shards.metric must be cpu or memory. Got \"${coalesce(try(var.auto_scaling.shards.metric, null), "null")}\"."
  }

  validation {
    condition     = coalesce(try(var.auto_scaling.shards.target_percent, null), 60) >= 1 && coalesce(try(var.auto_scaling.shards.target_percent, null), 60) <= 100 && coalesce(try(var.auto_scaling.replicas.target_percent, null), 60) >= 35 && coalesce(try(var.auto_scaling.replicas.target_percent, null), 60) <= 70
    error_message = "auto_scaling: target_percent is 1 to 100 for shards, and 35 to 70 for replicas. Got ${jsonencode(var.auto_scaling)}."
  }
}

variable "global" {
  description = "Only for type cluster. Global datastore, off by default: a second cluster in another Region gets a copy of all writes. First call: create = true. Second call, with the provider of the other Region: id, the output global_id of the first call; this cluster can only be read. Needs a node_type of the size large or more, not t3 or t4g, and the same cluster_mode in both calls, both with replicas or both without, and with cluster_mode enabled replicas of 1 or more. Setting or removing id later stops the plan."
  type = object({
    create = optional(bool, false)
    id     = optional(string, null)
  })
  default = null

  validation {
    condition     = var.type == "cluster" || var.global == null
    error_message = "global is only for type cluster. AWS does not offer it for a serverless cache."
  }

  validation {
    condition     = var.global == null || var.cluster_mode != "enabled" || coalesce(var.replicas, 0) > 0
    error_message = "global with cluster_mode enabled needs replicas = 1 or more: AWS keeps the automatic failover on, and a second cluster then needs a replica."
  }

  validation {
    condition     = var.global == null ? true : var.global.create == (var.global.id == null)
    error_message = "global takes either create = true, for the first cluster, or id, for the others. Got create = ${try(var.global.create, false)}."
  }

  validation {
    condition     = try(var.global.id, null) == null ? true : can(regex("^[a-z]{5}-[a-z][a-z0-9-]*$", var.global.id))
    error_message = "global.id must be the output global_id of the first cluster, such as ldgnf-shop-prod-orders. Got \"${try(coalesce(var.global.id), "null")}\"."
  }

  validation {
    condition     = var.engine != "memcached" || var.global == null
    error_message = "global does nothing for Memcached. Leave it out."
  }
}

variable "final_snapshot" {
  description = "Only for type cluster. true (default): AWS makes a last backup with the name <name of the cache>-final-<8 characters> when the cache is deleted. It costs money until you delete it. Apply a change of this input before you delete the cache. Not for Memcached."
  type        = bool
  default     = null

  validation {
    condition     = var.type == "cluster" || var.final_snapshot == null
    error_message = "final_snapshot is only for type cluster. AWS makes a last backup of a serverless cache only through the AWS CLI: see the README."
  }

  validation {
    condition     = var.engine != "memcached" || var.final_snapshot == null
    error_message = "final_snapshot does nothing for Memcached. Leave it out."
  }
}

variable "maintenance_window" {
  description = "Only for type cluster. Weekly time for updates in UTC, 1 to 24 hours, such as sun:03:00-sun:04:00. By default AWS picks an hour. Removing it later keeps the last window."
  type        = string
  default     = null

  validation {
    condition     = var.type == "cluster" || var.maintenance_window == null
    error_message = "maintenance_window is only for type cluster. A serverless cache has no maintenance window."
  }

  validation {
    condition     = var.maintenance_window == null ? true : can(regex("^(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]-(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]$", var.maintenance_window))
    error_message = "maintenance_window must look like sun:03:00-sun:04:00, in lowercase and in UTC. Got \"${coalesce(var.maintenance_window, "null")}\"."
  }

  validation {
    condition = var.maintenance_window == null ? true : try(alltrue([
      for minutes in [(
        index(["mon", "tue", "wed", "thu", "fri", "sat", "sun"], substr(var.maintenance_window, 10, 3)) * 1440
        -index(["mon", "tue", "wed", "thu", "fri", "sat", "sun"], substr(var.maintenance_window, 0, 3)) * 1440
        + tonumber(substr(var.maintenance_window, 14, 2)) * 60 + tonumber(substr(var.maintenance_window, 17, 2))
        -tonumber(substr(var.maintenance_window, 4, 2)) * 60 - tonumber(substr(var.maintenance_window, 7, 2))
        + 10080
      ) % 10080] : minutes >= 60 && minutes <= 1440
    ]), true)
    error_message = "maintenance_window must be 1 to 24 hours long. Got \"${coalesce(var.maintenance_window, "null")}\"."
  }
}

variable "apply_immediately" {
  description = "Only for type cluster. false (default): a new node_type or engine_version waits for the maintenance window. true: it starts at once. Set it to true also when you change logs or cluster_mode, go from or to replicas = 0, or change between users and user_group_id."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = var.type == "cluster" || !var.apply_immediately
    error_message = "apply_immediately is only for type cluster. A serverless cache has no maintenance window."
  }
}

variable "logs" {
  description = "Only for type cluster. Logs of Valkey and Redis OSS in CloudWatch, off by default. types: slow (slow commands, without keys and values) and engine (such as failover and backups). retention_days: 3 by default, 0 never ends."
  type = object({
    create         = optional(bool, false)
    types          = optional(set(string), ["engine", "slow"])
    retention_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.type == "cluster" || !var.logs.create
    error_message = "logs is only for type cluster. AWS has no logs of a serverless cache."
  }

  validation {
    condition     = length(var.logs.types) > 0 && length(setsubtract(var.logs.types, ["engine", "slow"])) == 0
    error_message = "logs.types takes engine and slow, at least one. For no logs set create = false. Got ${jsonencode(var.logs.types)}."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_days)
    error_message = "logs.retention_days must be 0 (never ends), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.logs.retention_days}."
  }

  validation {
    condition     = var.engine != "memcached" || !var.logs.create
    error_message = "logs does nothing for Memcached. Leave it out."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them; some exist only with an entry in thresholds. The keys differ by type, and most alarms of a cluster are for each node: the README lists all keys."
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
    condition     = var.type != "serverless" || length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), concat(["connections", "ecpu", "evictions", "read_latency", "storage", "throttled", "write_latency", "hit_rate"], var.engine == "memcached" ? [] : ["denied_commands", "denied_keys", "iam_throttled", "login_failures"]))) == 0
    error_message = "alarms.disabled and thresholds of a serverless cache take connections, ecpu, evictions, hit_rate, read_latency, storage, throttled and write_latency, and for Valkey and Redis OSS also denied_commands, denied_keys, iam_throttled and login_failures. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))} for ${var.engine}."
  }

  validation {
    condition     = var.type != "cluster" || length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), concat(["connections", "cpu", "evictions"], var.engine == "memcached" ? [] : ["denied_commands", "denied_keys", "engine_cpu", "login_failures", "memory", "replica_lag", "traffic"], var.durability == "async" ? ["durability_lag"] : [], try(var.global.create, true) ? [] : ["global_lag"]))) == 0
    error_message = "alarms.disabled and thresholds of a cluster take connections, cpu and evictions; for Valkey and Redis OSS also denied_commands, denied_keys, engine_cpu, login_failures, memory, replica_lag and traffic; durability_lag only with durability async, and global_lag only with global.id. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))} for ${var.engine}."
  }

  validation {
    condition     = alltrue([for key, threshold in var.alarms.thresholds : try(threshold >= 0 && (threshold <= 100 || !contains(["cpu", "engine_cpu", "hit_rate", "memory"], key)), false)])
    error_message = "alarms.thresholds must be 0 or more, and at most 100 for percent values. Got ${jsonencode(var.alarms.thresholds)}."
  }
}

variable "alerts" {
  description = "Only for type serverless. Messages about this cache to an SNS topic, by your own label, off by default. events: failed (a change did not work), deleted, limit_near, snapshot_failed and changed (made, changed, backup done); default all but changed. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["deleted", "failed", "limit_near", "snapshot_failed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = var.type == "serverless" || length(var.alerts) == 0
    error_message = "alerts is only for type serverless. For a cluster use notification_topic_arn: AWS sends its events there."
  }

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-elasticache-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-elasticache-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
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

variable "notification_topic_arn" {
  description = "Only for type cluster. SNS topic for messages of ElastiCache itself, such as a failover, a node that is replaced or a backup that failed. All messages, without a filter. It must be a standard topic of this account and Region WITHOUT encryption: with an encrypted one AWS stops without a word. Off by default."
  type        = string
  default     = null

  validation {
    condition     = var.type == "cluster" || var.notification_topic_arn == null
    error_message = "notification_topic_arn is only for type cluster. For a serverless cache use alerts."
  }

  validation {
    condition     = var.notification_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.notification_topic_arn))
    error_message = "notification_topic_arn must be the ARN of a standard SNS topic. Got \"${coalesce(var.notification_topic_arn, "null")}\"."
  }
}
