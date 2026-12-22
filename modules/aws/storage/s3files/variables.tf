variable "application" {
  description = "Application name. First part of the rendered name <application>-<environment>-<name> and the Application tag. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, hyphens or underscores."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "File system name part. The file system Name tag is <application>-<environment>-<name>. Letters, digits, hyphens and underscores. The rendered name is validated, not truncated: at most 234 characters, so every derived name fits (alarm names <rendered>-<key> are limited to 255)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 234
    error_message = "The rendered name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 234, so the longest alarm name (<rendered>-lost_and_found_files) stays within 255 characters. Shorten name."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the file system, the access points, the service role and the alarms. At most 46. Keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -; keys must not start with aws:. Provider default_tags count against the same 50-tag AWS limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition = alltrue([
      for key, value in var.tags :
      can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))
    ])
    error_message = "tags entries ${jsonencode([for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)))])} are invalid. Allowed: keys of 1 to 128 and values of 0 to 256 letters, digits, spaces and _ . : / = + @ -."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the file system (kms_key_id). Required. Key IDs and aliases are not accepted, because the provider argument takes an ARN. The key must be in the file system's Region. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN matching ^arn:aws[a-z-]*:kms:<region>:<12-digit account>:key/<key id>$. Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "bucket_arn" {
  description = "ARN of the general purpose S3 bucket the file system is linked to (arn:<partition>:s3:::<bucket>), not an object ARN. Required. The bucket must be in the file system's Region and account, have versioning enabled, and use SSE-S3 or SSE-KMS. Changing it recreates the file system."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.bucket_arn))
    error_message = "bucket_arn is \"${var.bucket_arn}\". Allowed: an S3 bucket ARN matching ^arn:aws[a-z-]*:s3:::<bucket name>$ (3 to 63 lowercase letters, digits, dots or hyphens); object ARNs are not accepted."
  }
}

variable "bucket_kms_key_arns" {
  description = "ARNs of the KMS keys that encrypt the bucket's objects (SSE-KMS). The service role gets KMS use on these keys only through S3 (kms:ViaService) and only for this bucket (encryption context). Empty means the bucket uses SSE-S3 and the role gets no KMS statement."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.bucket_kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", arn))])
    error_message = "bucket_kms_key_arns entries ${jsonencode([for arn in var.bucket_kms_key_arns : arn if !can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", arn))])} are not KMS key ARNs. Allowed: ^arn:aws[a-z-]*:kms:<region>:<12-digit account>:key/<key id>$."
  }

  validation {
    condition     = length(distinct(var.bucket_kms_key_arns)) == length(var.bucket_kms_key_arns)
    error_message = "bucket_kms_key_arns lists the same key more than once: ${jsonencode(var.bucket_kms_key_arns)}. Allowed: each key once."
  }
}

variable "file_system" {
  description = "File system settings. prefix (default null, the whole bucket): the bucket prefix the file system is scoped to, 1 to 1024 characters ending in /. accept_bucket_warning (default false): acknowledge bucket warnings such as a prefix with about 12 million objects. Changing prefix recreates the file system."
  type = object({
    prefix                = optional(string)
    accept_bucket_warning = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.file_system.prefix == null || try(length(var.file_system.prefix) >= 1 && length(var.file_system.prefix) <= 1024 && endswith(var.file_system.prefix, "/"), false)
    error_message = "file_system.prefix is ${var.file_system.prefix == null ? "null" : jsonencode(var.file_system.prefix)}. Allowed: null (the whole bucket) or 1 to 1024 characters ending in /, for example data/."
  }
}

variable "network" {
  description = "Mount targets. security_group_ids (default [], at most 5): security groups for every mount target that sets no override. mount_targets: map of stable key to subnet_id, optional security_group_ids (replaces the shared list, at most 5), ip_address_type (IPV4_ONLY, IPV6_ONLY or DUAL_STACK), ipv4_address and ipv6_address. One mount target per subnet and per Availability Zone, all in one VPC. The VPC default security group is never used: each mount target needs at least one group."
  type = object({
    security_group_ids = optional(list(string), [])
    mount_targets = optional(map(object({
      subnet_id          = string
      security_group_ids = optional(list(string))
      ip_address_type    = optional(string)
      ipv4_address       = optional(string)
      ipv6_address       = optional(string)
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.network.mount_targets) : can(regex("^[A-Za-z0-9_-]{1,64}$", key))])
    error_message = "network.mount_targets keys ${jsonencode([for key in keys(var.network.mount_targets) : key if !can(regex("^[A-Za-z0-9_-]{1,64}$", key))])} are invalid. Allowed: 1 to 64 letters, digits, hyphens or underscores."
  }

  validation {
    condition     = alltrue([for target in values(var.network.mount_targets) : can(regex("^subnet-[0-9a-f]{8,40}$", target.subnet_id))])
    error_message = "network.mount_targets with an invalid subnet_id: ${jsonencode({ for key, target in var.network.mount_targets : key => target.subnet_id if !can(regex("^subnet-[0-9a-f]{8,40}$", target.subnet_id)) })}. Allowed: ^subnet-[0-9a-f]{8,40}$."
  }

  validation {
    condition = alltrue([
      for id in concat(var.network.security_group_ids, flatten([for target in values(var.network.mount_targets) : coalesce(target.security_group_ids, [])])) :
      can(regex("^sg-[0-9a-f]{8,40}$", id))
    ])
    error_message = "network security group IDs ${jsonencode([for id in concat(var.network.security_group_ids, flatten([for target in values(var.network.mount_targets) : coalesce(target.security_group_ids, [])])) : id if !can(regex("^sg-[0-9a-f]{8,40}$", id))])} are invalid. Allowed: ^sg-[0-9a-f]{8,40}$."
  }

  validation {
    condition     = length(var.network.security_group_ids) <= 5 && alltrue([for target in values(var.network.mount_targets) : length(coalesce(target.security_group_ids, [])) <= 5])
    error_message = "network has too many security groups: shared ${length(var.network.security_group_ids)}, per target ${jsonencode({ for key, target in var.network.mount_targets : key => length(coalesce(target.security_group_ids, [])) })}. Allowed: at most 5 security groups per mount target."
  }

  validation {
    condition     = alltrue([for target in values(var.network.mount_targets) : length(target.security_group_ids != null ? target.security_group_ids : var.network.security_group_ids) >= 1])
    error_message = "network.mount_targets ${jsonencode([for key, target in var.network.mount_targets : key if length(target.security_group_ids != null ? target.security_group_ids : var.network.security_group_ids) == 0])} have no security group. Allowed: set network.security_group_ids or the target's security_group_ids; the VPC default security group is never used."
  }

  validation {
    condition     = length(distinct([for target in values(var.network.mount_targets) : target.subnet_id])) == length(var.network.mount_targets)
    error_message = "network.mount_targets use the same subnet more than once: ${jsonencode({ for key, target in var.network.mount_targets : key => target.subnet_id })}. Allowed: one mount target per subnet (and per Availability Zone)."
  }

  validation {
    condition     = alltrue([for target in values(var.network.mount_targets) : target.ip_address_type == null || contains(["IPV4_ONLY", "IPV6_ONLY", "DUAL_STACK"], coalesce(target.ip_address_type, "null"))])
    error_message = "network.mount_targets with an invalid ip_address_type: ${jsonencode({ for key, target in var.network.mount_targets : key => target.ip_address_type if target.ip_address_type != null && !contains(["IPV4_ONLY", "IPV6_ONLY", "DUAL_STACK"], coalesce(target.ip_address_type, "null")) })}. Allowed: null, IPV4_ONLY, IPV6_ONLY or DUAL_STACK."
  }

  validation {
    condition     = alltrue([for target in values(var.network.mount_targets) : target.ipv4_address == null || can(regex("^[0-9]{1,3}\\.[0-9]{1,3}\\.[0-9]{1,3}\\.[0-9]{1,3}$", target.ipv4_address))])
    error_message = "network.mount_targets with an invalid ipv4_address: ${jsonencode({ for key, target in var.network.mount_targets : key => target.ipv4_address if target.ipv4_address != null && !can(regex("^[0-9]{1,3}\\.[0-9]{1,3}\\.[0-9]{1,3}\\.[0-9]{1,3}$", target.ipv4_address)) })}. Allowed: null or a dotted IPv4 address."
  }

  validation {
    condition     = alltrue([for target in values(var.network.mount_targets) : target.ipv6_address == null || can(regex("^[0-9A-Fa-f:.]{3,39}$", target.ipv6_address))])
    error_message = "network.mount_targets with an invalid ipv6_address: ${jsonencode({ for key, target in var.network.mount_targets : key => target.ipv6_address if target.ipv6_address != null && !can(regex("^[0-9A-Fa-f:.]{3,39}$", target.ipv6_address)) })}. Allowed: null or an IPv6 address of 3 to 39 characters."
  }

  validation {
    condition = alltrue([
      for target in values(var.network.mount_targets) :
      (target.ipv4_address == null || target.ip_address_type != "IPV6_ONLY") &&
      (target.ipv6_address == null || contains(["IPV6_ONLY", "DUAL_STACK"], coalesce(target.ip_address_type, "IPV4_ONLY")))
    ])
    error_message = "network.mount_targets with an address that does not match ip_address_type: ${jsonencode({
      for key, target in var.network.mount_targets : key => {
        ip_address_type = target.ip_address_type
        ipv4_address    = target.ipv4_address
        ipv6_address    = target.ipv6_address
      } if !((target.ipv4_address == null || target.ip_address_type != "IPV6_ONLY") && (target.ipv6_address == null || contains(["IPV6_ONLY", "DUAL_STACK"], coalesce(target.ip_address_type, "IPV4_ONLY"))))
    })}. Allowed: ipv4_address only with IPV4_ONLY, DUAL_STACK or null; ipv6_address only with IPV6_ONLY or DUAL_STACK."
  }
}

variable "ha" {
  description = "High availability. multi_az (default false): when true, network.mount_targets must hold at least two mount targets, each in its own Availability Zone. AWS recommends a mount target in every Availability Zone your compute uses."
  type = object({
    multi_az = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.ha.multi_az || length(var.network.mount_targets) >= 2
    error_message = "ha.multi_az is true but network.mount_targets has ${length(var.network.mount_targets)} mount target(s). Allowed: at least 2 mount targets in different Availability Zones when ha.multi_az is true, or ha.multi_az = false."
  }
}

variable "access_points" {
  description = "Access points keyed by stable key (1 to 64 letters, digits, hyphens or underscores; Name tag <rendered>-<key>). Each has posix_user (uid, gid, optional secondary_gids of at most 16; IDs 0 to 4294967295) and optional root_directory (path of 1 to 100 characters, / or up to 4 components; creation_permissions with owner_uid, owner_gid and octal permissions). Every argument recreates the access point when changed."
  type = map(object({
    posix_user = object({
      uid            = number
      gid            = number
      secondary_gids = optional(set(number))
    })
    root_directory = optional(object({
      path = optional(string)
      creation_permissions = optional(object({
        owner_uid   = number
        owner_gid   = number
        permissions = string
      }))
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.access_points) : can(regex("^[A-Za-z0-9_-]{1,64}$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 256])
    error_message = "access_points keys ${jsonencode([for key in keys(var.access_points) : key if !(can(regex("^[A-Za-z0-9_-]{1,64}$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 256)])} are invalid. Allowed: 1 to 64 letters, digits, hyphens or underscores, with the Name tag <rendered>-<key> at most 256 characters."
  }

  validation {
    condition = alltrue(flatten([
      for access_point in values(var.access_points) : [
        for id in concat([access_point.posix_user.uid, access_point.posix_user.gid], tolist(coalesce(access_point.posix_user.secondary_gids, []))) :
        id >= 0 && id <= 4294967295 && floor(id) == id
      ]
    ]))
    error_message = "access_points with an invalid posix_user ID: ${jsonencode([for key, access_point in var.access_points : key if !alltrue([for id in concat([access_point.posix_user.uid, access_point.posix_user.gid], tolist(coalesce(access_point.posix_user.secondary_gids, []))) : id >= 0 && id <= 4294967295 && floor(id) == id])])}. Allowed: whole numbers from 0 to 4294967295 for uid, gid and secondary_gids."
  }

  validation {
    condition     = alltrue([for access_point in values(var.access_points) : length(coalesce(access_point.posix_user.secondary_gids, [])) <= 16])
    error_message = "access_points with more than 16 secondary_gids: ${jsonencode([for key, access_point in var.access_points : key if length(coalesce(access_point.posix_user.secondary_gids, [])) > 16])}. Allowed: at most 16."
  }

  validation {
    condition = alltrue([
      for access_point in values(var.access_points) :
      try(access_point.root_directory.path, null) == null || try(length(access_point.root_directory.path) <= 100 && can(regex("^(/|(/[^.$#<>;`|&?{}^*/\n][^$#<>;`|&?{}^*/\n]*){1,4})$", access_point.root_directory.path)), false)
    ])
    error_message = "access_points with an invalid root_directory.path: ${jsonencode({ for key, access_point in var.access_points : key => try(access_point.root_directory.path, null) if !(try(access_point.root_directory.path, null) == null || try(length(access_point.root_directory.path) <= 100 && can(regex("^(/|(/[^.$#<>;`|&?{}^*/\n][^$#<>;`|&?{}^*/\n]*){1,4})$", access_point.root_directory.path)), false)) })}. Allowed: / or 1 to 4 components of the form /<name>, at most 100 characters; a component must not start with . and must not contain $ # < > ; ` | & ? { } ^ * / or a newline."
  }

  validation {
    condition = alltrue([
      for access_point in values(var.access_points) :
      try(access_point.root_directory.creation_permissions, null) == null || try(
        can(regex("^[0-7]{3,4}$", access_point.root_directory.creation_permissions.permissions)) &&
        alltrue([for id in [access_point.root_directory.creation_permissions.owner_uid, access_point.root_directory.creation_permissions.owner_gid] : id >= 0 && id <= 4294967295 && floor(id) == id]),
        false,
      )
    ])
    error_message = "access_points with invalid root_directory.creation_permissions: ${jsonencode([for key, access_point in var.access_points : key if !(try(access_point.root_directory.creation_permissions, null) == null || try(can(regex("^[0-7]{3,4}$", access_point.root_directory.creation_permissions.permissions)) && alltrue([for id in [access_point.root_directory.creation_permissions.owner_uid, access_point.root_directory.creation_permissions.owner_gid] : id >= 0 && id <= 4294967295 && floor(id) == id]), false))])}. Allowed: permissions of 3 or 4 octal digits (for example 0755) and owner_uid and owner_gid from 0 to 4294967295."
  }
}

variable "clients" {
  description = "Roles allowed to mount the file system, keyed by statement key (a letter, then letters or digits, at most 64; Sid Client<key>). Required and non-empty: without a file system policy any role whose identity policy allows s3files:ClientMount could mount the file system. Each has role_arn, access (read, write or root; default read), access_point_key (optional key of access_points: the role may mount only through that access point) and endpoint_access (default false: adds the s3files-endpoint actions for access from outside the VPC)."
  type = map(object({
    role_arn         = string
    access           = optional(string, "read")
    access_point_key = optional(string)
    endpoint_access  = optional(bool, false)
  }))
  nullable = false

  validation {
    condition     = length(var.clients) >= 1
    error_message = "clients is empty. Allowed: at least one client role. Without a file system policy any role whose identity policy allows s3files:ClientMount can mount every access point."
  }

  validation {
    condition     = alltrue([for key in keys(var.clients) : can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])
    error_message = "clients keys ${jsonencode([for key in keys(var.clients) : key if !can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])} are invalid. Allowed: ^[A-Za-z][A-Za-z0-9]{0,63}$ (the key becomes part of the statement Sid)."
  }

  validation {
    condition     = alltrue([for client in values(var.clients) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", client.role_arn))])
    error_message = "clients entries ${jsonencode({ for key, client in var.clients : key => client.role_arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", client.role_arn)) })} are not IAM role ARNs. Allowed: ^arn:aws[a-z-]*:iam::<12-digit account>:role/<path and name>$; * is not accepted."
  }

  validation {
    condition     = alltrue([for client in values(var.clients) : contains(["read", "write", "root"], client.access)])
    error_message = "clients with an invalid access: ${jsonencode({ for key, client in var.clients : key => client.access if !contains(["read", "write", "root"], client.access) })}. Allowed: read, write or root."
  }

  validation {
    condition     = alltrue([for client in values(var.clients) : client.access_point_key == null || contains(keys(var.access_points), coalesce(client.access_point_key, "null"))])
    error_message = "clients name access points that do not exist: ${jsonencode({ for key, client in var.clients : key => client.access_point_key if client.access_point_key != null && !contains(keys(var.access_points), coalesce(client.access_point_key, "null")) })}. Allowed: null or a key of access_points (${jsonencode(keys(var.access_points))})."
  }
}

variable "synchronization" {
  description = "Synchronization configuration override, off by default (AWS defaults apply). create (default false). import_rules (1 to 10; exactly one root rule with prefix \"\"; other prefixes end in / and are unique): prefix, size_less_than (default 131072 bytes, 0 to 52673613135872) and trigger (ON_DIRECTORY_FIRST_ACCESS, the default, or ON_FILE_ACCESS). expiration_days_after_last_access (default 30, 1 to 365). Removing the override resets the file system to the provider's reset values, not to no configuration."
  type = object({
    create = optional(bool, false)
    import_rules = optional(list(object({
      prefix         = string
      size_less_than = optional(number, 131072)
      trigger        = optional(string, "ON_DIRECTORY_FIRST_ACCESS")
      })), [
      {
        prefix         = ""
        size_less_than = 131072
        trigger        = "ON_DIRECTORY_FIRST_ACCESS"
      },
    ])
    expiration_days_after_last_access = optional(number, 30)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(var.synchronization.import_rules) >= 1 && length(var.synchronization.import_rules) <= 10
    error_message = "synchronization.import_rules has ${length(var.synchronization.import_rules)} rules. Allowed: 1 to 10."
  }

  validation {
    condition     = length([for rule in var.synchronization.import_rules : rule if rule.prefix == ""]) == 1
    error_message = "synchronization.import_rules has ${length([for rule in var.synchronization.import_rules : rule if rule.prefix == ""])} root rules (prefix \"\"). Allowed: exactly one root rule."
  }

  validation {
    condition     = length(distinct([for rule in var.synchronization.import_rules : rule.prefix])) == length(var.synchronization.import_rules)
    error_message = "synchronization.import_rules repeat a prefix: ${jsonencode([for rule in var.synchronization.import_rules : rule.prefix])}. Allowed: each prefix once."
  }

  validation {
    condition     = alltrue([for rule in var.synchronization.import_rules : rule.prefix == "" || (endswith(rule.prefix, "/") && length(rule.prefix) <= 1024)])
    error_message = "synchronization.import_rules prefixes ${jsonencode([for rule in var.synchronization.import_rules : rule.prefix if !(rule.prefix == "" || (endswith(rule.prefix, "/") && length(rule.prefix) <= 1024))])} are invalid. Allowed: \"\" for the root rule, or a prefix of at most 1024 characters ending in /."
  }

  validation {
    condition     = alltrue([for rule in var.synchronization.import_rules : rule.size_less_than >= 0 && rule.size_less_than <= 52673613135872 && floor(rule.size_less_than) == rule.size_less_than])
    error_message = "synchronization.import_rules with an invalid size_less_than: ${jsonencode({ for rule in var.synchronization.import_rules : rule.prefix => rule.size_less_than if !(rule.size_less_than >= 0 && rule.size_less_than <= 52673613135872 && floor(rule.size_less_than) == rule.size_less_than) })}. Allowed: a whole number of bytes from 0 to 52673613135872 (48 TiB)."
  }

  validation {
    condition     = alltrue([for rule in var.synchronization.import_rules : contains(["ON_DIRECTORY_FIRST_ACCESS", "ON_FILE_ACCESS"], rule.trigger)])
    error_message = "synchronization.import_rules with an invalid trigger: ${jsonencode({ for rule in var.synchronization.import_rules : rule.prefix => rule.trigger if !contains(["ON_DIRECTORY_FIRST_ACCESS", "ON_FILE_ACCESS"], rule.trigger) })}. Allowed: ON_DIRECTORY_FIRST_ACCESS or ON_FILE_ACCESS."
  }

  validation {
    condition     = var.synchronization.expiration_days_after_last_access >= 1 && var.synchronization.expiration_days_after_last_access <= 365 && floor(var.synchronization.expiration_days_after_last_access) == var.synchronization.expiration_days_after_last_access
    error_message = "synchronization.expiration_days_after_last_access is ${var.synchronization.expiration_days_after_last_access}. Allowed: a whole number of days from 1 to 365."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN set as the permissions boundary of the service role. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", coalesce(var.permissions_boundary_arn, "null")))
    error_message = "permissions_boundary_arn is \"${coalesce(var.permissions_boundary_arn, "null")}\". Allowed: null or an IAM policy ARN matching ^arn:aws[a-z-]*:iam::<aws or 12-digit account>:policy/<path and name>$."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. Keys: export_failures, import_failures and lost_and_found_files; each default threshold is 1."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", coalesce(var.alarms.sns_topic_arn, "null")))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN matching ^arn:aws[a-z-]*:sns:<region>:<12-digit account>:<topic>(.fifo)?$."
  }

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(["export_failures", "import_failures", "lost_and_found_files"], key)])
    error_message = "alarms.disabled has unknown keys ${jsonencode([for key in var.alarms.disabled : key if !contains(["export_failures", "import_failures", "lost_and_found_files"], key)])}. Allowed: export_failures, import_failures, lost_and_found_files."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(["export_failures", "import_failures", "lost_and_found_files"], key)])
    error_message = "alarms.thresholds has unknown keys ${jsonencode([for key in keys(var.alarms.thresholds) : key if !contains(["export_failures", "import_failures", "lost_and_found_files"], key)])}. Allowed: export_failures, import_failures, lost_and_found_files."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : threshold > 0])
    error_message = "alarms.thresholds ${jsonencode({ for key, threshold in var.alarms.thresholds : key => threshold if threshold <= 0 })} are not positive. Allowed: a threshold greater than 0 (a count)."
  }
}
