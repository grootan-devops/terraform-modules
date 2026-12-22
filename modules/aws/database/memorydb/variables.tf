variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag. Lowercase letters, digits and single hyphens, starting with a letter (MemoryDB name rules). The cluster name appears in public Certificate Transparency logs: no secrets or customer names."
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
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>. Lowercase letters, digits and single hyphens, starting with a letter. The cluster name is the rendered name, hash-truncated to 40 characters when longer. The name appears in public Certificate Transparency logs: no secrets or customer names."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.name))
    error_message = "name is \"${var.name}\". Allowed: lowercase letters, digits and single hyphens, starting with a letter and not ending with a hyphen (^[a-z][a-z0-9]*(-[a-z0-9]+)*$)."
  }

  # Alarm names are <rendered>-<alarm key> (key up to 39 characters, limit 255).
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
  description = "ARN of the customer managed, symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT) KMS key that encrypts the cluster at rest and, through the cluster, its snapshots. Required. ARN form only: the provider's kms_key_arn argument rejects a key ID, and aliases and AWS managed keys are not accepted. The key must be in the caller's account, partition and Region. Changing the key replaces the cluster. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f-]{36})$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key-id or mrk-id>). Key IDs, aliases and AWS managed keys are not accepted."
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

variable "cluster" {
  description = "Node type and engine version. node_type is db.<family>.<size> from the AWS supported node types: t4g (small, medium), r7g and r6g (large to 16xlarge), r6gd (xlarge to 8xlarge; turns on data tiering, which is ForceNew). engine_version is 7.2 or 7.3 (Valkey; parameter group family memorydb_valkey7). AWS does not support downgrades."
  type = object({
    node_type      = optional(string, "db.t4g.small")
    engine_version = optional(string, "7.3")
  })
  default  = {}
  nullable = false

  validation {
    condition     = can(regex("^db\\.(r7g|r6g|r6gd|t4g)\\.[0-9a-z]+$", var.cluster.node_type)) && contains(lookup(local.node_type_sizes, try(split(".", var.cluster.node_type)[1], ""), []), try(split(".", var.cluster.node_type)[2], ""))
    error_message = "cluster.node_type is \"${var.cluster.node_type}\". Allowed: ${join(", ", flatten([for family, sizes in local.node_type_sizes : [for size in sizes : "db.${family}.${size}"]]))}."
  }

  validation {
    condition     = contains(["7.2", "7.3"], var.cluster.engine_version)
    error_message = "cluster.engine_version is \"${var.cluster.engine_version}\". Allowed values: 7.2, 7.3 (Valkey)."
  }
}

variable "topology" {
  description = "Cluster layout. MemoryDB is always cluster mode: shards shards (at least 1) of 1 primary plus replicas_per_shard replicas (0 to 5). The endpoint is the cluster configuration endpoint."
  type = object({
    shards             = optional(number, 1)
    replicas_per_shard = optional(number, 1)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.topology.shards >= 1 && floor(var.topology.shards) == var.topology.shards
    error_message = "topology.shards is ${var.topology.shards}. Allowed: a whole number of at least 1."
  }

  validation {
    condition     = var.topology.replicas_per_shard >= 0 && var.topology.replicas_per_shard <= 5 && floor(var.topology.replicas_per_shard) == var.topology.replicas_per_shard
    error_message = "topology.replicas_per_shard is ${var.topology.replicas_per_shard}. Allowed: a whole number from 0 to 5."
  }
}

variable "ha" {
  description = "High availability. MemoryDB has no Multi-AZ switch: AWS turns Multi-AZ on when each shard has more than one node. multi_az = true (default) therefore needs topology.replicas_per_shard >= 1 and subnets in at least two Availability Zones. false allows zero replicas (a failed primary stops writes until it is replaced)."
  type = object({
    multi_az = optional(bool, true)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.ha.multi_az || var.topology.replicas_per_shard >= 1
    error_message = "ha.multi_az = true needs topology.replicas_per_shard >= 1 (each shard needs more than one node). Got replicas_per_shard = ${var.topology.replicas_per_shard}. Set a replica or ha.multi_az = false."
  }
}

variable "access" {
  description = "Access control, required. Set exactly one mode. acl_name attaches an existing ACL (never open-access); the module then creates no ACL or user. Otherwise the module creates one ACL holding the users it creates from users (map of key to { access_string }) plus existing_user_names (users created elsewhere, for example password users whose secret the caller owns). Module users authenticate with IAM only (clients sign a token with memorydb:Connect, see connect_policy_json); their name is <rendered>-<key>, hash-truncated to 40 characters when longer, and must not match an existing_user_names entry. access_string defaults to read-only (on ~* -@all +@read); write access is an explicit opt-in. At most 100 users per ACL."
  type = object({
    acl_name = optional(string)
    users = optional(map(object({
      access_string = optional(string, "on ~* -@all +@read")
    })), {})
    existing_user_names = optional(set(string), [])
  })
  nullable = false

  validation {
    condition     = (var.access.acl_name != null) != (length(var.access.users) + length(var.access.existing_user_names) > 0)
    error_message = "access must set exactly one mode: acl_name, or at least one entry in users or existing_user_names. Got acl_name = ${var.access.acl_name == null ? "null" : "\"${var.access.acl_name}\""}, ${length(var.access.users)} user(s) and ${length(var.access.existing_user_names)} existing user name(s)."
  }

  validation {
    condition     = length(var.access.users) + length(var.access.existing_user_names) <= 100
    error_message = "access.users plus access.existing_user_names hold ${length(var.access.users) + length(var.access.existing_user_names)} users. Allowed: at most 100 (users per ACL, AWS quota)."
  }

  validation {
    condition     = alltrue([for key in keys(var.access.users) : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) <= 40 && key != "default"])
    error_message = "access.users keys ${jsonencode([for key in keys(var.access.users) : key if !(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) <= 40 && key != "default")])} are invalid. Allowed: lowercase letters, digits and single hyphens, starting with a letter, at most 40 characters, not default."
  }

  validation {
    condition     = alltrue([for user_name in var.access.existing_user_names : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", user_name)) && length(user_name) <= 40 && user_name != "default"])
    error_message = "access.existing_user_names entries ${jsonencode([for user_name in var.access.existing_user_names : user_name if !(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", user_name)) && length(user_name) <= 40 && user_name != "default")])} are invalid. Allowed: lowercase letters, digits and single hyphens, starting with a letter, 1 to 40 characters, not default (the default user belongs to the open-access ACL only)."
  }

  # The ACL takes the union of both lists, so a match would silently merge two users into one name.
  # Same expression as local.user_names, repeated inline: a validation on access cannot read a local
  # built from access (dependency cycle).
  validation {
    condition = length(setintersection(toset([
      for key in keys(var.access.users) : (
        length("${var.application}-${var.environment}-${var.name}-${key}") > 40
        ? "${replace(substr("${var.application}-${var.environment}-${var.name}-${key}", 0, 34), "/-+$/", "")}-${substr(md5("${var.application}-${var.environment}-${var.name}-${key}"), 0, 5)}"
        : "${var.application}-${var.environment}-${var.name}-${key}"
      )
    ]), var.access.existing_user_names)) == 0
    error_message = "access.existing_user_names ${jsonencode(setintersection(toset([for key in keys(var.access.users) : (length("${var.application}-${var.environment}-${var.name}-${key}") > 40 ? "${replace(substr("${var.application}-${var.environment}-${var.name}-${key}", 0, 34), "/-+$/", "")}-${substr(md5("${var.application}-${var.environment}-${var.name}-${key}"), 0, 5)}" : "${var.application}-${var.environment}-${var.name}-${key}")]), var.access.existing_user_names))} match names the module gives its own users (<application>-<environment>-<name>-<key>, hash-truncated to 40 characters when longer). Allowed: existing user names that differ from every module user name; rename the access.users key or drop the existing name."
  }

  validation {
    condition = alltrue([
      for user in values(var.access.users) :
      can(regex("(^|\\s)on(\\s|$)", user.access_string)) && !can(regex("(^|\\s)(off|reset)(\\s|$)", user.access_string))
    ])
    error_message = "access.users[*].access_string is invalid for ${jsonencode([for key, user in var.access.users : key if !(can(regex("(^|\\s)on(\\s|$)", user.access_string)) && !can(regex("(^|\\s)(off|reset)(\\s|$)", user.access_string)))])}. Allowed: a string with the word on and without the words off and reset (for example \"on ~* -@all +@read\"). Without on, or with off, the user cannot connect; MemoryDB rejects reset."
  }

  validation {
    condition     = var.access.acl_name == null ? true : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.access.acl_name)) && length(var.access.acl_name) <= 40 && var.access.acl_name != "open-access"
    error_message = "access.acl_name is \"${coalesce(var.access.acl_name, "null")}\". Allowed: null or 1 to 40 lowercase letters, digits and single hyphens, starting with a letter, not open-access (it gives the default user every command without a password)."
  }
}

variable "parameters" {
  description = "Engine parameters for the module-owned parameter group (family memorydb_valkey7), map of name to value. A search-enabled change takes effect only on a new cluster."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key, value in var.parameters : length(trimspace(key)) > 0 && length(trimspace(value)) > 0])
    error_message = "parameters keys and values must be non-empty. Empty entries: ${jsonencode([for key, value in var.parameters : key if !(length(trimspace(key)) > 0 && length(trimspace(value)) > 0)])}."
  }
}

variable "backup" {
  description = "Native MemoryDB snapshots (AWS Backup does not support MemoryDB). retention_days (1 to 35, default 7) keeps daily automatic snapshots; window (hh24:mi-hh24:mi UTC, at least 60 minutes, null lets AWS choose) sets when they start. final_snapshot (default true) takes a snapshot on destroy named final_snapshot_name or <cluster name>-final; an existing snapshot with that name blocks the destroy. restore_snapshot_name creates the cluster from a named snapshot (changing it replaces the cluster)."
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
    error_message = "backup.retention_days is ${var.backup.retention_days}. Allowed: a whole number from 1 to 35 (0 turns automatic snapshots off and is not offered)."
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
      for snapshot in [var.backup.final_snapshot_name, var.backup.restore_snapshot_name] : snapshot == null ? true : can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", snapshot)) && length(snapshot) <= 255
    ])
    error_message = "backup.final_snapshot_name and backup.restore_snapshot_name must be null or 1 to 255 lowercase letters, digits and single hyphens, not starting or ending with a hyphen. Got final_snapshot_name = ${jsonencode(var.backup.final_snapshot_name)}, restore_snapshot_name = ${jsonencode(var.backup.restore_snapshot_name)}."
  }

  validation {
    condition     = var.backup.final_snapshot_name == null || var.backup.restore_snapshot_name == null ? true : var.backup.final_snapshot_name != var.backup.restore_snapshot_name
    error_message = "backup.final_snapshot_name must differ from backup.restore_snapshot_name (both are \"${coalesce(var.backup.final_snapshot_name, "null")}\"); a destroy would collide with the snapshot the cluster was restored from."
  }

  validation {
    condition     = var.backup.final_snapshot || var.backup.final_snapshot_name == null
    error_message = "backup.final_snapshot_name is set but backup.final_snapshot = false, so the name would be ignored. Set final_snapshot = true or remove final_snapshot_name."
  }
}

variable "maintenance" {
  description = "Maintenance settings. window is ddd:hh24:mi-ddd:hh24:mi in UTC (for example sun:05:00-sun:06:00), at least 60 minutes; null lets AWS choose. auto_minor_version_upgrade defaults to true; changing it replaces the cluster (ForceNew). AWS applies patch upgrades regardless."
  type = object({
    window                     = optional(string)
    auto_minor_version_upgrade = optional(bool, true)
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

variable "multi_region" {
  description = "Membership of an existing MemoryDB multi-Region cluster. cluster_name is the multi_region_cluster_name of an aws_memorydb_multi_region_cluster created elsewhere (the module never creates one); null (default) makes a regional cluster. Joining needs cluster.node_type db.r7g.xlarge or larger and engine_version 7.3 (no data tiering). Changing it replaces the cluster."
  type = object({
    cluster_name = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.multi_region.cluster_name == null ? true : can(regex("^[a-z][a-z0-9-]{0,254}$", var.multi_region.cluster_name))
    error_message = "multi_region.cluster_name is \"${coalesce(var.multi_region.cluster_name, "null")}\". Allowed: null or 1 to 255 lowercase letters, digits and hyphens, starting with a letter (^[a-z][a-z0-9-]{0,254}$)."
  }

  validation {
    condition     = var.multi_region.cluster_name == null ? true : startswith(var.cluster.node_type, "db.r7g.") && var.cluster.node_type != "db.r7g.large"
    error_message = "multi_region.cluster_name is set with cluster.node_type \"${var.cluster.node_type}\". Allowed: db.r7g.xlarge or larger (db.r7g.xlarge, 2xlarge, 4xlarge, 8xlarge, 12xlarge, 16xlarge). Multi-Region supports R7g nodes of size XL and above, and no data tiering (r6gd)."
  }

  validation {
    condition     = var.multi_region.cluster_name == null ? true : var.cluster.engine_version == "7.3"
    error_message = "multi_region.cluster_name is set with cluster.engine_version \"${var.cluster.engine_version}\". Allowed: 7.3 (Multi-Region needs Valkey 7.3 or later)."
  }
}

variable "notification_topic_arn" {
  description = "SNS standard topic for MemoryDB events, null (default) for none. The topic must be in the cluster's account (Region and partition are checked too) and must NOT be encrypted: AWS says not to use an encrypted topic, so integration/sns topics (always encrypted) do not work here. Prefer EventBridge routing of MemoryDB events to an encrypted topic."
  type        = string
  default     = null

  validation {
    condition     = var.notification_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.notification_topic_arn))
    error_message = "notification_topic_arn is \"${coalesce(var.notification_topic_arn, "null")}\". Allowed: null or an SNS standard topic ARN (arn:<partition>:sns:<region>:<account>:<topic>; FIFO topics are not accepted)."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them: one alarm per kind and node (key <kind>_<shard>_<node>, for example cpu_utilization_0001_001). disabled skips a whole kind or a single alarm key; thresholds overrides the threshold of a whole kind or of a single alarm key (a key wins over its kind), and is required to turn on evictions and curr_connections. A threshold key must belong to a kind that applies to the topology (replication_lag needs replicas_per_shard >= 1). topology must be known at plan when create is true. Kinds: cpu_utilization, engine_cpu_utilization, database_memory_usage, freeable_memory, evictions, curr_connections, replication_lag, max_replication_throughput, primary_link_health, authentication_failures, key_authorization_failures, command_authorization_failures. No multi-Region replication lag alarm: AWS emits that metric per shard and Region pair, not per node. sns_topic_arn receives alarm and OK notifications."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for entry in keys(var.alarms.thresholds) : contains(keys(local.alarm_kinds), entry) || contains(local.alarm_keys_available, entry)])
    error_message = "alarms.thresholds holds unknown kinds or keys: ${jsonencode([for entry in keys(var.alarms.thresholds) : entry if !contains(keys(local.alarm_kinds), entry) && !contains(local.alarm_keys_available, entry)])}. Allowed: a kind (${join(", ", keys(local.alarm_kinds))}) or an alarm key <kind>_<shard>_<node> of the configured topology whose kind applies to it (for example cpu_utilization_0001_001; replication_lag keys need replicas_per_shard >= 1)."
  }

  validation {
    condition     = alltrue([for entry in var.alarms.disabled : contains(keys(local.alarm_kinds), entry) || contains(keys(local.alarm_key_nodes), entry)])
    error_message = "alarms.disabled holds unknown kinds or keys: ${jsonencode([for entry in var.alarms.disabled : entry if !contains(keys(local.alarm_kinds), entry) && !contains(keys(local.alarm_key_nodes), entry)])}. Allowed: a kind (${join(", ", keys(local.alarm_kinds))}) or an alarm key <kind>_<shard>_<node> of the configured topology (for example cpu_utilization_0001_001)."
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
