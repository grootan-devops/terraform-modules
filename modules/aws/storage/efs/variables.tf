variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag. 1 to 64 characters from A-Z a-z 0-9 _ -."
  type        = string
  nullable    = false

  # V2
  validation {
    condition     = can(regex("^[A-Za-z0-9_-]{1,64}$", var.application))
    error_message = "application is \"${var.application}\" (${length(var.application)} characters). Allowed: 1 to 64 characters from A-Z a-z 0-9 _ - (^[A-Za-z0-9_-]{1,64}$)."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  # V1
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>, which is the file system Name tag and the base of access point and alarm names. 1 to 64 characters from A-Z a-z 0-9 _ -. Renaming changes tags and alarm names only; it does not replace the file system."
  type        = string
  nullable    = false

  # V2. With both parts capped at 64 the longest access point Name tag is 170 characters, inside the
  # 256-character tag value limit, so no separate rendered-length check is needed.
  validation {
    condition     = can(regex("^[A-Za-z0-9_-]{1,64}$", var.name))
    error_message = "name is \"${var.name}\" (${length(var.name)} characters). Allowed: 1 to 64 characters from A-Z a-z 0-9 _ - (^[A-Za-z0-9_-]{1,64}$)."
  }
}

variable "tags" {
  description = "Additional tags for the file system, access points and alarms. At most 46 entries; keys 1 to 128 characters, not starting with aws: in any case; values at most 256 characters; keys and values use only Unicode letters, digits, spaces and _ . : / = + - @. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  # V3
  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 tags per resource and the module adds 4 governance tags)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : length(key) >= 1 && length(key) <= 128 && !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if !(length(key) >= 1 && length(key) <= 128 && !startswith(lower(key), "aws:"))])} are invalid. Allowed: 1 to 128 characters, not starting with aws: in any case."
  }

  validation {
    condition     = alltrue([for value in values(var.tags) : length(value) <= 256])
    error_message = "tags values for keys ${jsonencode([for key, value in var.tags : key if length(value) > 256])} are longer than 256 characters. Allowed: at most 256 characters."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+\\-@]*$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+\\-@]*$", value))])
    error_message = "tags entries ${jsonencode([for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+\\-@]*$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+\\-@]*$", value)))])} use characters EFS rejects. Allowed in keys and values: Unicode letters, digits, spaces and _ . : / = + - @."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the file system. Required. EFS takes the key ARN only: arn:<partition>:kms:<region>:<account>:key/<36-character key ID> or key/mrk-<32 hex> for a multi-Region key; no key ID, no alias. The key must be symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT), enabled, customer managed and in the caller's account, Region and partition. ForceNew: a different key replaces the file system and its data. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  # V4
  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN, arn:<partition>:kms:<region>:<account>:key/<key-id> where <key-id> is a 36-character key ID or mrk-<32 hex>. Key IDs, aliases, alias ARNs and AWS managed keys are not accepted."
  }
}

variable "network" {
  description = "Mount target placement. subnets maps a static label (^[a-z][a-z0-9-]{0,31}$, part of the mount target key; do not derive it from an ordering that can change) to a subnet ID; one mount target per entry, each in a different AZ of one VPC. security_group_ids are 1 to 5 caller-owned groups in that VPC for every mount target (never the VPC default group); allow inbound TCP 2049 from your clients."
  type = object({
    subnets            = map(string)
    security_group_ids = list(string)
  })
  nullable = false

  # V5
  validation {
    condition     = length(var.network.subnets) >= 1
    error_message = "network.subnets is empty. Allowed: at least one label to subnet ID entry (one mount target per AZ)."
  }

  validation {
    condition     = alltrue([for label in keys(var.network.subnets) : can(regex("^[a-z][a-z0-9-]{0,31}$", label))])
    error_message = "network.subnets labels ${jsonencode([for label in keys(var.network.subnets) : label if !can(regex("^[a-z][a-z0-9-]{0,31}$", label))])} are invalid. Allowed: ^[a-z][a-z0-9-]{0,31}$ (for example az0, az1)."
  }

  # Unknown IDs (subnets created in the same apply) skip this check; the late checks run at apply.
  validation {
    condition     = alltrue([for id in values(var.network.subnets) : can(regex("^subnet-[0-9a-f]{8,40}$", id))])
    error_message = "network.subnets values ${jsonencode([for id in values(var.network.subnets) : id if !can(regex("^subnet-[0-9a-f]{8,40}$", id))])} are not subnet IDs. Allowed: ^subnet-[0-9a-f]{8,40}$."
  }

  # V6
  validation {
    condition     = length(var.network.security_group_ids) >= 1 && length(var.network.security_group_ids) <= 5
    error_message = "network.security_group_ids has ${length(var.network.security_group_ids)} entries. Allowed: 1 to 5 security groups per mount target (EFS quota, not adjustable)."
  }

  validation {
    condition     = alltrue([for id in var.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,40}$", id))])
    error_message = "network.security_group_ids values ${jsonencode([for id in var.network.security_group_ids : id if !can(regex("^sg-[0-9a-f]{8,40}$", id))])} are not security group IDs. Allowed: ^sg-[0-9a-f]{8,40}$."
  }
}

variable "ha" {
  description = "Storage class. multi_az = true (default) creates a Regional file system and needs at least 2 subnets in different AZs. multi_az = false creates a One Zone file system in availability_zone_name (for example us-east-1a) and needs exactly 1 subnet in that AZ. ForceNew: switching replaces the file system and its data."
  type = object({
    multi_az               = optional(bool, true)
    availability_zone_name = optional(string, null)
  })
  default  = {}
  nullable = false

  # V7. An empty network.subnets is reported by the network validation alone.
  validation {
    condition     = !var.ha.multi_az || length(var.network.subnets) == 0 || (var.ha.availability_zone_name == null && length(var.network.subnets) >= 2)
    error_message = "ha.multi_az = true with availability_zone_name = ${jsonencode(var.ha.availability_zone_name)} and ${length(var.network.subnets)} subnet(s). Allowed: availability_zone_name = null and at least 2 subnets in different AZs (Regional file system). For One Zone set multi_az = false."
  }

  # V8
  validation {
    condition     = var.ha.multi_az || length(var.network.subnets) == 0 || (try(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+[a-z]$", var.ha.availability_zone_name), null) != null && length(var.network.subnets) == 1)
    error_message = "ha.multi_az = false with availability_zone_name = ${jsonencode(var.ha.availability_zone_name)} and ${length(var.network.subnets)} subnet(s). Allowed: an AZ name such as us-east-1a and exactly 1 subnet in that AZ (a One Zone file system has a single mount target)."
  }
}

variable "throughput" {
  description = "Throughput mode. mode is elastic (default, AWS recommended), bursting or provisioned. provisioned_mibps (MiB/s, at least 1) is required with provisioned and must be null otherwise. After a switch to provisioned or a decrease, AWS blocks switching back or decreasing for 24 hours."
  type = object({
    mode              = optional(string, "elastic")
    provisioned_mibps = optional(number, null)
  })
  default  = {}
  nullable = false

  # V9
  validation {
    condition     = contains(["elastic", "bursting", "provisioned"], var.throughput.mode)
    error_message = "throughput.mode is \"${var.throughput.mode}\". Allowed values: elastic, bursting, provisioned."
  }

  validation {
    condition     = var.throughput.mode == "provisioned" ? try(var.throughput.provisioned_mibps >= 1, false) : var.throughput.provisioned_mibps == null
    error_message = "throughput.mode is \"${var.throughput.mode}\" and provisioned_mibps is ${jsonencode(var.throughput.provisioned_mibps)}. Allowed: provisioned_mibps >= 1 with mode = provisioned (the upper limit is a Regional quota), and null with elastic or bursting."
  }
}

variable "lifecycle_policy" {
  description = "Storage class transitions. transition_to_ia (default AFTER_30_DAYS) and transition_to_archive (default NONE) take AFTER_1_DAY, AFTER_7_DAYS, AFTER_14_DAYS, AFTER_30_DAYS, AFTER_60_DAYS, AFTER_90_DAYS, AFTER_180_DAYS, AFTER_270_DAYS, AFTER_365_DAYS or NONE. transition_to_primary_storage_class (default AFTER_1_ACCESS) takes AFTER_1_ACCESS or NONE. NONE turns a transition off. Archive needs IA, a later archive than IA, Elastic throughput and a Regional file system."
  type = object({
    transition_to_ia                    = optional(string, "AFTER_30_DAYS")
    transition_to_archive               = optional(string, "NONE")
    transition_to_primary_storage_class = optional(string, "AFTER_1_ACCESS")
  })
  default  = {}
  nullable = false

  # V10
  validation {
    condition = (
      contains(concat(local.transition_days, ["NONE"]), var.lifecycle_policy.transition_to_ia) &&
      contains(concat(local.transition_days, ["NONE"]), var.lifecycle_policy.transition_to_archive) &&
      contains(["AFTER_1_ACCESS", "NONE"], var.lifecycle_policy.transition_to_primary_storage_class)
    )
    error_message = "lifecycle_policy has transition_to_ia = \"${var.lifecycle_policy.transition_to_ia}\", transition_to_archive = \"${var.lifecycle_policy.transition_to_archive}\", transition_to_primary_storage_class = \"${var.lifecycle_policy.transition_to_primary_storage_class}\". Allowed: transition_to_ia and transition_to_archive in ${join(", ", local.transition_days)}, NONE; transition_to_primary_storage_class AFTER_1_ACCESS or NONE."
  }

  # V11. Values outside the enums are reported by V10 alone.
  validation {
    condition = (
      var.lifecycle_policy.transition_to_archive == "NONE" ||
      !contains(local.transition_days, var.lifecycle_policy.transition_to_archive) ||
      !contains(concat(local.transition_days, ["NONE"]), var.lifecycle_policy.transition_to_ia)
      ) ? true : (
      var.lifecycle_policy.transition_to_ia != "NONE" &&
      try(tonumber(regex("^AFTER_([0-9]+)_DAYS?$", var.lifecycle_policy.transition_to_archive)[0]) > tonumber(regex("^AFTER_([0-9]+)_DAYS?$", var.lifecycle_policy.transition_to_ia)[0]), false)
    )
    error_message = "lifecycle_policy.transition_to_archive = \"${var.lifecycle_policy.transition_to_archive}\" with transition_to_ia = \"${var.lifecycle_policy.transition_to_ia}\". Allowed: archive only with an IA transition, and archive later than IA (for example IA AFTER_30_DAYS, archive AFTER_90_DAYS)."
  }

  # V12
  validation {
    condition     = var.lifecycle_policy.transition_to_archive == "NONE" || (var.throughput.mode == "elastic" && var.ha.multi_az)
    error_message = "lifecycle_policy.transition_to_archive = \"${var.lifecycle_policy.transition_to_archive}\" with throughput.mode = \"${var.throughput.mode}\" and ha.multi_az = ${var.ha.multi_az}. Allowed: Archive only with throughput.mode = elastic on a Regional file system (ha.multi_az = true)."
  }
}

variable "access_points" {
  description = "Access points keyed by a stable key (^[a-z][a-z0-9]{0,31}$; part of the Name tag and of a policy Sid). Each enforces posix_user (uid, gid 0 to 4294967295; secondary_gids at most 16). root_directory is optional; when set, path (starts with /, at most 100 characters and 4 components, no component starting with ., none of $ # < > ; ` | & ? { } ^ * or newline) and creation_info (owner_uid, owner_gid, permissions as 3 or 4 octal digits) are both required. Every change replaces the access point."
  type = map(object({
    posix_user = object({
      uid            = number
      gid            = number
      secondary_gids = optional(set(number), [])
    })
    root_directory = optional(object({
      path = string
      creation_info = optional(object({
        owner_uid   = number
        owner_gid   = number
        permissions = string
      }))
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.access_points) : can(regex("^[a-z][a-z0-9]{0,31}$", key))])
    error_message = "access_points keys ${jsonencode([for key in keys(var.access_points) : key if !can(regex("^[a-z][a-z0-9]{0,31}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9]{0,31}$ (lower case letters and digits; the key is part of a policy Sid)."
  }

  # V13
  validation {
    condition = alltrue([
      for access_point in values(var.access_points) : alltrue([
        for id in concat([access_point.posix_user.uid, access_point.posix_user.gid], tolist(access_point.posix_user.secondary_gids)) : id >= 0 && id <= 4294967295 && floor(id) == id
      ]) && length(access_point.posix_user.secondary_gids) <= 16
    ])
    error_message = "access_points with an invalid posix_user: ${jsonencode([for key, access_point in var.access_points : key if !(alltrue([for id in concat([access_point.posix_user.uid, access_point.posix_user.gid], tolist(access_point.posix_user.secondary_gids)) : id >= 0 && id <= 4294967295 && floor(id) == id]) && length(access_point.posix_user.secondary_gids) <= 16)])}. Allowed: uid, gid and each secondary gid a whole number from 0 to 4294967295; at most 16 secondary_gids."
  }

  # V14. RE2 form of the AWS RootDirectory path pattern (no lookahead): 1 to 4 components, none
  # starting with a dot, none holding $ # < > ; ` | & ? { } ^ * or a newline.
  validation {
    condition = alltrue([
      for access_point in values(var.access_points) : access_point.root_directory == null ? true : (
        length(access_point.root_directory.path) <= 100 &&
        can(regex("^(/|(/[^$#<>;`|&?{}^*/\n.][^$#<>;`|&?{}^*/\n]*){1,4})$", access_point.root_directory.path))
      )
    ])
    error_message = "access_points with an invalid root_directory.path: ${jsonencode({ for key, access_point in var.access_points : key => access_point.root_directory.path if access_point.root_directory == null ? false : !(length(access_point.root_directory.path) <= 100 && can(regex("^(/|(/[^$#<>;`|&?{}^*/\n.][^$#<>;`|&?{}^*/\n]*){1,4})$", access_point.root_directory.path))) })}. Allowed: starts with /, at most 100 characters and 4 components, no component starting with ., no $ # < > ; ` | & ? { } ^ * or newline (for example /data/app)."
  }

  validation {
    condition = alltrue([
      for access_point in values(var.access_points) : access_point.root_directory == null ? true : (
        access_point.root_directory.creation_info == null ? false : (
          alltrue([for id in [access_point.root_directory.creation_info.owner_uid, access_point.root_directory.creation_info.owner_gid] : id >= 0 && id <= 4294967295 && floor(id) == id]) &&
          can(regex("^[0-7]{3,4}$", access_point.root_directory.creation_info.permissions))
        )
      )
    ])
    error_message = "access_points with a missing or invalid root_directory.creation_info: ${jsonencode([for key, access_point in var.access_points : key if access_point.root_directory == null ? false : (access_point.root_directory.creation_info == null ? true : !(alltrue([for id in [access_point.root_directory.creation_info.owner_uid, access_point.root_directory.creation_info.owner_gid] : id >= 0 && id <= 4294967295 && floor(id) == id]) && can(regex("^[0-7]{3,4}$", access_point.root_directory.creation_info.permissions))))])}. Allowed: creation_info set with every root_directory; owner_uid and owner_gid whole numbers from 0 to 4294967295; permissions 3 or 4 octal digits (^[0-7]{3,4}$, for example 0750)."
  }
}

variable "client_role_arns" {
  description = "IAM roles allowed to mount through a mount target, keyed by a stable label (^[a-z][a-z0-9_-]{0,63}$). arn is an IAM role ARN (any account; a cross-account role also needs an identity policy). access is read (ClientMount, default), write (+ ClientWrite) or root (+ ClientRootAccess). access_point_key (optional) limits the role to that access point; a role bound to an access point whose uid or gid is 0 needs access = root. Each ARN appears once."
  type = map(object({
    arn              = string
    access           = optional(string, "read")
    access_point_key = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.client_role_arns) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "client_role_arns keys ${jsonencode([for key in keys(var.client_role_arns) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_-]{0,63}$."
  }

  # V15
  validation {
    condition     = alltrue([for client in values(var.client_role_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", client.arn))])
    error_message = "client_role_arns entries ${jsonencode({ for key, client in var.client_role_arns : key => client.arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", client.arn)) })} are not IAM role ARNs. Allowed: arn:<partition>:iam::<12-digit account>:role/<path><name>."
  }

  validation {
    condition     = alltrue([for client in values(var.client_role_arns) : contains(["read", "write", "root"], client.access)])
    error_message = "client_role_arns entries ${jsonencode({ for key, client in var.client_role_arns : key => client.access if !contains(["read", "write", "root"], client.access) })} have an invalid access. Allowed values: read, write, root."
  }

  validation {
    condition     = length(distinct([for client in values(var.client_role_arns) : client.arn])) == length(var.client_role_arns)
    error_message = "client_role_arns names these ARNs more than once: ${jsonencode(distinct([for client in values(var.client_role_arns) : client.arn if length([for other in values(var.client_role_arns) : other if other.arn == client.arn]) > 1]))}. Allowed: each role ARN in one entry (a role in two entries gets the wider access)."
  }

  # V16
  validation {
    condition     = alltrue([for client in values(var.client_role_arns) : client.access_point_key == null ? true : contains(keys(var.access_points), client.access_point_key)])
    error_message = "client_role_arns entries ${jsonencode({ for key, client in var.client_role_arns : key => client.access_point_key if client.access_point_key == null ? false : !contains(keys(var.access_points), client.access_point_key) })} name unknown access points. Allowed: null or a key of access_points (${jsonencode(keys(var.access_points))})."
  }

  # V17
  validation {
    condition = alltrue([
      for client in values(var.client_role_arns) : (client.access_point_key == null ? true : !contains(keys(var.access_points), client.access_point_key)) ? true : (
        client.access == "root" || (var.access_points[client.access_point_key].posix_user.uid != 0 && var.access_points[client.access_point_key].posix_user.gid != 0)
      )
    ])
    error_message = "client_role_arns entries ${jsonencode([for key, client in var.client_role_arns : key if((client.access_point_key == null ? true : !contains(keys(var.access_points), client.access_point_key)) ? false : !(client.access == "root" || (var.access_points[client.access_point_key].posix_user.uid != 0 && var.access_points[client.access_point_key].posix_user.gid != 0)))])} are bound to an access point that enforces uid or gid 0 without access = root. Allowed: access = root for such a binding (enforcing a root identity needs ClientRootAccess), or an access point with a non-root posix_user."
  }
}

variable "backup" {
  description = "EFS native backup policy (AWS Backup default plan: daily, 35 days, default EFS vault). enabled = true (default) sets ENABLED; false sets DISABLED. To back up into your own vault with your key instead, set enabled = false and pass arn to storage/backup."
  type = object({
    enabled = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys; thresholds overrides a default by key. Keys: percent_io_limit, throughput_utilization, client_connections, and burst_credit_balance with throughput.mode = bursting only."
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
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN (arn:<partition>:sns:<region>:<12-digit account>:<topic>)."
  }

  # V18
  validation {
    condition     = length(setsubtract(keys(var.alarms.thresholds), local.alarm_keys)) == 0
    error_message = "alarms.thresholds has unknown keys ${jsonencode(setsubtract(keys(var.alarms.thresholds), local.alarm_keys))} for throughput.mode = \"${var.throughput.mode}\". Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = length(setsubtract(var.alarms.disabled, local.alarm_keys)) == 0
    error_message = "alarms.disabled has unknown keys ${jsonencode(setsubtract(var.alarms.disabled, local.alarm_keys))} for throughput.mode = \"${var.throughput.mode}\". Allowed: ${join(", ", local.alarm_keys)}."
  }
}
