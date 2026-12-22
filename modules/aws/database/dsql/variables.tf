variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> (the cluster Name tag) and the Application tag. Characters allowed in a tag value: A-Z a-z 0-9, space and _ . : / = + @ -."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9 _.:/=+@-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more characters from A-Z a-z 0-9, space and _ . : / = + @ - (tag value characters)."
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
  description = "Cluster name part. Last part of the rendered name <application>-<environment>-<name>, which is the cluster's Name tag (Aurora DSQL clusters have no name argument; AWS assigns a 26-character identifier). Characters allowed in a tag value. The rendered name must be at most 256 characters (tag value limit; no truncation)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9 _.:/=+@-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more characters from A-Z a-z 0-9, space and _ . : / = + @ - (tag value characters)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 256
    error_message = "The rendered name \"<application>-<environment>-<name>\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 256 (the Name tag value limit; the module does not truncate)."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource. At most 46 distinct keys counting the 4 governance tags; keys must not start with aws:. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} distinct keys with the 4 governance tags. Allowed: at most 46 (AWS allows 50 tags per resource; leave room for the stack's default_tags)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed symmetric KMS key (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT, enabled) in the caller's account that encrypts the cluster. Required. The module passes the key ARN read back by the inline key check to the cluster; the AWS owned key is never used. Create the key with security/kms at the root of your stack and pass its arn. Its key policy must hold the statements in the README section Caller key policy statements."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN arn:<partition>:kms:<region>:<account>:key/<key-id> (or key/mrk-<id>) or a key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN (20 to 2,048 characters) set as the permissions boundary of the AWS Backup service role that storage/backup creates when backup.create = true. The module creates no other role. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn)) && length(var.permissions_boundary_arn) >= 20 && length(var.permissions_boundary_arn) <= 2048
    error_message = "permissions_boundary_arn is \"${coalesce(var.permissions_boundary_arn, "null")}\". Allowed: null or an IAM policy ARN arn:<partition>:iam::<aws or account>:policy/<path><name>, 20 to 2,048 characters."
  }
}

variable "cluster" {
  description = "Cluster settings. deletion_protection_enabled (default true) blocks DeleteCluster. force_destroy (default false) lets terraform destroy turn deletion protection off first and delete the cluster; leave it false outside disposable stacks."
  type = object({
    deletion_protection_enabled = optional(bool, true)
    force_destroy               = optional(bool, false)
  })
  default  = {}
  nullable = false
}

variable "multi_region" {
  description = "Multi-Region cluster, off by default (null). witness_region: the witness Region (Region pattern, not the current Region; changing it replaces the cluster). peer_cluster_arns: at most one peer cluster ARN in a third Region (two peers plus a witness); default [] creates the cluster in PENDING_SETUP without peering. Peering runs only while the cluster is PENDING_SETUP; see the README section Multi-Region peering procedure."
  type = object({
    witness_region    = string
    peer_cluster_arns = optional(set(string), [])
  })
  default = null

  validation {
    condition     = var.multi_region == null ? true : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]{1,2}$", var.multi_region.witness_region))
    error_message = "multi_region.witness_region is \"${try(var.multi_region.witness_region, "null")}\". Allowed: an AWS Region name matching ^[a-z]{2}(-[a-z]+)+-[0-9]{1,2}$, for example us-west-2."
  }

  validation {
    condition     = var.multi_region == null ? true : alltrue([for arn in var.multi_region.peer_cluster_arns : can(regex("^arn:aws[a-z-]*:dsql:[a-z]{2}(-[a-z]+)+-[0-9]{1,2}:[0-9]{12}:cluster/[a-z0-9]{26}$", arn))])
    error_message = "multi_region.peer_cluster_arns has invalid entries ${jsonencode(try([for arn in var.multi_region.peer_cluster_arns : arn if !can(regex("^arn:aws[a-z-]*:dsql:[a-z]{2}(-[a-z]+)+-[0-9]{1,2}:[0-9]{12}:cluster/[a-z0-9]{26}$", arn))], []))}. Allowed: Aurora DSQL cluster ARNs arn:<partition>:dsql:<region>:<12-digit account>:cluster/<26-character identifier of a-z 0-9>."
  }

  validation {
    condition     = var.multi_region == null ? true : length(var.multi_region.peer_cluster_arns) <= 1
    error_message = "multi_region.peer_cluster_arns has ${try(length(var.multi_region.peer_cluster_arns), 0)} entries. Allowed: 0 or 1 (a multi-Region cluster is two peered clusters plus a witness Region; three-Region peer sets are not supported by this module)."
  }
}

variable "access" {
  description = "Connection control through the cluster resource policy. public_endpoint_allowed (default false): when false the module attaches a policy that denies dsql:DbConnect and dsql:DbConnectAdmin to requests that do not come through a VPC endpoint; true attaches no policy (public opt-in). allowed_vpc_ids (default []): when set, the deny applies to every request whose aws:SourceVpc is not in the list. IAM authentication stays the only way to connect in every case."
  type = object({
    public_endpoint_allowed = optional(bool, false)
    allowed_vpc_ids         = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for id in var.access.allowed_vpc_ids : can(regex("^vpc-[0-9a-f]{8,17}$", id))])
    error_message = "access.allowed_vpc_ids has invalid entries ${jsonencode([for id in var.access.allowed_vpc_ids : id if !can(regex("^vpc-[0-9a-f]{8,17}$", id))])}. Allowed: VPC IDs matching ^vpc-[0-9a-f]{8,17}$."
  }

  validation {
    condition     = !(var.access.public_endpoint_allowed && length(var.access.allowed_vpc_ids) > 0)
    error_message = "access has public_endpoint_allowed = true and allowed_vpc_ids ${jsonencode(var.access.allowed_vpc_ids)}. Allowed: public_endpoint_allowed = true with allowed_vpc_ids = [] (no policy), or public_endpoint_allowed = false with any allowed_vpc_ids (deny outside the VPCs)."
  }
}

variable "backup" {
  description = "AWS Backup of the cluster through storage/backup (off by default; set create = true for a backed-up cluster; standard 03 section 3.2). vault = \"create\" (default) creates a vault <application>-<environment>-<name> encrypted with kms_key_arn; \"existing\" uses vault_arn (same account and Region, already encrypted with kms_key_arn). One daily rule (schedule cron(0 5 ? * * *) UTC) keeps recovery points retention_days (35). The plan selects this cluster by ARN. copy_to_vault_arn copies each recovery point to another vault (off by default; for a multi-Region cluster point it at a vault in the peer Region). With create = true, application and name must use only letters, digits, _ and - (AWS Backup vault and plan names). Native point-in-time recovery is not available in provider 6.75.0, so with the default create = false the cluster has no recovery point; leave it false only for disposable clusters."
  type = object({
    create            = optional(bool, false)
    vault             = optional(string, "create")
    vault_arn         = optional(string)
    retention_days    = optional(number, 35)
    schedule          = optional(string, "cron(0 5 ? * * *)")
    copy_to_vault_arn = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["create", "existing"], var.backup.vault) && (var.backup.vault == "existing" ? var.backup.vault_arn != null : var.backup.vault_arn == null)
    error_message = "backup.vault is ${jsonencode(var.backup.vault)} with vault_arn ${jsonencode(var.backup.vault_arn)}. Allowed: vault = \"create\" with no vault_arn, or vault = \"existing\" with the vault_arn of an existing vault."
  }

  validation {
    condition     = var.backup.retention_days >= 1 && floor(var.backup.retention_days) == var.backup.retention_days
    error_message = "backup.retention_days is ${var.backup.retention_days}. Allowed: a whole number of days >= 1."
  }

  validation {
    condition     = can(regex("^cron\\(.+\\)$", var.backup.schedule))
    error_message = "backup.schedule is ${jsonencode(var.backup.schedule)}. Allowed: a cron(...) expression, for example cron(0 5 ? * * *)."
  }

  validation {
    condition     = alltrue([for arn in compact([var.backup.vault_arn, var.backup.copy_to_vault_arn]) : can(regex("^arn:aws[a-z-]*:backup:[a-z0-9-]+:[0-9]{12}:backup-vault:[A-Za-z0-9_-]{2,50}$", arn))])
    error_message = "backup has vault_arn ${jsonencode(var.backup.vault_arn)} and copy_to_vault_arn ${jsonencode(var.backup.copy_to_vault_arn)}. Allowed: null or a Backup vault ARN (arn:<partition>:backup:<region>:<account>:backup-vault:<name>)."
  }

  # storage/backup names the vault and the plan <application>-<environment>-<name> and accepts only
  # [A-Za-z0-9_-]; this module allows any tag value character, so check it here with a clear message.
  validation {
    condition     = !var.backup.create || (can(regex("^[A-Za-z0-9_-]+$", var.application)) && can(regex("^[A-Za-z0-9_-]+$", var.name)))
    error_message = "backup.create is true with application \"${var.application}\" and name \"${var.name}\". Allowed with backup.create = true: application and name of letters, digits, _ and - only (they name the AWS Backup vault and plan); or set backup.create = false."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys; thresholds overrides a default threshold by key. Keys: occ_conflicts, query_timeouts, total_dpu, connection_count."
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
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN arn:<partition>:sns:<region>:<account>:<topic>."
  }

  validation {
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), keys(local.alarm_defaults))) == 0
    error_message = "alarms.thresholds and alarms.disabled name unknown keys ${jsonencode(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), keys(local.alarm_defaults)))}. Allowed keys: ${join(", ", sort(keys(local.alarm_defaults)))}."
  }
}
