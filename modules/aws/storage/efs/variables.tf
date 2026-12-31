variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change renames the file system, but keeps the files."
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
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -."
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

variable "encryption" {
  description = "Encryption of the files: customer_key uses kms_key_arn, aws_key uses the key of AWS. **A change makes a new, empty file system.**"
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the files. Needed with encryption customer_key. Create it with security/kms."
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
  description = "Subnets that get an entrance (mount target), by zone name, such as { eu-west-1a = subnet-... }. One for each zone in which something uses the files. subnet_ids_by_zone of network/vpc fits."
  type        = map(string)
  nullable    = false

  validation {
    condition     = length(var.subnets) > 0 && alltrue([for id in values(var.subnets) : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "subnets needs at least one subnet ID, subnet-..."
  }

  validation {
    condition     = var.one_zone == null || length(var.subnets) == 1
    error_message = "With one_zone there is only one entrance: give the subnet of that zone."
  }
}

variable "security_group_ids" {
  description = "Security groups of the entrances, 1 to 16. More than 5 need a higher quota of the VPC. They must allow port 2049 from your servers, containers or functions. Make them with network/security-group."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) >= 1 && length(var.security_group_ids) <= 16 && alltrue([for id in var.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "security_group_ids needs 1 to 16 security group IDs, sg-..."
  }
}

variable "ip_type" {
  description = "Addresses of the entrances: ipv4 (default), ipv6 or dualstack. A change makes the entrances again."
  type        = string
  default     = "ipv4"
  nullable    = false

  validation {
    condition     = contains(["ipv4", "ipv6", "dualstack"], var.ip_type)
    error_message = "ip_type must be ipv4, ipv6 or dualstack."
  }
}

variable "fixed_ips" {
  description = "Own addresses of the entrances, by zone name of subnets: ipv4, and ipv6 with ip_type ipv6 or dualstack. They must be free and in the range of the subnet. For clients that cannot use the DNS name, such as servers in your data centre. Without an entry AWS takes a free address. A change makes the entrance again."
  type = map(object({
    ipv4 = optional(string, null)
    ipv6 = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for zone, ip in var.fixed_ips : zone if !contains(keys(var.subnets), zone) || !((ip.ipv4 != null || ip.ipv6 != null) && (ip.ipv4 == null ? true : can(cidrhost("${ip.ipv4}/32", 0)) && can(regex("^[0-9.]+$", ip.ipv4)) && var.ip_type != "ipv6") && (ip.ipv6 == null ? true : can(cidrhost("${ip.ipv6}/128", 0)) && can(regex(":", ip.ipv6)) && var.ip_type != "ipv4"))]) == 0
    error_message = "fixed_ips keys must be zones of subnets, each with ipv4 (not with ip_type ipv6) or ipv6 (not with ip_type ipv4), an address without a mask. Invalid keys: ${join(", ", [for zone, ip in var.fixed_ips : zone if !contains(keys(var.subnets), zone) || !((ip.ipv4 != null || ip.ipv6 != null) && (ip.ipv4 == null ? true : can(cidrhost("${ip.ipv4}/32", 0)) && can(regex("^[0-9.]+$", ip.ipv4)) && var.ip_type != "ipv6") && (ip.ipv6 == null ? true : can(cidrhost("${ip.ipv6}/128", 0)) && can(regex(":", ip.ipv6)) && var.ip_type != "ipv4"))])}."
  }
}

variable "one_zone" {
  description = "Name of a zone, such as eu-west-1a, to keep the files only there. About half the price, but the files are lost when the zone is lost. Null (default) keeps them in three zones. A change makes a new, empty file system."
  type        = string
  default     = null

  validation {
    condition     = var.one_zone == null ? true : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9][a-z]$", var.one_zone))
    error_message = "one_zone must be the name of a zone, such as eu-west-1a."
  }
}

variable "throughput" {
  description = "Speed. elastic (default) grows with the load and is paid by use. provisioned has a fixed speed in mib_per_second and a fixed price. bursting depends on the size of the files."
  type = object({
    mode           = optional(string, "elastic")
    mib_per_second = optional(number, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["elastic", "provisioned", "bursting"], var.throughput.mode) && (var.throughput.mode == "provisioned") == (var.throughput.mib_per_second != null)
    error_message = "throughput.mode must be elastic, provisioned or bursting, and mib_per_second belongs to provisioned."
  }

  validation {
    condition     = var.throughput.mib_per_second == null ? true : var.throughput.mib_per_second >= 1 && var.throughput.mib_per_second <= 3414
    error_message = "throughput.mib_per_second must be from 1 to 3414."
  }
}

variable "move_unused_files" {
  description = "Files that nobody reads move to cheaper storage: after_days (30), and archive_after_days (90, 0 for never) to the cheapest, only with elastic and without one_zone. Reading them there costs more. back_on_access = true brings a file back at the first read. Null switches it off."
  type = object({
    after_days         = optional(number, 30)
    archive_after_days = optional(number, 90)
    back_on_access     = optional(bool, false)
  })
  default = {}

  validation {
    condition     = try(var.move_unused_files == null ? true : contains([1, 7, 14, 30, 60, 90, 180, 270, 365], var.move_unused_files.after_days) && (var.move_unused_files.archive_after_days == 0 || contains([1, 7, 14, 30, 60, 90, 180, 270, 365], var.move_unused_files.archive_after_days) && var.move_unused_files.archive_after_days > var.move_unused_files.after_days), false)
    error_message = "move_unused_files days must be 1, 7, 14, 30, 60, 90, 180, 270 or 365, and archive_after_days more than after_days, or 0 for never."
  }
}

variable "automatic_backup" {
  description = "A backup every day, kept for 35 days, in the vault of AWS. Set false when you use storage/backup, or you pay twice."
  type        = bool
  default     = true
  nullable    = false
}

variable "clients" {
  description = "Who may use the files, by a label. Empty (default): everybody who reaches an entrance over TLS. With entries only these IAM roles: role_arns, write (true), root (false), which may change every file, and access_point, a label of access_points, to limit it to one folder. Roles of other accounts work too. Clients then mount with -o tls,iam."
  type = map(object({
    role_arns    = list(string)
    write        = optional(bool, true)
    root         = optional(bool, false)
    access_point = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.clients : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length(value.role_arns) == 0 || length([for arn in value.role_arns : arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", arn))]) > 0]) == 0
    error_message = "clients need role_arns with ARNs of IAM roles, and keys with lowercase letters, digits and -. Invalid keys: ${join(", ", [for key, value in var.clients : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length(value.role_arns) == 0 || length([for arn in value.role_arns : arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", arn))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.clients : key if !try(value.access_point == null ? true : contains(keys(var.access_points), value.access_point), false)]) == 0
    error_message = "clients[*].access_point must be a label of access_points. Invalid keys: ${join(", ", [for key, value in var.clients : key if !try(value.access_point == null ? true : contains(keys(var.access_points), value.access_point), false)])}."
  }
}

variable "allow_root" {
  description = "Without clients: root of a server may change every file. false (default) treats root as nobody. A new file system belongs to root, so use access_points, which make their folder with your owner, or set true."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.allow_root || length(var.clients) == 0
    error_message = "allow_root is for an empty clients. With clients set root for each one."
  }
}

variable "access_points" {
  description = "Entrances for apps, by a label: each sees only path (default /<label>, and / is everything) and works as user uid and group gid (1000), whoever connects. AWS makes the folder with this owner and permissions (0755); / belongs to root until you change it. Lambda, and most containers, need one. A change makes a new access point and keeps the files."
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
    condition     = length([for key, value in var.access_points : key if !can(regex("^[a-z][a-z0-9-]{0,40}$", key)) || !try(value.path == null || value.path == "/" ? true : can(regex("^(/[^/$#<>;`|&?{}^*\\\\]+){1,4}$", value.path)) && length(value.path) <= 100, false)]) == 0
    error_message = "access_points labels must have only lowercase letters, digits and -, and path is / or a folder such as /data/app, with at most 4 levels and 100 characters. Invalid keys: ${join(", ", [for key, value in var.access_points : key if !can(regex("^[a-z][a-z0-9-]{0,40}$", key)) || !try(value.path == null || value.path == "/" ? true : can(regex("^(/[^/$#<>;`|&?{}^*\\\\]+){1,4}$", value.path)) && length(value.path) <= 100, false)])}."
  }

  validation {
    condition     = length([for key, value in var.access_points : key if value.uid < 0 || value.gid < 0 || !can(regex("^[0-7]{3,4}$", value.permissions)) || length(value.secondary_gids) > 16]) == 0
    error_message = "access_points: uid and gid must be 0 or more, permissions such as 0755, and at most 16 secondary_gids. Invalid keys: ${join(", ", [for key, value in var.access_points : key if value.uid < 0 || value.gid < 0 || !can(regex("^[0-7]{3,4}$", value.permissions)) || length(value.secondary_gids) > 16])}."
  }
}

variable "replica" {
  description = "A copy that AWS keeps up to date, mostly within 15 minutes: region, with kms_key_arn of that Region (the key of AWS without it), or one_zone there, or file_system_id of a file system that exists, which then loses its files. The copy is read-only and AWS makes no entrance for it."
  type = object({
    region         = optional(string, null)
    kms_key_arn    = optional(string, null)
    one_zone       = optional(string, null)
    file_system_id = optional(string, null)
  })
  default = null

  validation {
    condition     = try(var.replica == null ? true : var.replica.region != null && can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.replica.region)), false)
    error_message = "replica needs a region such as eu-central-1."
  }

  validation {
    condition     = try(var.replica == null ? true : (var.replica.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.replica.kms_key_arn))) && (var.replica.file_system_id == null ? true : can(regex("^fs-[0-9a-f]{8,40}$", var.replica.file_system_id)) && var.replica.kms_key_arn == null && var.replica.one_zone == null), false)
    error_message = "replica.kms_key_arn must be the ARN of a key. With file_system_id, fs-..., leave out kms_key_arn and one_zone."
  }
}

variable "allow_becoming_replica" {
  description = "Let a replica of another file system overwrite this one. Only for the target of replica.file_system_id. All files here are lost then."
  type        = bool
  default     = false
  nullable    = false
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: io_limit (95 percent), burst_credits (1000000000000 bytes left, only with bursting), stored_bytes (1000000000000, to notice growth), and replica_late (3600 seconds, only with replica)."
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
