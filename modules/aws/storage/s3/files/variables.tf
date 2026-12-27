variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new file system and a new role. The files stay in the bucket."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and have only letters, digits, _ and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new file system and a new role. The files stay in the bucket."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "<application>-<environment>-<name> must be at most 200 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 and the module adds 4). Got ${length(var.tags)}."
  }

  validation {
    condition     = length([for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)]) == 0
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)])}."
  }
}

variable "bucket_arn" {
  description = "ARN of the bucket to use as a file system, in the same Region and with versioning on. Pass ready.arn of storage/s3/standard, which waits for versioning. A change makes a new file system."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", var.bucket_arn))
    error_message = "bucket_arn must be the ARN of a bucket, arn:aws:s3:::<name>. Got \"${var.bucket_arn}\"."
  }
}

variable "bucket_kms_key_arns" {
  description = "Other KMS keys that encrypt files in the bucket. kms_key_arn is always allowed, so leave this empty when the bucket uses the same key."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.bucket_kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", arn))])
    error_message = "bucket_kms_key_arns must be ARNs of KMS keys, not aliases. Got ${jsonencode(var.bucket_kms_key_arns)}."
  }
}

variable "prefix" {
  description = "Only this folder of the bucket, such as data/ with / at the end. Null (default) is the whole bucket. Use the smallest folder that the app needs. A change makes a new file system."
  type        = string
  default     = null

  validation {
    condition     = var.prefix == null ? true : can(regex("^[^/].*/$", var.prefix)) && !strcontains(var.prefix, "//") && length(var.prefix) <= 1024
    error_message = "prefix must be a folder such as data/, with / at the end, not at the start, and at most 1024 characters. Got \"${coalesce(var.prefix, "null")}\"."
  }
}

variable "accept_large_bucket" {
  description = "Create the file system also when the bucket or prefix has about 12 million files or more. AWS refuses this by default, because renaming a folder then takes hours and costs many requests."
  type        = bool
  default     = false
  nullable    = false
}

variable "encryption" {
  description = "Encryption of the fast storage of the file system: customer_key uses kms_key_arn, aws_key uses the key of AWS. The bucket has its own setting. A change makes a new file system."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the fast storage, in the same Region. Needed with encryption customer_key. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed with encryption customer_key, and must be left out with aws_key."
  }
}

variable "subnets" {
  description = "Subnets that get an entrance (mount target), by zone name, such as { eu-west-1a = subnet-... }. One for each zone in which something uses the files, all in one VPC. subnet_ids_by_zone of network/vpc fits. Only with allow_outside_vpc may it be empty."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for id in values(var.subnets) : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "subnets must be subnet IDs, subnet-... Got ${jsonencode(var.subnets)}."
  }

  validation {
    condition     = length(var.subnets) > 0 || var.allow_outside_vpc
    error_message = "subnets needs at least one subnet, or nobody can reach the files. Only with allow_outside_vpc = true may it be empty."
  }
}

variable "security_group_ids" {
  description = "Security groups of the entrances, 1 to 16. They must allow port 2049 from your servers, containers or functions. Needed with subnets. Make them with network/security-group."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) <= 16 && alltrue([for id in var.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "security_group_ids must be at most 16 security group IDs, sg-... Got ${jsonencode(var.security_group_ids)}."
  }

  validation {
    condition     = (length(var.security_group_ids) > 0) == (length(var.subnets) > 0)
    error_message = "security_group_ids and subnets belong together: set both, or neither."
  }
}

variable "ip_type" {
  description = "Addresses of the entrances: ipv4 (default), ipv6 or dualstack. It must fit the subnets. A change makes the entrances again, and the files cannot be reached for some minutes."
  type        = string
  default     = "ipv4"
  nullable    = false

  validation {
    condition     = contains(["ipv4", "ipv6", "dualstack"], var.ip_type)
    error_message = "ip_type must be ipv4, ipv6 or dualstack."
  }
}

variable "allow_outside_vpc" {
  description = "Let clients without a VPC, such as AI agents, connect over the S3 Files Endpoints of AWS on port 443. They still need IAM rights and must run in AWS in the same Region. false (default) refuses this way for everybody."
  type        = bool
  default     = false
  nullable    = false
}

variable "cache" {
  description = "What AWS copies to the fast storage, which costs more. Files smaller than max_bytes (131072) are copied, 0 copies none, and bigger ones are read from the bucket. load_on is folder (default, all small files when a folder is opened) or file (only a file that is read). Copies that nobody reads for unused_days (30) go away; the file stays in the bucket. folders sets max_bytes and load_on for up to 9 folders below prefix, such as { \"hot/\" = { max_bytes = 1048576 } }."
  type = object({
    max_bytes   = optional(number, 131072)
    load_on     = optional(string, "folder")
    unused_days = optional(number, 30)
    folders = optional(map(object({
      max_bytes = optional(number, 131072)
      load_on   = optional(string, "folder")
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for rule in concat([{ max_bytes = var.cache.max_bytes, load_on = var.cache.load_on }], [for folder in values(var.cache.folders) : { max_bytes = folder.max_bytes, load_on = folder.load_on }]) : rule.max_bytes >= 0 && rule.max_bytes <= 52673613135872 && floor(rule.max_bytes) == rule.max_bytes && contains(["folder", "file"], rule.load_on)])
    error_message = "cache: max_bytes must be a whole number from 0 to 52673613135872, and load_on must be folder or file. The same for each entry of folders. Got ${jsonencode(var.cache)}."
  }

  validation {
    condition     = var.cache.unused_days >= 1 && var.cache.unused_days <= 365 && floor(var.cache.unused_days) == var.cache.unused_days
    error_message = "cache.unused_days must be a whole number from 1 to 365. Got ${var.cache.unused_days}."
  }

  validation {
    condition     = length(var.cache.folders) <= 9 && alltrue([for folder in keys(var.cache.folders) : can(regex("^[^/].*/$", folder)) && !strcontains(folder, "//")])
    error_message = "cache.folders takes at most 9 folders such as hot/, with / at the end and not at the start. Got ${jsonencode(keys(var.cache.folders))}."
  }
}

variable "access_points" {
  description = "Entrances for apps, by a label: each sees only path (default /<label>, and / is everything) and works as user uid and group gid (1000), whoever connects. AWS makes the folder with this owner and permissions (0755) only when it does not exist: a folder that is already in the bucket keeps its owner, mostly root. Lambda needs an access point. A change makes a new access point and keeps the files."
  type = map(object({
    path           = optional(string, null)
    uid            = optional(number, 1000)
    gid            = optional(number, 1000)
    secondary_gids = optional(list(number), [])
    permissions    = optional(string, "0755")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.access_points : key if !can(regex("^[a-z][a-z0-9-]{0,40}$", key)) || !try(value.path == null || value.path == "/" ? true : can(regex("^(/[^./$#<>;`|&?{}^*\\\\\n][^/$#<>;`|&?{}^*\\\\\n]*){1,4}$", value.path)) && length(value.path) <= 100, false)]) == 0
    error_message = "access_points labels must have only lowercase letters, digits and -, and path is / or a folder such as /data/app, with at most 4 levels and 100 characters, and no name that starts with a dot. Invalid keys: ${join(", ", [for key, value in var.access_points : key if !can(regex("^[a-z][a-z0-9-]{0,40}$", key)) || !try(value.path == null || value.path == "/" ? true : can(regex("^(/[^./$#<>;`|&?{}^*\\\\\n][^/$#<>;`|&?{}^*\\\\\n]*){1,4}$", value.path)) && length(value.path) <= 100, false)])}."
  }

  validation {
    condition     = length([for key, value in var.access_points : key if length([for id in concat([value.uid, value.gid], value.secondary_gids) : id if id < 0 || id > 4294967295 || floor(id) != id]) > 0 || !can(regex("^[0-7]{3,4}$", value.permissions)) || length(value.secondary_gids) > 16]) == 0
    error_message = "access_points: uid, gid and secondary_gids must be whole numbers from 0 to 4294967295, permissions such as 0755, and at most 16 secondary_gids. Invalid keys: ${join(", ", [for key, value in var.access_points : key if length([for id in concat([value.uid, value.gid], value.secondary_gids) : id if id < 0 || id > 4294967295 || floor(id) != id]) > 0 || !can(regex("^[0-7]{3,4}$", value.permissions)) || length(value.secondary_gids) > 16])}."
  }
}

variable "clients" {
  description = "Rights for IAM roles in the policy of the file system, by a label: role_arns, write (true), root (false), which may change every file, and access_points, labels of access_points. With access_points the roles are refused at every other entrance. Roles of other accounts need an entry here. **It does not lock out other roles of this account** that have s3files:ClientMount in their own rights: use blocked_role_arns for those."
  type = map(object({
    role_arns     = list(string)
    write         = optional(bool, true)
    root          = optional(bool, false)
    access_points = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.clients : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length(value.role_arns) == 0 || length([for arn in value.role_arns : arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", arn))]) > 0]) == 0
    error_message = "clients need role_arns with ARNs of IAM roles, and keys with lowercase letters, digits and -. Invalid keys: ${join(", ", [for key, value in var.clients : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length(value.role_arns) == 0 || length([for arn in value.role_arns : arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", arn))]) > 0])}."
  }

  validation {
    condition     = alltrue([for client in values(var.clients) : length(setsubtract(client.access_points, keys(var.access_points))) == 0])
    error_message = "clients[*].access_points must be labels of access_points. Unknown: ${join(", ", flatten([for client in values(var.clients) : setsubtract(client.access_points, keys(var.access_points))]))}."
  }

  validation {
    condition     = length(flatten([for client in values(var.clients) : client.role_arns])) == length(distinct(flatten([for client in values(var.clients) : client.role_arns])))
    error_message = "A role may be in only one entry of clients, because access_points refuses it everywhere else. Put all its access points into one entry."
  }
}

variable "blocked_role_arns" {
  description = "IAM roles that may never use the files, also when their own rights allow it."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.blocked_role_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", arn))])
    error_message = "blocked_role_arns must be ARNs of IAM roles. Got ${jsonencode(var.blocked_role_arns)}."
  }

  validation {
    condition     = length(setintersection(var.blocked_role_arns, flatten([for client in values(var.clients) : client.role_arns]))) == 0
    error_message = "A role cannot be in blocked_role_arns and in clients."
  }
}

variable "sync_role" {
  description = "Role with which AWS copies between the bucket and the file system. The module creates one. role = { arn } uses your own. managed_policy_arns and permissions_boundary_arn are for the created role. Another role makes a new file system."
  type = object({
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.sync_role.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.sync_role.role.arn)) && length(var.sync_role.managed_policy_arns) == 0 && var.sync_role.permissions_boundary_arn == null
    error_message = "sync_role.role.arn must be the ARN of an IAM role, without managed_policy_arns and permissions_boundary_arn, which are for the role of the module."
  }

  validation {
    condition     = alltrue([for arn in concat(var.sync_role.managed_policy_arns, compact([var.sync_role.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "sync_role.managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies. Got ${join(", ", concat(var.sync_role.managed_policy_arns, compact([var.sync_role.permissions_boundary_arn])))}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: import_failures and export_failures (1 file), import_late and export_late (3600 seconds), lost_files (1 file after a conflict) and stored_bytes (1000000000000 bytes on the fast storage)."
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
    error_message = "alarms.sns_topic_arn must be null or the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds have unknown keys: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys))}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = length([for key, value in var.alarms.thresholds : key if try(value <= 0, true)]) == 0
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if try(value <= 0, true)])}."
  }
}
