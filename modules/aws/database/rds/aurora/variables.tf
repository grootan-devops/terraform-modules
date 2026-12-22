variable "application" {
  description = "Application label: first part of the rendered name <application>-<environment>-<name> and the Application tag. Lowercase letters and digits with single hyphens, first a letter, no trailing hyphen (the Aurora identifier rules)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.application))
    error_message = "application is \"${var.application}\". Allowed: ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ (lowercase letters and digits, single hyphens, first a letter, no trailing hyphen)."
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
  description = "Component name: last part of the rendered name <application>-<environment>-<name>. Same character rules as application. The rendered name is at most 237 characters (child log group, role and alarm names add up to 18 characters). Cluster and instance identifiers longer than 63 characters are truncated with a hash (README)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.name))
    error_message = "name is \"${var.name}\". Allowed: ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ (lowercase letters and digits, single hyphens, first a letter, no trailing hyphen)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 237
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 237 (log group, role and alarm child names append up to 18 characters to limits of 255 and 256)."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource. At most 46 tags in total together with the 4 governance tags (so at most 42 other keys); keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -; no aws: prefix; keys unique ignoring case and not a case variant of Application, Environment, Name or ManagedBy. Governance tags are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(var.tags)} entries, ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} tags together with the governance tags. Allowed: at most 46 tags in total including Application, Environment, Name and ManagedBy (AWS allows 50 per resource; 4 stay free for the stack's default_tags)."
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
    error_message = "tags keys ${jsonencode(keys(var.tags))} repeat a key ignoring case. Allowed: keys unique ignoring case (IAM tag keys are case-insensitive)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !contains(["application", "environment", "name", "managedby"], lower(key)) || contains(["Application", "Environment", "Name", "ManagedBy"], key)])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if contains(["application", "environment", "name", "managedby"], lower(key)) && !contains(["Application", "Environment", "Name", "ManagedBy"], key)])} differ only by case from a governance tag. Allowed: Application, Environment, Name and ManagedBy spelled exactly (they are overwritten) or other keys."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed, symmetric KMS key (ENCRYPT_DECRYPT) that encrypts the cluster storage, backups and snapshots, the managed master user secret, Performance Insights data and every exported log group. Required. The key ARN only: the provider takes an ARN for kms_key_id and performance_insights_kms_key_id. The key must be in the caller's account, Region and partition; a multi-Region key (mrk-) is used as a single-Region key. Create the key with security/kms at the root of your stack and pass its arn. Changing the key replaces the cluster."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f-]{36})$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN arn:<partition>:kms:<region>:<account>:key/<36-character key ID or mrk-<32 hex>>. Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "network" {
  description = "Caller-owned network. subnets maps a stable label (^[a-z][a-z0-9-]*$) to a subnet ID; at least two subnets, at most 20, all in one VPC and in at least two Availability Zones. security_group_ids lists 1 to 5 caller-owned security groups in the same VPC; the VPC default group is rejected. The module creates no security group."
  type = object({
    subnets            = map(string)
    security_group_ids = list(string)
  })
  nullable = false

  validation {
    condition     = length(var.network.subnets) >= 2 && length(var.network.subnets) <= 20
    error_message = "network.subnets has ${length(var.network.subnets)} entries. Allowed: 2 to 20 subnets (a DB subnet group needs subnets in at least two Availability Zones)."
  }

  validation {
    condition     = alltrue([for label in keys(var.network.subnets) : can(regex("^[a-z][a-z0-9-]*$", label))])
    error_message = "network.subnets labels ${jsonencode([for label in keys(var.network.subnets) : label if !can(regex("^[a-z][a-z0-9-]*$", label))])} are invalid. Allowed: ^[a-z][a-z0-9-]*$."
  }

  validation {
    condition     = alltrue([for id in values(var.network.subnets) : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "network.subnets IDs ${jsonencode([for id in values(var.network.subnets) : id if !can(regex("^subnet-[0-9a-f]{8,17}$", id))])} are invalid. Allowed: ^subnet-[0-9a-f]{8,17}$."
  }

  validation {
    condition     = length(distinct(values(var.network.subnets))) == length(var.network.subnets)
    error_message = "network.subnets lists the same subnet ID under two labels: ${jsonencode(values(var.network.subnets))}. Allowed: each subnet once."
  }

  validation {
    condition     = length(var.network.security_group_ids) >= 1 && length(var.network.security_group_ids) <= 5
    error_message = "network.security_group_ids has ${length(var.network.security_group_ids)} entries. Allowed: 1 to 5 caller-owned security group IDs."
  }

  validation {
    condition     = alltrue([for id in var.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "network.security_group_ids entries ${jsonencode([for id in var.network.security_group_ids : id if !can(regex("^sg-[0-9a-f]{8,17}$", id))])} are invalid. Allowed: ^sg-[0-9a-f]{8,17}$."
  }

  validation {
    condition     = length(distinct(var.network.security_group_ids)) == length(var.network.security_group_ids)
    error_message = "network.security_group_ids lists a group twice: ${jsonencode(var.network.security_group_ids)}. Allowed: each group once."
  }
}

variable "master_password_wo" {
  description = "Master user password, write-only: never stored in plan or state. Only with master_user.manage_password = false, together with master_user.password_wo_version (bump it to rotate). 8 to 41 printable characters without / ' \" @ or space. null (default) when RDS manages the password in Secrets Manager."
  type        = string
  default     = null
  ephemeral   = true
  sensitive   = true

  validation {
    condition     = var.master_password_wo == null ? true : length(var.master_password_wo) >= 8 && length(var.master_password_wo) <= 41 && can(regex("^[!-~]+$", var.master_password_wo)) && !can(regex("[/'\"@ ]", var.master_password_wo))
    error_message = "master_password_wo is invalid (value not shown). Allowed: 8 to 41 printable ASCII characters without / ' \" @ or space."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN set as the permissions boundary of the Enhanced Monitoring role. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn)) && length(var.permissions_boundary_arn) >= 20 && length(var.permissions_boundary_arn) <= 2048
    error_message = "permissions_boundary_arn is \"${coalesce(var.permissions_boundary_arn, "null")}\". Allowed: null or an IAM policy ARN arn:<partition>:iam::<aws or account>:policy/<path><name> of 20 to 2,048 characters."
  }
}

variable "database" {
  description = "Engine and database. engine is aurora-postgresql (default) or aurora-mysql (8.x only); standard RDS engines are rejected. engine_version is required: a full version (16.4, 8.0.mysql_aurora.3.08.0) or a prefix (16, 8.0) resolved by the engine version lookup; global secondaries get the resolved version. database_name and port null use the engine defaults (port 5432 or 3306). engine, database_name and port changes replace or modify the cluster (README)."
  type = object({
    engine         = optional(string, "aurora-postgresql")
    engine_version = string
    database_name  = optional(string)
    port           = optional(number)
  })
  nullable = false

  validation {
    condition     = contains(["aurora-postgresql", "aurora-mysql"], var.database.engine)
    error_message = "database.engine is \"${var.database.engine}\". Allowed values: aurora-postgresql, aurora-mysql."
  }

  validation {
    condition     = var.database.engine_version == null ? false : can(regex("^[0-9][0-9A-Za-z._-]*$", var.database.engine_version))
    error_message = "database.engine_version is ${jsonencode(var.database.engine_version)}. Allowed: a non-empty version or version prefix such as 16, 16.4, 8.0 or 8.0.mysql_aurora.3.08.0."
  }

  validation {
    condition     = var.database.engine != "aurora-mysql" || startswith(coalesce(var.database.engine_version, "-"), "8.")
    error_message = "database.engine_version is ${jsonencode(var.database.engine_version)} with engine aurora-mysql. Allowed: an Aurora MySQL 3 version starting with 8. (Aurora MySQL 2, the 5.7 line, is not supported)."
  }

  validation {
    condition = var.database.database_name == null ? true : (
      var.database.engine == "aurora-mysql"
      ? can(regex("^[A-Za-z0-9]{1,64}$", var.database.database_name))
      : can(regex("^[A-Za-z][A-Za-z0-9_]{0,62}$", var.database.database_name))
    )
    error_message = "database.database_name is ${jsonencode(var.database.database_name)} for engine ${var.database.engine}. Allowed: aurora-postgresql ^[A-Za-z][A-Za-z0-9_]{0,62}$; aurora-mysql ^[A-Za-z0-9]{1,64}$. Engine reserved words are rejected by AWS at apply."
  }

  validation {
    condition     = var.database.port == null ? true : var.database.port >= 1150 && var.database.port <= 65535 && floor(var.database.port) == var.database.port
    error_message = "database.port is ${var.database.port == null ? "null" : var.database.port}. Allowed: null (engine default) or a whole number from 1150 to 65535."
  }

}

variable "global" {
  description = "Aurora global database, off by default. cluster: none (default; a single-Region cluster), create (the module creates the global cluster <rendered_name>-global from this cluster, which stays its primary) or existing (this cluster joins the global cluster named by identifier as its primary, at create only). identifier: the existing global cluster; null unless cluster = existing. secondaries: 0 to 10 secondary Regions, one read-only cluster <rendered_name>-<region> each, created through the aws.secondary provider. Per secondary: region (not the primary's Region, no duplicates); kms_key_arn, a customer managed key ARN in that Region, account and partition of kms_key_arn; network, caller-owned subnets and security groups in that Region (same rules as network); instance_count 0 (headless) to 16 (default 1); deletion_protection, null follows protection.deletion_protection and false needs that to be false. A global member needs master_user.manage_password = false, a class other than db.t*, ha.reader_count <= 15 minus the number of secondaries, and an engine version that supports global databases in every Region."
  type = object({
    cluster    = optional(string, "none")
    identifier = optional(string)
    secondaries = optional(list(object({
      region      = string
      kms_key_arn = string
      network = object({
        subnets            = map(string)
        security_group_ids = list(string)
      })
      instance_count      = optional(number, 1)
      deletion_protection = optional(bool)
    })), [])
  })
  default  = {}
  nullable = false

  # G1
  validation {
    condition     = contains(["none", "create", "existing"], var.global.cluster)
    error_message = "global.cluster is ${jsonencode(var.global.cluster)}. Allowed values: none, create, existing."
  }

  # G2
  validation {
    condition = var.global.cluster == "existing" ? (
      var.global.identifier == null ? false : can(regex("^[A-Za-z]([A-Za-z0-9]|-[A-Za-z0-9]){0,254}$", var.global.identifier))
    ) : var.global.identifier == null
    error_message = "global.identifier is ${jsonencode(var.global.identifier)} with global.cluster = ${jsonencode(var.global.cluster)}. Allowed: with existing, the global cluster to join (1 to 255 letters, digits and single hyphens, first a letter, no trailing hyphen); with none or create, null (create names the global cluster <rendered_name>-global)."
  }

  # G3 (was V11): Secrets Manager does not support Aurora global databases.
  validation {
    condition     = var.global.cluster == "none" || !var.master_user.manage_password
    error_message = "global.cluster is ${jsonencode(var.global.cluster)} with master_user.manage_password = ${var.master_user.manage_password}. Allowed: a global database only with master_user.manage_password = false and master_password_wo (Secrets Manager managed passwords are not supported for global databases)."
  }

  # G4 (was V12): global databases need memory-optimized or Serverless v2 instances, not burstable db.t*.
  validation {
    condition     = var.global.cluster == "none" || !startswith(var.capacity.instance_class, "db.t")
    error_message = "global.cluster is ${jsonencode(var.global.cluster)} with capacity.instance_class = \"${var.capacity.instance_class}\". Allowed: a global database with a memory-optimized class (db.r*, db.x*) or db.serverless, not db.t*."
  }

  # G5
  validation {
    condition     = var.global.cluster != "none" || length(var.global.secondaries) == 0
    error_message = "global.secondaries has ${length(var.global.secondaries)} entries with global.cluster = none. Allowed: secondaries only with global.cluster = create or existing."
  }

  # G6
  validation {
    condition     = length(var.global.secondaries) <= 10
    error_message = "global.secondaries has ${length(var.global.secondaries)} entries. Allowed: at most 10 secondary Regions per Aurora global database."
  }

  # G7
  validation {
    condition     = alltrue([for secondary in var.global.secondaries : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", secondary.region))])
    error_message = "global.secondaries regions ${jsonencode([for secondary in var.global.secondaries : secondary.region if !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", secondary.region))])} are invalid. Allowed: AWS Region names such as eu-west-1 or us-gov-west-1."
  }

  # G8 (the primary's Region is checked at plan by a precondition on data.aws_kms_key.secondary)
  validation {
    condition     = length(distinct([for secondary in var.global.secondaries : secondary.region])) == length(var.global.secondaries)
    error_message = "global.secondaries lists a Region twice: ${jsonencode([for secondary in var.global.secondaries : secondary.region])}. Allowed: each Region once (one cluster per Region in a global database)."
  }

  # G9
  validation {
    condition     = alltrue([for secondary in var.global.secondaries : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f-]{36})$", secondary.kms_key_arn))])
    error_message = "global.secondaries kms_key_arn values for Regions ${jsonencode([for secondary in var.global.secondaries : secondary.region if !can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f-]{36})$", secondary.kms_key_arn))])} are null or invalid. Allowed: a KMS key ARN arn:<partition>:kms:<region>:<account>:key/<36-character key ID or mrk-<32 hex>>; key IDs, aliases and AWS managed keys are not accepted."
  }

  # G10
  validation {
    condition = alltrue([
      for secondary in var.global.secondaries : try(
        split(":", secondary.kms_key_arn)[3] == secondary.region && split(":", secondary.kms_key_arn)[4] == split(":", var.kms_key_arn)[4] && split(":", secondary.kms_key_arn)[1] == split(":", var.kms_key_arn)[1],
        false
      )
    ])
    error_message = "global.secondaries kms_key_arn values for Regions ${jsonencode([for secondary in var.global.secondaries : secondary.region if !try(split(":", secondary.kms_key_arn)[3] == secondary.region && split(":", secondary.kms_key_arn)[4] == split(":", var.kms_key_arn)[4] && split(":", secondary.kms_key_arn)[1] == split(":", var.kms_key_arn)[1], false)])} do not match. Allowed: a key in the secondary's own Region, in the account and partition of kms_key_arn (${var.kms_key_arn})."
  }

  # G11
  validation {
    condition = alltrue([
      for secondary in var.global.secondaries : try(
        length(secondary.network.subnets) >= 2 && length(secondary.network.subnets) <= 20
        && alltrue([for label, id in secondary.network.subnets : can(regex("^[a-z][a-z0-9-]*$", label)) && can(regex("^subnet-[0-9a-f]{8,17}$", id))])
        && length(distinct(values(secondary.network.subnets))) == length(secondary.network.subnets),
        false
      )
    ])
    error_message = "global.secondaries network.subnets for Regions ${jsonencode([for secondary in var.global.secondaries : secondary.region if !try(length(secondary.network.subnets) >= 2 && length(secondary.network.subnets) <= 20 && alltrue([for label, id in secondary.network.subnets : can(regex("^[a-z][a-z0-9-]*$", label)) && can(regex("^subnet-[0-9a-f]{8,17}$", id))]) && length(distinct(values(secondary.network.subnets))) == length(secondary.network.subnets), false)])} are invalid. Allowed: 2 to 20 subnets, labels matching ^[a-z][a-z0-9-]*$, IDs matching ^subnet-[0-9a-f]{8,17}$, each subnet once."
  }

  # G12
  validation {
    condition = alltrue([
      for secondary in var.global.secondaries : try(
        length(secondary.network.security_group_ids) >= 1 && length(secondary.network.security_group_ids) <= 5
        && alltrue([for id in secondary.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
        && length(distinct(secondary.network.security_group_ids)) == length(secondary.network.security_group_ids),
        false
      )
    ])
    error_message = "global.secondaries network.security_group_ids for Regions ${jsonencode([for secondary in var.global.secondaries : secondary.region if !try(length(secondary.network.security_group_ids) >= 1 && length(secondary.network.security_group_ids) <= 5 && alltrue([for id in secondary.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))]) && length(distinct(secondary.network.security_group_ids)) == length(secondary.network.security_group_ids), false)])} are invalid. Allowed: 1 to 5 caller-owned security group IDs matching ^sg-[0-9a-f]{8,17}$, each once."
  }

  # G13
  validation {
    condition     = alltrue([for secondary in var.global.secondaries : secondary.instance_count >= 0 && secondary.instance_count <= 16 && floor(secondary.instance_count) == secondary.instance_count])
    error_message = "global.secondaries instance_count values ${jsonencode([for secondary in var.global.secondaries : secondary.instance_count])} include an invalid value. Allowed: a whole number from 0 (headless secondary) to 16."
  }

  # G14: a secondary can become the writer after a switchover or failover, so it is never less
  # protected than the primary.
  validation {
    condition     = alltrue([for secondary in var.global.secondaries : secondary.deletion_protection != false || !var.protection.deletion_protection])
    error_message = "global.secondaries sets deletion_protection = false for Regions ${jsonencode([for secondary in var.global.secondaries : secondary.region if secondary.deletion_protection == false])} with protection.deletion_protection = true. Allowed: null (follow protection.deletion_protection) or true; false only when protection.deletion_protection = false."
  }

  # G15: Aurora allows 15 - s read replicas in the primary cluster of a global database with s secondaries.
  validation {
    condition     = var.ha.reader_count <= 15 - length(var.global.secondaries)
    error_message = "ha.reader_count is ${var.ha.reader_count} with ${length(var.global.secondaries)} global secondaries. Allowed: at most ${15 - length(var.global.secondaries)} readers (15 minus the number of secondary Regions)."
  }
}

variable "master_user" {
  description = "Master user. username: 1 to 16 letters and digits, first a letter (changing it replaces the cluster). manage_password = true (default): RDS creates and rotates the password in Secrets Manager, encrypted with kms_key_arn; password_wo_version stays null. manage_password = false: set master_password_wo and password_wo_version (a whole number >= 1, bump it to rotate)."
  type = object({
    username            = optional(string, "dbadmin")
    manage_password     = optional(bool, true)
    password_wo_version = optional(number)
  })
  default  = {}
  nullable = false

  validation {
    condition     = can(regex("^[A-Za-z][A-Za-z0-9]{0,15}$", var.master_user.username))
    error_message = "master_user.username is ${jsonencode(var.master_user.username)}. Allowed: 1 to 16 letters and digits, first a letter (^[A-Za-z][A-Za-z0-9]{0,15}$). Engine reserved words are rejected by AWS at apply."
  }

  # V9 (version part). The master_password_wo part is a precondition on the cluster.
  validation {
    condition = var.master_user.manage_password == true ? var.master_user.password_wo_version == null : (
      var.master_user.password_wo_version == null ? false : var.master_user.password_wo_version >= 1 && floor(var.master_user.password_wo_version) == var.master_user.password_wo_version
    )
    error_message = "master_user.password_wo_version is ${var.master_user.password_wo_version == null ? "null" : var.master_user.password_wo_version} with manage_password = ${var.master_user.manage_password == null ? "null" : var.master_user.manage_password}. Allowed: null when manage_password = true; a whole number >= 1 when manage_password = false."
  }
}

variable "capacity" {
  description = "Instance capacity. instance_class is db.serverless (Serverless v2, default) or a provisioned class such as db.r6g.large; every module instance uses it. serverless sets the Serverless v2 range in ACUs (multiples of 0.5; min_acu 0 to 256, max_acu 1 to 256) and seconds_until_auto_pause (300 to 86400, only with min_acu = 0); change it only with db.serverless. storage_type is aurora (Standard) or aurora-iopt1 (I/O-Optimized)."
  type = object({
    instance_class = optional(string, "db.serverless")
    serverless = optional(object({
      min_acu                  = optional(number, 0.5)
      max_acu                  = optional(number, 16)
      seconds_until_auto_pause = optional(number)
    }), {})
    storage_type = optional(string, "aurora")
  })
  default  = {}
  nullable = false

  validation {
    condition     = can(regex("^db\\.(serverless|[rxt][0-9]+[a-z]*\\.[0-9a-z]+)$", var.capacity.instance_class))
    error_message = "capacity.instance_class is ${jsonencode(var.capacity.instance_class)}. Allowed: db.serverless or a provisioned Aurora class matching ^db\\.[rxt][0-9]+[a-z]*\\.[0-9a-z]+$ (for example db.r6g.large, db.r7i.xlarge, db.t4g.medium)."
  }

  # V14
  validation {
    condition     = var.capacity.instance_class == "db.serverless" || (var.capacity.serverless.min_acu == 0.5 && var.capacity.serverless.max_acu == 16 && var.capacity.serverless.seconds_until_auto_pause == null)
    error_message = "capacity.serverless is set to ${jsonencode(var.capacity.serverless)} with capacity.instance_class = \"${var.capacity.instance_class}\". Allowed: Serverless v2 settings only with instance_class = \"db.serverless\"; leave serverless at its default with a provisioned class."
  }

  # V15
  validation {
    condition = (
      var.capacity.serverless.min_acu >= 0 && var.capacity.serverless.min_acu <= 256 && floor(var.capacity.serverless.min_acu * 2) == var.capacity.serverless.min_acu * 2
      && var.capacity.serverless.max_acu >= 1 && var.capacity.serverless.max_acu <= 256 && floor(var.capacity.serverless.max_acu * 2) == var.capacity.serverless.max_acu * 2
      && var.capacity.serverless.min_acu <= var.capacity.serverless.max_acu
    )
    error_message = "capacity.serverless has min_acu = ${var.capacity.serverless.min_acu} and max_acu = ${var.capacity.serverless.max_acu}. Allowed: multiples of 0.5, min_acu 0 to 256, max_acu 1 to 256, min_acu <= max_acu."
  }

  validation {
    condition = var.capacity.serverless.seconds_until_auto_pause == null ? true : (
      var.capacity.serverless.min_acu == 0 && var.capacity.serverless.seconds_until_auto_pause >= 300 && var.capacity.serverless.seconds_until_auto_pause <= 86400 && floor(var.capacity.serverless.seconds_until_auto_pause) == var.capacity.serverless.seconds_until_auto_pause
    )
    error_message = "capacity.serverless.seconds_until_auto_pause is ${var.capacity.serverless.seconds_until_auto_pause == null ? "null" : var.capacity.serverless.seconds_until_auto_pause} with min_acu = ${var.capacity.serverless.min_acu}. Allowed: null, or a whole number from 300 to 86400 with min_acu = 0 (auto-pause)."
  }

  # V16
  validation {
    condition     = contains(["aurora", "aurora-iopt1"], var.capacity.storage_type)
    error_message = "capacity.storage_type is ${jsonencode(var.capacity.storage_type)}. Allowed values: aurora (Standard), aurora-iopt1 (I/O-Optimized)."
  }
}

variable "ha" {
  description = "High availability. multi_az = true (default) needs reader_count >= 1; multi_az = false needs reader_count = 0 (a single writer). reader_count is 0 to 14 module-managed readers (i2..iN), placed round-robin over the sorted subnet Availability Zones after the writer i1. reader_promotion_tier (0 to 15) is the failover priority of the readers; the writer has tier 0."
  type = object({
    multi_az              = optional(bool, true)
    reader_count          = optional(number, 1)
    reader_promotion_tier = optional(number, 1)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.ha.reader_count >= 0 && var.ha.reader_count <= 14 && floor(var.ha.reader_count) == var.ha.reader_count
    error_message = "ha.reader_count is ${var.ha.reader_count}. Allowed: a whole number from 0 to 14 (Aurora allows 15 replicas; Auto Scaling may add more up to that limit)."
  }

  validation {
    condition     = var.ha.reader_promotion_tier >= 0 && var.ha.reader_promotion_tier <= 15 && floor(var.ha.reader_promotion_tier) == var.ha.reader_promotion_tier
    error_message = "ha.reader_promotion_tier is ${var.ha.reader_promotion_tier}. Allowed: a whole number from 0 to 15."
  }

  # V17
  validation {
    condition     = var.ha.multi_az ? var.ha.reader_count >= 1 : var.ha.reader_count == 0
    error_message = "ha.multi_az is ${var.ha.multi_az} with ha.reader_count = ${var.ha.reader_count}. Allowed: multi_az = true with reader_count >= 1 (a reader in another AZ to fail over to); multi_az = false with reader_count = 0."
  }
}

variable "backup" {
  description = "Native Aurora automated backups (continuous, point-in-time recovery). retention_days 1 to 35 (default 7). preferred_window hh:mm-hh:mm UTC, at least 30 minutes (null lets AWS pick). skip_final_snapshot = false (default) takes the final snapshot <cluster_identifier>-final on delete. retain_automated_backups = true (default) keeps automated backups after the cluster is deleted."
  type = object({
    retention_days           = optional(number, 7)
    preferred_window         = optional(string)
    copy_tags_to_snapshot    = optional(bool, true)
    skip_final_snapshot      = optional(bool, false)
    retain_automated_backups = optional(bool, true)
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

variable "protection" {
  description = "Deletion protection, on by default: terraform destroy fails with an AWS error until a prior apply sets deletion_protection = false."
  type = object({
    deletion_protection = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "maintenance" {
  description = "Maintenance. preferred_window ddd:hh:mm-ddd:hh:mm UTC in lowercase days, at least 30 minutes (null lets AWS pick). auto_minor_version_upgrade applies minor versions in the window. allow_major_version_upgrade must be true for a major engine_version change. apply_immediately applies changes now instead of in the next window."
  type = object({
    preferred_window            = optional(string)
    auto_minor_version_upgrade  = optional(bool, true)
    allow_major_version_upgrade = optional(bool, false)
    apply_immediately           = optional(bool, false)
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

variable "monitoring" {
  description = "Monitoring, set at cluster level so instances added by Auto Scaling inherit it. enhanced: Enhanced Monitoring through a module role; interval_seconds 1, 5, 10, 15, 30 or 60 when enabled. insights: Performance Insights encrypted with kms_key_arn; mode standard (default) or advanced (Database Insights Advanced, needs enabled = true and retention_days = 465); retention_days 7, 31 x months (1 to 23) or 731."
  type = object({
    enhanced = optional(object({
      enabled          = optional(bool, true)
      interval_seconds = optional(number, 60)
    }), {})
    insights = optional(object({
      enabled        = optional(bool, true)
      mode           = optional(string, "standard")
      retention_days = optional(number, 7)
    }), {})
  })
  default  = {}
  nullable = false

  # V20
  validation {
    condition     = contains([0, 1, 5, 10, 15, 30, 60], var.monitoring.enhanced.interval_seconds) && (!var.monitoring.enhanced.enabled || var.monitoring.enhanced.interval_seconds > 0)
    error_message = "monitoring.enhanced.interval_seconds is ${var.monitoring.enhanced.interval_seconds} with enabled = ${var.monitoring.enhanced.enabled}. Allowed: 0, 1, 5, 10, 15, 30 or 60, and not 0 when enabled = true."
  }

  # V21
  validation {
    condition     = contains(concat([7, 731], [for months in range(1, 24) : months * 31]), var.monitoring.insights.retention_days)
    error_message = "monitoring.insights.retention_days is ${var.monitoring.insights.retention_days}. Allowed: 7, 731, or 31 x months for 1 to 23 months (31, 62, ..., 713)."
  }

  validation {
    condition     = contains(["standard", "advanced"], var.monitoring.insights.mode)
    error_message = "monitoring.insights.mode is ${jsonencode(var.monitoring.insights.mode)}. Allowed values: standard, advanced."
  }

  validation {
    condition     = var.monitoring.insights.mode != "advanced" || (var.monitoring.insights.enabled && var.monitoring.insights.retention_days == 465)
    error_message = "monitoring.insights.mode is advanced with enabled = ${var.monitoring.insights.enabled} and retention_days = ${var.monitoring.insights.retention_days}. Allowed: advanced only with enabled = true and retention_days = 465 (15 months)."
  }
}

variable "logging" {
  description = "CloudWatch Logs exports. exports null (default) exports the engine defaults (aurora-postgresql: postgresql, iam-db-auth-error; aurora-mysql: error, iam-db-auth-error); [] exports nothing. Allowed: aurora-postgresql instance, postgresql, iam-db-auth-error; aurora-mysql audit, error, general, instance, slowquery, iam-db-auth-error. One module log group per type (/aws/rds/cluster/<cluster_identifier>/<type>), encrypted with kms_key_arn, created before the cluster. retention_in_days from the log-group module's list (default 90)."
  type = object({
    exports           = optional(set(string))
    retention_in_days = optional(number, 90)
  })
  default  = {}
  nullable = false

  # V8
  validation {
    condition = var.logging.exports == null ? true : length(setsubtract(var.logging.exports, (
      var.database.engine == "aurora-mysql"
      ? ["audit", "error", "general", "instance", "slowquery", "iam-db-auth-error"]
      : ["instance", "postgresql", "iam-db-auth-error"]
    ))) == 0
    error_message = "logging.exports ${jsonencode(var.logging.exports == null ? [] : var.logging.exports)} has types that ${var.database.engine} cannot export. Allowed for aurora-postgresql: instance, postgresql, iam-db-auth-error; for aurora-mysql: audit, error, general, instance, slowquery, iam-db-auth-error."
  }

  # V22
  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days is ${var.logging.retention_in_days}. Allowed: 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653."
  }
}

variable "access" {
  description = "Client access. iam_auth_enabled turns on IAM database authentication (default true). iam_db_users lists database users that consumer_policy_json grants rds-db:connect (needs iam_auth_enabled; create the users in the database yourself). tls_min_version: TLSv1.2 (default) or TLSv1.3, applied on aurora-mysql (tls_version); aurora-postgresql takes only TLSv1.2 until ssl_min_protocol_version is confirmed. TLS is always enforced (rds.force_ssl = 1 or require_secure_transport = ON)."
  type = object({
    iam_auth_enabled = optional(bool, true)
    iam_db_users     = optional(set(string), [])
    tls_min_version  = optional(string, "TLSv1.2")
  })
  default  = {}
  nullable = false

  # V23
  validation {
    condition     = length(var.access.iam_db_users) == 0 || var.access.iam_auth_enabled
    error_message = "access.iam_db_users is ${jsonencode(var.access.iam_db_users)} with iam_auth_enabled = false. Allowed: iam_db_users only with iam_auth_enabled = true."
  }

  validation {
    condition     = alltrue([for user in var.access.iam_db_users : can(regex("^[A-Za-z0-9_][A-Za-z0-9_.@$-]{0,62}$", user))])
    error_message = "access.iam_db_users entries ${jsonencode([for user in var.access.iam_db_users : user if !can(regex("^[A-Za-z0-9_][A-Za-z0-9_.@$-]{0,62}$", user))])} are invalid. Allowed: ^[A-Za-z0-9_][A-Za-z0-9_.@$-]{0,62}$ (no wildcard, slash or colon, which would widen the rds-db:connect resource)."
  }

  validation {
    condition     = contains(["TLSv1.2", "TLSv1.3"], var.access.tls_min_version)
    error_message = "access.tls_min_version is ${jsonencode(var.access.tls_min_version)}. Allowed values: TLSv1.2, TLSv1.3."
  }

  validation {
    condition     = var.database.engine == "aurora-mysql" || var.access.tls_min_version != "TLSv1.3"
    error_message = "access.tls_min_version is ${var.access.tls_min_version} with engine ${var.database.engine}. Allowed: TLSv1.2 on aurora-postgresql (the module does not set ssl_min_protocol_version yet, so TLSv1.3 would not be enforced); TLSv1.2 or TLSv1.3 on aurora-mysql."
  }
}

variable "parameters" {
  description = "Extra cluster parameter group parameters: parameter name to { value, apply_method }. apply_method is pending-reboot (default, applied at the next reboot) or immediate (dynamic parameters only). The TLS parameters rds.force_ssl, require_secure_transport, tls_version and ssl_min_protocol_version are module-fixed and rejected here."
  type = map(object({
    value        = string
    apply_method = optional(string, "pending-reboot")
  }))
  default  = {}
  nullable = false

  # V24
  validation {
    condition     = length(setintersection([for key in keys(var.parameters) : lower(key)], ["rds.force_ssl", "require_secure_transport", "tls_version", "ssl_min_protocol_version"])) == 0
    error_message = "parameters keys ${jsonencode([for key in keys(var.parameters) : key if contains(["rds.force_ssl", "require_secure_transport", "tls_version", "ssl_min_protocol_version"], lower(key))])} are fixed by the module. Allowed: any parameter except rds.force_ssl, require_secure_transport, tls_version and ssl_min_protocol_version (use access.tls_min_version)."
  }

  # V25
  validation {
    condition     = alltrue([for parameter in values(var.parameters) : contains(["immediate", "pending-reboot"], parameter.apply_method)])
    error_message = "parameters apply_method values ${jsonencode({ for key, parameter in var.parameters : key => parameter.apply_method if !contains(["immediate", "pending-reboot"], parameter.apply_method) })} are invalid. Allowed values: immediate, pending-reboot."
  }

  validation {
    condition     = alltrue([for key, parameter in var.parameters : can(regex("^[A-Za-z][A-Za-z0-9_.:-]{0,254}$", key)) && parameter.value != null])
    error_message = "parameters entries ${jsonencode([for key, parameter in var.parameters : key if !(can(regex("^[A-Za-z][A-Za-z0-9_.:-]{0,254}$", key)) && parameter.value != null)])} are invalid. Allowed: names matching ^[A-Za-z][A-Za-z0-9_.:-]{0,254}$ with a non-null value."
  }
}

variable "associated_roles" {
  description = "Caller-owned IAM roles to associate with the cluster: stable key (^[a-z][a-z0-9_]{0,63}$) to { role_arn, feature_name }. Each role is in the caller's account and trusts rds.amazonaws.com. feature_name names the feature (for example s3Import, s3Export, Lambda on aurora-postgresql); null for aurora-mysql, which uses cluster parameters. At most 5 (default quota)."
  type = map(object({
    role_arn     = string
    feature_name = optional(string)
  }))
  default  = {}
  nullable = false

  # V26 (the account part is a precondition on the association)
  validation {
    condition     = length(var.associated_roles) <= 5
    error_message = "associated_roles has ${length(var.associated_roles)} entries. Allowed: at most 5 (default AWS quota of IAM roles per DB cluster)."
  }

  validation {
    condition     = alltrue([for key, role in var.associated_roles : can(regex("^[a-z][a-z0-9_]{0,63}$", key)) && can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", role.role_arn))])
    error_message = "associated_roles entries ${jsonencode([for key, role in var.associated_roles : key if !(can(regex("^[a-z][a-z0-9_]{0,63}$", key)) && can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", role.role_arn)))])} are invalid. Allowed: keys matching ^[a-z][a-z0-9_]{0,63}$ and role_arn an IAM role ARN arn:<partition>:iam::<account>:role/<path><name>."
  }

  validation {
    condition     = length(distinct([for role in values(var.associated_roles) : role.role_arn])) == length(var.associated_roles)
    error_message = "associated_roles lists the same role_arn under two keys: ${jsonencode([for role in values(var.associated_roles) : role.role_arn])}. Allowed: each role once."
  }

  validation {
    condition     = alltrue([for role in values(var.associated_roles) : role.feature_name == null ? true : can(regex("^[A-Za-z0-9]{1,64}$", role.feature_name))])
    error_message = "associated_roles feature_name values ${jsonencode([for key, role in var.associated_roles : key if role.feature_name == null ? false : !can(regex("^[A-Za-z0-9]{1,64}$", role.feature_name))])} are invalid. Allowed: null or 1 to 64 letters and digits, for example s3Import."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. thresholds overrides a default threshold by key. Keys: cpu_utilization, freeable_memory, replica_lag (reader_count >= 1), acu_utilization (db.serverless), volume_bytes_left (aurora-mysql); a key that does not apply to the cluster is rejected in thresholds and disabled."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  # V27
  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN arn:<partition>:sns:<region>:<account>:<topic>."
  }

  validation {
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["cpu_utilization", "freeable_memory", "replica_lag", "acu_utilization", "volume_bytes_left"])) == 0
    error_message = "alarms keys ${jsonencode(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["cpu_utilization", "freeable_memory", "replica_lag", "acu_utilization", "volume_bytes_left"]))} in thresholds or disabled are unknown. Allowed: cpu_utilization, freeable_memory, replica_lag, acu_utilization, volume_bytes_left."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : value >= 0])
    error_message = "alarms.thresholds ${jsonencode({ for key, value in var.alarms.thresholds : key => value if value < 0 })} are negative. Allowed: numbers >= 0."
  }

  # V28
  validation {
    condition = length(setintersection(setunion(keys(var.alarms.thresholds), var.alarms.disabled), concat(
      var.capacity.instance_class == "db.serverless" ? [] : ["acu_utilization"],
      var.database.engine == "aurora-mysql" ? [] : ["volume_bytes_left"],
      var.ha.reader_count >= 1 ? [] : ["replica_lag"],
    ))) == 0
    error_message = "alarms keys ${jsonencode(setintersection(setunion(keys(var.alarms.thresholds), var.alarms.disabled), concat(var.capacity.instance_class == "db.serverless" ? [] : ["acu_utilization"], var.database.engine == "aurora-mysql" ? [] : ["volume_bytes_left"], var.ha.reader_count >= 1 ? [] : ["replica_lag"])))} in thresholds or disabled do not apply to this cluster (instance_class ${var.capacity.instance_class}, engine ${var.database.engine}, reader_count ${var.ha.reader_count}). Allowed: acu_utilization only with db.serverless, volume_bytes_left only with aurora-mysql, replica_lag only with reader_count >= 1."
  }
}
