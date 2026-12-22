variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag. Lowercase letters, digits and single hyphens, starting with a letter (the OpenSearch domain name allows only a-z, 0-9 and -)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.application))
    error_message = "application must match ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ (lowercase letters, digits and single hyphens, starting with a letter). Got \"${var.application}\"."
  }

  validation {
    condition     = var.application != "sg"
    error_message = "application must not be \"sg\": the security group is named <application>-<environment>-<name>, and EC2 rejects security group names that start with sg-."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>. Lowercase letters, digits and single hyphens. A rendered name over 28 characters is truncated for the domain name (first 23 characters, -, 4-character MD5)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name))
    error_message = "name must match ^[a-z0-9]+(-[a-z0-9]+)*$ (lowercase letters, digits and single hyphens). Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource, including the child log groups, alarms and role. At most 46 entries; keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -; keys must not start with aws:, must be unique ignoring case, and must not be a case variant of a governance tag. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS allows 50 per resource and the module adds 4 governance tags). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))])
    error_message = "tags keys must be 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }

  validation {
    condition = length(distinct([for key in keys(var.tags) : lower(key)])) == length(var.tags) && alltrue([
      for key in keys(var.tags) : !contains(["application", "environment", "name", "managedby"], lower(key)) || contains(["Application", "Environment", "Name", "ManagedBy"], key)
    ])
    error_message = "tags keys must be unique ignoring case and must not be a case variant of Application, Environment, Name or ManagedBy (IAM tag keys are case-insensitive). Got: ${join(", ", keys(var.tags))}."
  }
}

variable "kms_key_arn" {
  description = "ARN (or key ID) of the customer managed, symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT) KMS key in this account and Region that encrypts the domain at rest and the log groups. Required. The module reads the key and passes its ARN everywhere, so either form gives the same plan. Changing the key replaces the domain. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN set as the permissions boundary of the Cognito access role. null sets none. Used only when cognito is set."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be null or an IAM policy ARN (arn:<partition>:iam::<aws or account>:policy/<path><name>). Got ${jsonencode(var.permissions_boundary_arn)}."
  }
}

variable "engine" {
  description = "Engine. version is OpenSearch_<major>.<minor>; legacy Elasticsearch versions are not supported. An incompatible version change replaces the domain; a compatible one is a blue/green upgrade. advanced_options is passed through as string values (for example rest.action.multi.allow_explicit_index)."
  type = object({
    version          = optional(string, "OpenSearch_3.9")
    advanced_options = optional(map(string), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = can(regex("^OpenSearch_[0-9]{1,2}\\.[0-9]{1,2}$", var.engine.version))
    error_message = "engine.version must match ^OpenSearch_[0-9]{1,2}\\.[0-9]{1,2}$, for example OpenSearch_3.9. Elasticsearch_X.Y is not supported. Got \"${var.engine.version}\"."
  }
}

variable "cluster" {
  description = "Node layout. Defaults to a single-AZ shape: two r7g.large.search data nodes, no dedicated master, no warm or coordinator nodes. Production stacks set three dedicated masters and a multiple of three data nodes together with ha.standby. warm adds UltraWarm (and optionally cold storage); coordinator adds coordinator nodes. Both need a dedicated master."
  type = object({
    instance_type  = optional(string, "r7g.large.search")
    instance_count = optional(number, 2)
    dedicated_master = optional(object({
      enabled = optional(bool, false)
      type    = optional(string, "m7g.large.search")
      count   = optional(number, 3)
    }), {})
    warm = optional(object({
      count                = number
      type                 = string
      cold_storage_enabled = optional(bool, false)
    }), null)
    coordinator = optional(object({
      count = number
      type  = string
    }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for type in compact([var.cluster.instance_type, var.cluster.dedicated_master.enabled ? var.cluster.dedicated_master.type : null, try(var.cluster.coordinator.type, null)]) :
      can(regex("^[a-z0-9]+\\.[a-z0-9]+\\.search$", type))
    ]) && (var.cluster.warm == null ? true : can(regex("^(ultrawarm1|oi2)\\.[a-z0-9]+\\.search$", var.cluster.warm.type)))
    error_message = "cluster instance types must match ^[a-z0-9]+\\.[a-z0-9]+\\.search$ (data, master, coordinator) and warm.type ^(ultrawarm1|oi2)\\.[a-z0-9]+\\.search$. Got instance_type=${jsonencode(var.cluster.instance_type)}, dedicated_master.type=${jsonencode(var.cluster.dedicated_master.type)}, coordinator.type=${jsonencode(try(var.cluster.coordinator.type, null))}, warm.type=${jsonencode(try(var.cluster.warm.type, null))}."
  }

  # X1: these families do not support encryption at rest (and T2, M3, R3 lack fine-grained access control). The module always encrypts.
  validation {
    condition = alltrue([
      for type in compact([var.cluster.instance_type, var.cluster.dedicated_master.enabled ? var.cluster.dedicated_master.type : null, try(var.cluster.coordinator.type, null)]) :
      !contains(["t2", "m3", "r3"], split(".", type)[0])
    ])
    error_message = "cluster instance families t2, m3 and r3 do not support encryption at rest, which this module always enables. Got instance_type=${jsonencode(var.cluster.instance_type)}, dedicated_master.type=${jsonencode(var.cluster.dedicated_master.enabled ? var.cluster.dedicated_master.type : null)}, coordinator.type=${jsonencode(try(var.cluster.coordinator.type, null))}. Choose a current-generation family such as r7g or m7g."
  }

  # X2: T3 restrictions from the supported instance types page. T3 with ha.standby fails the standby family check on ha.
  validation {
    condition = split(".", var.cluster.instance_type)[0] != "t3" || (
      !var.maintenance.auto_tune.enabled && var.cluster.warm == null && var.cluster.instance_count <= 10
    )
    error_message = "A t3 data node type supports no Auto-Tune, no UltraWarm or cold storage, and at most 10 data nodes. Got instance_type=\"${var.cluster.instance_type}\", maintenance.auto_tune.enabled=${var.maintenance.auto_tune.enabled}, warm=${var.cluster.warm == null ? "null" : "set"}, instance_count=${var.cluster.instance_count}. Set maintenance.auto_tune.enabled = false, warm = null and instance_count <= 10, or choose another family."
  }

  validation {
    condition     = var.cluster.instance_count >= 1 && floor(var.cluster.instance_count) == var.cluster.instance_count
    error_message = "cluster.instance_count must be a whole number of at least 1. Got ${var.cluster.instance_count}."
  }

  # X14: dedicated master count and type.
  validation {
    condition = !var.cluster.dedicated_master.enabled || (
      var.cluster.dedicated_master.type != null && var.cluster.dedicated_master.count != null &&
      try(var.cluster.dedicated_master.count >= 3 && var.cluster.dedicated_master.count != 4 && floor(var.cluster.dedicated_master.count) == var.cluster.dedicated_master.count, false)
    )
    error_message = "cluster.dedicated_master with enabled = true needs a type and a whole count of at least 3 that is not 4 (ClusterConfig API). Got type=${jsonencode(var.cluster.dedicated_master.type)}, count=${jsonencode(var.cluster.dedicated_master.count)}."
  }

  # X15: features that need a dedicated master.
  validation {
    condition     = var.cluster.dedicated_master.enabled || (var.cluster.instance_count <= 10 && var.cluster.warm == null && var.cluster.coordinator == null)
    error_message = "More than 10 data nodes, UltraWarm and coordinator nodes each need cluster.dedicated_master.enabled = true. Got instance_count=${var.cluster.instance_count}, warm=${var.cluster.warm == null ? "null" : "set"}, coordinator=${var.cluster.coordinator == null ? "null" : "set"}, dedicated_master.enabled=false."
  }

  validation {
    condition     = var.cluster.warm == null ? true : try(var.cluster.warm.count >= 2 && var.cluster.warm.count <= 150 && floor(var.cluster.warm.count) == var.cluster.warm.count, false)
    error_message = "cluster.warm.count must be a whole number from 2 to 150. Got ${jsonencode(try(var.cluster.warm.count, null))}."
  }

  validation {
    condition     = var.cluster.coordinator == null ? true : try(var.cluster.coordinator.count >= 1 && floor(var.cluster.coordinator.count) == var.cluster.coordinator.count, false)
    error_message = "cluster.coordinator.count must be a whole number of at least 1. Got ${jsonencode(try(var.cluster.coordinator.count, null))}."
  }
}

variable "ha" {
  description = "High availability. Default is single-AZ without standby (availability_zone_count = 1, standby = false), which suits dev only. Production stacks must set ha (availability_zone_count = 3, standby = true) together with three dedicated masters and a multiple of three data nodes."
  type = object({
    availability_zone_count = optional(number, 1)
    standby                 = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([1, 2, 3], var.ha.availability_zone_count)
    error_message = "ha.availability_zone_count must be 1, 2 or 3. Got ${var.ha.availability_zone_count}."
  }

  # X16: at least one data node per Availability Zone.
  validation {
    condition     = var.cluster.instance_count >= var.ha.availability_zone_count
    error_message = "cluster.instance_count (${var.cluster.instance_count}) must be at least ha.availability_zone_count (${var.ha.availability_zone_count}): each zone needs a data node."
  }

  # X12: Multi-AZ with Standby requirements (Multi-AZ page, limitations).
  validation {
    condition = !var.ha.standby || (
      var.ha.availability_zone_count == 3 &&
      var.cluster.dedicated_master.enabled &&
      var.cluster.dedicated_master.count == 3 &&
      contains(["m5", "c5", "r5", "r6g", "c6g", "m6g", "r6gd", "r7g", "c7g", "m7g", "r7gd", "i3", "or1", "or2", "om2", "oi2"], split(".", var.cluster.instance_type)[0]) &&
      contains(["m5", "c5", "r5", "r6g", "c6g", "m6g", "r6gd", "r7g", "c7g", "m7g", "r7gd", "i3", "or1", "or2", "om2", "oi2"], split(".", coalesce(var.cluster.dedicated_master.type, "none.none"))[0]) &&
      !(var.storage.ebs_enabled && contains(["gp2", "standard"], var.storage.volume_type)) &&
      var.maintenance.auto_tune.enabled &&
      (var.cluster.warm == null ? true : try(var.cluster.warm.count % 3 == 0, false)) &&
      local.engine_version_number >= 103
    )
    error_message = "ha.standby = true needs availability_zone_count = 3, dedicated_master.enabled = true with count = 3, data and master families in m5, c5, r5, r6g, c6g, m6g, r6gd, r7g, c7g, m7g, r7gd, i3, or1, or2, om2, oi2, volume_type gp3 or io1 (or instance storage), maintenance.auto_tune.enabled = true, a warm count that is a multiple of 3, and OpenSearch 1.3 or later. Got availability_zone_count=${var.ha.availability_zone_count}, dedicated_master.enabled=${var.cluster.dedicated_master.enabled}, dedicated_master.count=${jsonencode(var.cluster.dedicated_master.count)}, instance_type=\"${var.cluster.instance_type}\", dedicated_master.type=${jsonencode(var.cluster.dedicated_master.type)}, ebs_enabled=${var.storage.ebs_enabled}, volume_type=\"${var.storage.volume_type}\", auto_tune.enabled=${var.maintenance.auto_tune.enabled}, warm.count=${jsonencode(try(var.cluster.warm.count, null))}, engine.version=\"${var.engine.version}\"."
  }

  # X13: module contract; AWS recommends a multiple of three data nodes with standby.
  validation {
    condition     = !var.ha.standby || var.cluster.instance_count % 3 == 0
    error_message = "ha.standby = true needs cluster.instance_count to be a multiple of 3 (one copy per zone). Got instance_count=${var.cluster.instance_count}."
  }
}

variable "storage" {
  description = "EBS storage for data nodes. throughput (MiB/s, at least 125) applies to gp3 only and defaults to 125 for gp3; iops applies to gp3 and io1 (required for io1). Set ebs_enabled = false for instance-store families (i4i, i7i, i8g, i8ge, im4gn, i4g, r6gd, r8gd)."
  type = object({
    ebs_enabled = optional(bool, true)
    volume_type = optional(string, "gp3")
    volume_size = optional(number, 100)
    iops        = optional(number, null)
    throughput  = optional(number, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["standard", "gp2", "io1", "gp3"], var.storage.volume_type)
    error_message = "storage.volume_type must be standard, gp2, io1 or gp3. Got \"${var.storage.volume_type}\"."
  }

  # X17: EBS argument combinations (provider docs, domain.go ebsVolumeTypePermits*, supported instance types page).
  validation {
    condition = !var.storage.ebs_enabled || (
      var.storage.volume_size != null &&
      try(var.storage.volume_size >= 1 && floor(var.storage.volume_size) == var.storage.volume_size, false) &&
      (var.storage.throughput == null || (var.storage.volume_type == "gp3" && try(var.storage.throughput >= 125, false))) &&
      (var.storage.iops == null || contains(["gp3", "io1"], var.storage.volume_type)) &&
      (var.storage.volume_type != "io1" || var.storage.iops != null)
    )
    error_message = "storage with ebs_enabled = true needs a whole volume_size of at least 1; throughput only with gp3 and at least 125; iops only with gp3 or io1; and iops with io1. Got volume_type=\"${var.storage.volume_type}\", volume_size=${jsonencode(var.storage.volume_size)}, iops=${jsonencode(var.storage.iops)}, throughput=${jsonencode(var.storage.throughput)}."
  }

  validation {
    condition     = !var.storage.ebs_enabled || !contains(["i4i", "i7i", "i8g", "i8ge", "im4gn", "i4g", "r6gd", "r8gd"], split(".", var.cluster.instance_type)[0])
    error_message = "cluster.instance_type \"${var.cluster.instance_type}\" uses instance storage and does not support EBS (supported instance types page). Set storage.ebs_enabled = false."
  }

  validation {
    condition     = !var.storage.ebs_enabled || var.storage.volume_type == "gp3" || !contains(["c7g", "m7g", "r7g", "r7gd", "c7i", "m7i", "r7i", "c8g", "m8g", "r8g"], split(".", var.cluster.instance_type)[0])
    error_message = "cluster.instance_type \"${var.cluster.instance_type}\" supports only gp3 EBS volumes (supported instance types page). Got storage.volume_type=\"${var.storage.volume_type}\"."
  }
}

variable "network" {
  description = "VPC placement. One subnet per Availability Zone (the count must equal ha.availability_zone_count), all in vpc_id. The module creates a security group with no egress and HTTPS (443) ingress only from ingress_security_group_ids. null makes a public domain and needs access.public_endpoint_allowed = true. Switching between VPC and public replaces the domain."
  type = object({
    vpc_id                     = string
    subnet_ids                 = list(string)
    ingress_security_group_ids = optional(set(string), [])
  })
  default = null

  validation {
    condition     = var.network == null ? true : can(regex("^vpc-[0-9a-f]{8,17}$", var.network.vpc_id))
    error_message = "network.vpc_id must match ^vpc-[0-9a-f]{8,17}$. Got ${jsonencode(try(var.network.vpc_id, null))}."
  }

  validation {
    condition     = var.network == null ? true : alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "network.subnet_ids entries must match ^subnet-[0-9a-f]{8,17}$. Invalid: ${jsonencode(try([for id in var.network.subnet_ids : id if !can(regex("^subnet-[0-9a-f]{8,17}$", id))], []))}."
  }

  validation {
    condition     = var.network == null ? true : length(var.network.subnet_ids) >= 1 && length(var.network.subnet_ids) <= 3 && length(distinct(var.network.subnet_ids)) == length(var.network.subnet_ids)
    error_message = "network.subnet_ids must hold 1 to 3 distinct subnet IDs. Got ${jsonencode(try(var.network.subnet_ids, null))}."
  }

  validation {
    condition     = var.network == null ? true : alltrue([for id in var.network.ingress_security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "network.ingress_security_group_ids entries must match ^sg-[0-9a-f]{8,17}$. Invalid: ${jsonencode(try([for id in var.network.ingress_security_group_ids : id if !can(regex("^sg-[0-9a-f]{8,17}$", id))], []))}."
  }

  # X11: one subnet per Availability Zone.
  validation {
    condition     = var.network == null ? true : length(var.network.subnet_ids) == var.ha.availability_zone_count
    error_message = "network.subnet_ids must hold one subnet per Availability Zone: ${var.ha.availability_zone_count} (ha.availability_zone_count). Got ${try(length(var.network.subnet_ids), 0)}."
  }
}

variable "access" {
  description = "Domain access policy. principal_arns (IAM roles, users or account roots) may call es:ESHttp* on the domain's subresources; empty means the current account root, which delegates to IAM. open_to_all_principals writes Principal AWS \"*\" (needs fine-grained access control; required by SAML). public_endpoint_allowed is the explicit opt-in for a public domain (network = null). source_cidrs restricts a public domain by aws:SourceIp."
  type = object({
    principal_arns          = optional(set(string), [])
    open_to_all_principals  = optional(bool, false)
    public_endpoint_allowed = optional(bool, false)
    source_cidrs            = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for arn in var.access.principal_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/.+|user/.+)$", arn))])
    error_message = "access.principal_arns entries must be IAM role, user or account root ARNs. Invalid: ${jsonencode([for arn in var.access.principal_arns : arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/.+|user/.+)$", arn))])}."
  }

  validation {
    condition     = alltrue([for cidr in var.access.source_cidrs : can(cidrhost(cidr, 0))])
    error_message = "access.source_cidrs entries must be IPv4 or IPv6 CIDR blocks. Invalid: ${jsonencode([for cidr in var.access.source_cidrs : cidr if !can(cidrhost(cidr, 0))])}."
  }

  # X8: a domain is VPC or public; public needs the explicit opt-in.
  validation {
    condition     = (var.network == null) == var.access.public_endpoint_allowed
    error_message = "A domain is either in a VPC (network set, access.public_endpoint_allowed = false) or public (network = null, access.public_endpoint_allowed = true). Got network=${var.network == null ? "null" : "set"}, public_endpoint_allowed=${var.access.public_endpoint_allowed}."
  }

  # X9: IP-based policies are not allowed on VPC domains.
  validation {
    condition     = var.network == null || length(var.access.source_cidrs) == 0
    error_message = "access.source_cidrs applies only to a public domain; VPC domains do not accept IP-based policies. Use network.ingress_security_group_ids. Got source_cidrs=${jsonencode(var.access.source_cidrs)} with network set."
  }

  # X10: the principal list would be ignored.
  validation {
    condition     = !var.access.open_to_all_principals || length(var.access.principal_arns) == 0
    error_message = "access.open_to_all_principals = true writes Principal \"*\"; principal_arns must then be empty. Got principal_arns=${jsonencode(var.access.principal_arns)}."
  }
}

variable "fine_grained_access" {
  description = "Fine-grained access control. On by default with an IAM master user (master_user_arn, an IAM role or user ARN). The internal user database (master user name and password) is not supported, because the password would be stored in state. Turning FGAC off later replaces the domain. jwt enables JWT authentication for the API (OpenSearch 2.11 or later; jwks_url needs 3.3 or later)."
  type = object({
    enabled         = optional(bool, true)
    master_user_arn = optional(string, null)
    jwt = optional(object({
      jwks_url    = optional(string, null)
      public_key  = optional(string, null)
      roles_key   = optional(string, null)
      subject_key = optional(string, null)
    }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.fine_grained_access.master_user_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/.+$", var.fine_grained_access.master_user_arn))
    error_message = "fine_grained_access.master_user_arn must be an IAM role or user ARN. Got ${jsonencode(var.fine_grained_access.master_user_arn)}."
  }

  # X3: the internal user database is not supported (standard 06 Secrets).
  validation {
    condition     = !var.fine_grained_access.enabled || var.fine_grained_access.master_user_arn != null
    error_message = "fine_grained_access.enabled = true needs master_user_arn (an IAM role or user ARN). The internal user database is not supported because its password would be stored in state. Set master_user_arn, or set enabled = false explicitly."
  }

  # X4: features that need fine-grained access control.
  validation {
    condition = var.fine_grained_access.enabled || (
      var.fine_grained_access.master_user_arn == null && var.fine_grained_access.jwt == null && var.saml == null &&
      !contains(var.logging.log_types, "AUDIT_LOGS") && !var.access.open_to_all_principals
    )
    error_message = "fine_grained_access.enabled = false cannot be combined with master_user_arn, jwt, saml, the AUDIT_LOGS log type or access.open_to_all_principals. Got master_user_arn=${jsonencode(var.fine_grained_access.master_user_arn)}, jwt=${var.fine_grained_access.jwt == null ? "null" : "set"}, saml=${var.saml == null ? "null" : "set"}, log_types=${jsonencode(var.logging.log_types)}, open_to_all_principals=${var.access.open_to_all_principals}."
  }

  # X5: JWT options (provider docs, validateJWTOptionsVersion).
  validation {
    condition = var.fine_grained_access.jwt == null ? true : (
      (var.fine_grained_access.jwt.jwks_url != null || var.fine_grained_access.jwt.public_key != null) &&
      local.engine_version_number >= 211 &&
      (var.fine_grained_access.jwt.jwks_url == null || local.engine_version_number >= 303)
    )
    error_message = "fine_grained_access.jwt needs jwks_url or public_key and OpenSearch 2.11 or later; jwks_url needs OpenSearch 3.3 or later. Got engine.version=\"${var.engine.version}\", jwks_url=${try(var.fine_grained_access.jwt.jwks_url == null ? "null" : "set", "null")}, public_key=${try(var.fine_grained_access.jwt.public_key == null ? "null" : "set", "null")}."
  }

  validation {
    condition = var.fine_grained_access.jwt == null ? true : (
      (var.fine_grained_access.jwt.jwks_url == null ? true : length(var.fine_grained_access.jwt.jwks_url) >= 1 && length(var.fine_grained_access.jwt.jwks_url) <= 2048) &&
      alltrue([for key in [var.fine_grained_access.jwt.roles_key, var.fine_grained_access.jwt.subject_key] : key == null ? true : length(key) >= 1 && length(key) <= 64])
    )
    error_message = "fine_grained_access.jwt.jwks_url must be 1 to 2048 characters, and roles_key and subject_key 1 to 64 characters. Got jwks_url length=${try(length(var.fine_grained_access.jwt.jwks_url), "null")}, roles_key=${jsonencode(try(var.fine_grained_access.jwt.roles_key, null))} (length ${try(length(var.fine_grained_access.jwt.roles_key), "null")}), subject_key=${jsonencode(try(var.fine_grained_access.jwt.subject_key, null))} (length ${try(length(var.fine_grained_access.jwt.subject_key), "null")})."
  }
}

variable "cognito" {
  description = "Cognito authentication for OpenSearch Dashboards. The module creates the Cognito access role (trust opensearchservice.amazonaws.com, managed policy AmazonOpenSearchServiceCognitoAccess). Add the identity pool's authenticated role to access.principal_arns. Cannot be combined with saml."
  type = object({
    user_pool_id     = string
    identity_pool_id = string
  })
  default = null

  validation {
    condition     = var.cognito == null ? true : can(regex("^[\\w-]+_[0-9a-zA-Z]+$", var.cognito.user_pool_id)) && length(var.cognito.user_pool_id) <= 55
    error_message = "cognito.user_pool_id must look like <region>_<id>, for example us-east-1_AbCdEf123. Got ${jsonencode(try(var.cognito.user_pool_id, null))}."
  }

  # X22: identity pool ID form region:uuid. Any lowercase Region prefix (us, us-gov, eusc and so on).
  validation {
    condition     = var.cognito == null ? true : can(regex("^[a-z]+(-[a-z]+)+-[0-9]+:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.cognito.identity_pool_id))
    error_message = "cognito.identity_pool_id must be <region>:<uuid>, for example us-east-1:12345678-1234-1234-1234-123456789012. Got ${jsonencode(try(var.cognito.identity_pool_id, null))}."
  }
}

variable "saml" {
  description = "SAML authentication for OpenSearch Dashboards. Needs fine_grained_access.enabled and access.open_to_all_principals = true (AWS: SAML users otherwise get access-denied errors). Cannot be combined with cognito. idp_entity_id must be a URL."
  type = object({
    idp_entity_id           = string
    idp_metadata_content    = string
    master_backend_role     = optional(string, null)
    master_user_name        = optional(string, null)
    roles_key               = optional(string, null)
    subject_key             = optional(string, null)
    session_timeout_minutes = optional(number, 60)
  })
  default = null

  validation {
    condition     = var.saml == null ? true : can(regex("^https?://[^\\s]+$", var.saml.idp_entity_id)) && length(trimspace(var.saml.idp_metadata_content)) > 0
    error_message = "saml.idp_entity_id must be a URL (http:// or https://) and saml.idp_metadata_content must be non-empty. Got idp_entity_id=${jsonencode(try(var.saml.idp_entity_id, null))}."
  }

  validation {
    condition     = var.saml == null ? true : try(var.saml.session_timeout_minutes >= 1 && var.saml.session_timeout_minutes <= 1440 && floor(var.saml.session_timeout_minutes) == var.saml.session_timeout_minutes, false)
    error_message = "saml.session_timeout_minutes must be a whole number from 1 to 1440. Got ${jsonencode(try(var.saml.session_timeout_minutes, null))}."
  }

  # X6: one Dashboards authentication method at a time.
  validation {
    condition     = var.saml == null || var.cognito == null
    error_message = "saml and cognito cannot both be set: a domain supports one Dashboards authentication method at a time."
  }

  # X7: SAML needs an open resource policy.
  validation {
    condition     = var.saml == null || var.access.open_to_all_principals
    error_message = "saml needs access.open_to_all_principals = true; AWS documents access-denied errors for SAML users otherwise. Got open_to_all_principals=${var.access.open_to_all_principals}."
  }
}

variable "endpoint" {
  description = "HTTPS endpoint. HTTPS is always enforced. tls_security_policy is any AWS policy except Policy-Min-TLS-1-0-2019-07. ip_address_type dualstack cannot be reverted to ipv4 without replacing the domain. custom sets a custom endpoint with an ISSUED ACM certificate in the same account; the caller owns the DNS record."
  type = object({
    tls_security_policy = optional(string, "Policy-Min-TLS-1-2-PFS-2023-10")
    ip_address_type     = optional(string, "ipv4")
    custom = optional(object({
      domain_name     = string
      certificate_arn = string
    }), null)
  })
  default  = {}
  nullable = false

  # X19: no TLS 1.0 policy.
  validation {
    condition     = contains(["Policy-Min-TLS-1-2-2019-07", "Policy-Min-TLS-1-2-PFS-2023-10", "Policy-Min-TLS-1-2-RFC9151-FIPS-2024-08", "Policy-Min-TLS-1-2-FIPS-PQ-2026-10"], var.endpoint.tls_security_policy)
    error_message = "endpoint.tls_security_policy must be Policy-Min-TLS-1-2-2019-07, Policy-Min-TLS-1-2-PFS-2023-10, Policy-Min-TLS-1-2-RFC9151-FIPS-2024-08 or Policy-Min-TLS-1-2-FIPS-PQ-2026-10 (Policy-Min-TLS-1-0-2019-07 allows TLS 1.0). Got \"${var.endpoint.tls_security_policy}\"."
  }

  validation {
    condition     = contains(["ipv4", "dualstack"], var.endpoint.ip_address_type)
    error_message = "endpoint.ip_address_type must be ipv4 or dualstack. Got \"${var.endpoint.ip_address_type}\"."
  }

  validation {
    condition = var.endpoint.custom == null ? true : (
      length(var.endpoint.custom.domain_name) <= 255 &&
      can(regex("^([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\\.)+[A-Za-z0-9][A-Za-z0-9-]{0,61}[A-Za-z0-9]$", var.endpoint.custom.domain_name)) &&
      can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]+$", var.endpoint.custom.certificate_arn))
    )
    error_message = "endpoint.custom.domain_name must be a fully qualified domain name (at most 255 characters) and certificate_arn an ACM certificate ARN. Got domain_name=${jsonencode(try(var.endpoint.custom.domain_name, null))}, certificate_arn=${jsonencode(try(var.endpoint.custom.certificate_arn, null))}."
  }
}

variable "maintenance" {
  description = "Maintenance. The off-peak window is always on; off_peak_start sets its UTC start (HH:MM, null keeps the AWS default 22:00 local time of the Region). auto_software_update installs service software updates in the window. deployment_strategy is Default or CapacityOptimized. auto_tune uses the off-peak window; rollback_on_disable may only be NO_ROLLBACK (DEFAULT_ROLLBACK needs a deprecated maintenance schedule) and only when auto_tune.enabled = false."
  type = object({
    auto_software_update = optional(bool, true)
    deployment_strategy  = optional(string, null)
    off_peak_start       = optional(string, null)
    auto_tune = optional(object({
      enabled             = optional(bool, true)
      rollback_on_disable = optional(string, null)
    }), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.maintenance.deployment_strategy == null ? true : contains(["Default", "CapacityOptimized"], var.maintenance.deployment_strategy)
    error_message = "maintenance.deployment_strategy must be null, Default or CapacityOptimized. Got ${jsonencode(var.maintenance.deployment_strategy)}."
  }

  validation {
    condition     = var.maintenance.off_peak_start == null ? true : can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", var.maintenance.off_peak_start))
    error_message = "maintenance.off_peak_start must be HH:MM in UTC (hours 00 to 23, minutes 00 to 59). Got ${jsonencode(var.maintenance.off_peak_start)}."
  }

  validation {
    condition     = var.maintenance.auto_tune.rollback_on_disable == null ? true : var.maintenance.auto_tune.rollback_on_disable == "NO_ROLLBACK"
    error_message = "maintenance.auto_tune.rollback_on_disable must be null or NO_ROLLBACK. DEFAULT_ROLLBACK needs an Auto-Tune maintenance_schedule, which is deprecated and not exposed. Got ${jsonencode(var.maintenance.auto_tune.rollback_on_disable)}."
  }

  # X20: rollback_on_disable applies only when disabling Auto-Tune.
  validation {
    condition     = !var.maintenance.auto_tune.enabled || var.maintenance.auto_tune.rollback_on_disable == null
    error_message = "maintenance.auto_tune.rollback_on_disable applies only when auto_tune.enabled = false. Got enabled=true, rollback_on_disable=${jsonencode(var.maintenance.auto_tune.rollback_on_disable)}."
  }
}

variable "logging" {
  description = "Log publishing to CloudWatch Logs. Each log type gets a log group /aws/opensearch/domains/<domain>/<type> encrypted with kms_key_arn and a log-group-scoped resource policy for es.amazonaws.com. Defaults to application and audit logs (Security Hub Opensearch.4 and .5). Audit logs need fine-grained access control and must also be enabled in Dashboards; slow logs need thresholds set in the cluster. An empty set publishes nothing."
  type = object({
    log_types         = optional(set(string), ["ES_APPLICATION_LOGS", "AUDIT_LOGS"])
    retention_in_days = optional(number, 365)
  })
  default  = {}
  nullable = false

  # X21: log type enum.
  validation {
    condition     = alltrue([for type in var.logging.log_types : contains(["INDEX_SLOW_LOGS", "SEARCH_SLOW_LOGS", "ES_APPLICATION_LOGS", "AUDIT_LOGS"], type)])
    error_message = "logging.log_types entries must be INDEX_SLOW_LOGS, SEARCH_SLOW_LOGS, ES_APPLICATION_LOGS or AUDIT_LOGS. Invalid: ${jsonencode([for type in var.logging.log_types : type if !contains(["INDEX_SLOW_LOGS", "SEARCH_SLOW_LOGS", "ES_APPLICATION_LOGS", "AUDIT_LOGS"], type)])}."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days must be one of 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653. Got ${var.logging.retention_in_days}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. thresholds overrides a default threshold by key. Alarm keys are listed in the README; an alarm whose feature is off is not created."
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
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got ${jsonencode(var.alarms.sns_topic_arn)}."
  }

  validation {
    condition     = alltrue([for key in setunion(var.alarms.disabled, keys(var.alarms.thresholds)) : contains(local.alarm_keys, key)])
    error_message = "alarms.disabled and alarms.thresholds keys must be alarm keys listed in the README (${join(", ", local.alarm_keys)}). Unknown: ${jsonencode([for key in setunion(var.alarms.disabled, keys(var.alarms.thresholds)) : key if !contains(local.alarm_keys, key)])}."
  }
}
