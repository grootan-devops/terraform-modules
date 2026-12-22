variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name>. Lowercase letters, digits and single hyphens, starting with a letter (MemoryDB name rules). Appears in public Certificate Transparency logs: no secrets or customer names."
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
    error_message = "environment is \"${var.environment}\". Allowed: dev, staging, prod."
  }
}

variable "name" {
  description = "Workload name. Second part of the rendered name and the default multi-Region name suffix. Same character rules as application; the rendered name must be 40 characters or fewer."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.name))
    error_message = "name is \"${var.name}\". Allowed: lowercase letters, digits and single hyphens, starting with a letter and not ending with a hyphen."
  }
}

variable "multi_region_cluster_name_suffix" {
  description = "Suffix of the multi-Region cluster name. AWS adds its own prefix, so the full name is opaque and only the suffix is set here. Null (default) uses the rendered name. Changing it replaces the multi-Region cluster; member clusters must be deleted first."
  type        = string
  default     = null

  validation {
    condition     = var.multi_region_cluster_name_suffix == null ? true : can(regex("^[a-z][a-z0-9-]{0,39}$", var.multi_region_cluster_name_suffix))
    error_message = "multi_region_cluster_name_suffix is \"${coalesce(var.multi_region_cluster_name_suffix, "null")}\". Allowed: 1 to 40 lowercase letters, digits and hyphens, starting with a letter."
  }
}

variable "cluster" {
  description = "Settings of the multi-Region cluster. node_type must be db.r7g.xlarge or larger (no data tiering); engine_version 7.3 or later (Valkey). node_type and engine_version are the multi-Region defaults AWS requires for member clusters, so member clusters must match them. num_shards sets the shard count of every member cluster. update_strategy: coordinated (default) or uncoordinated."
  type = object({
    node_type                         = string
    engine_version                    = optional(string, "7.3")
    num_shards                        = optional(number, 1)
    description                       = optional(string)
    multi_region_parameter_group_name = optional(string)
    update_strategy                   = optional(string, "coordinated")
  })
  nullable = false

  validation {
    condition     = can(regex("^db\\.r7g\\.(xlarge|2xlarge|4xlarge|8xlarge|12xlarge|16xlarge)$", var.cluster.node_type))
    error_message = "cluster.node_type is \"${var.cluster.node_type}\". Allowed: db.r7g.xlarge or larger (db.r7g.xlarge, 2xlarge, 4xlarge, 8xlarge, 12xlarge, 16xlarge). Multi-Region clusters do not support smaller or data-tiering (r6gd) node types."
  }

  validation {
    condition     = can(regex("^(7\\.[3-9]|[89]\\.[0-9]+)$", var.cluster.engine_version))
    error_message = "cluster.engine_version is \"${var.cluster.engine_version}\". Allowed: 7.3 or later (Valkey)."
  }

  validation {
    condition     = var.cluster.num_shards >= 1 && floor(var.cluster.num_shards) == var.cluster.num_shards
    error_message = "cluster.num_shards is ${var.cluster.num_shards}. Allowed: a whole number of 1 or more."
  }

  validation {
    condition     = contains(["coordinated", "uncoordinated"], var.cluster.update_strategy)
    error_message = "cluster.update_strategy is \"${var.cluster.update_strategy}\". Allowed: coordinated, uncoordinated."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed, symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT) KMS key in the primary Region. Required. The primary-Region member cluster (database/memorydb) uses this key at rest. ARN form only; aliases and AWS managed keys are not accepted. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f-]{36})$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key-id or mrk-id>). Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "replica_kms_key_arn" {
  description = "ARN of the customer managed, symmetric KMS key in the replica Region. Required. The replica-Region member cluster uses this key at rest. Same rules as kms_key_arn. A multi-Region key (mrk-) is accepted, but the key must still exist in the replica Region."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f-]{36})$", var.replica_kms_key_arn))
    error_message = "replica_kms_key_arn is \"${var.replica_kms_key_arn}\". Allowed: a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key-id or mrk-id>). Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "tags" {
  description = "Caller tags, merged before the governance tags (Application, Environment, Name, ManagedBy), which win on collision. Organization tags come from the provider default_tags."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags holds ${length(var.tags)} entries. Allowed: 46 or fewer, leaving headroom for the stack's default_tags (AWS allows 50 per resource)."
  }
}
