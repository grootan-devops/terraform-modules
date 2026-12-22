variable "application" {
  description = "Application name. Used in the governance tags only: Security Lake accepts no name. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, hyphens or underscores."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; it is used in the governance tags."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed KMS key that encrypts the Security Lake S3 data (configuration.encryption_configuration.kms_key_id). Required. Create the key with security/kms at the root of your stack and pass its arn. Aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "meta_store_manager_role_arn" {
  description = "ARN of the IAM role Security Lake uses to manage the metastore (Glue and Lake Formation). Required. The caller creates it, for example with security/iam-role; it must trust securitylake.amazonaws.com. The module creates no role."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.meta_store_manager_role_arn))
    error_message = "meta_store_manager_role_arn is \"${var.meta_store_manager_role_arn}\". Allowed: an IAM role ARN arn:<partition>:iam::<12-digit account>:role/<name>."
  }
}

variable "expiration_days" {
  description = "Days after which Security Lake expires data in the S3 bucket. Null (default) adds no lifecycle rule. Whole number, at least 1."
  type        = number
  default     = null

  validation {
    condition     = var.expiration_days == null ? true : (var.expiration_days >= 1 && floor(var.expiration_days) == var.expiration_days)
    error_message = "expiration_days is ${coalesce(var.expiration_days, 0)}. Allowed: null, or a whole number of days from 1."
  }
}

variable "log_sources" {
  description = "AWS log sources to enable, keyed by source name. Keys: ROUTE53, VPC_FLOW, SH_FINDINGS, CLOUD_TRAIL, LAMBDA_EXECUTION, S3_DATA, WAF, EKS_AUDIT. Each value: regions (non-empty set), optional accounts (set, empty means all accounts in the organization) and optional source_version."
  type = map(object({
    regions        = set(string)
    accounts       = optional(set(string))
    source_version = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.log_sources) : contains(["ROUTE53", "VPC_FLOW", "SH_FINDINGS", "CLOUD_TRAIL", "LAMBDA_EXECUTION", "S3_DATA", "WAF", "EKS_AUDIT"], name)])
    error_message = "log_sources keys ${jsonencode([for name in keys(var.log_sources) : name if !contains(["ROUTE53", "VPC_FLOW", "SH_FINDINGS", "CLOUD_TRAIL", "LAMBDA_EXECUTION", "S3_DATA", "WAF", "EKS_AUDIT"], name)])} are not AWS log source names. Allowed: ROUTE53, VPC_FLOW, SH_FINDINGS, CLOUD_TRAIL, LAMBDA_EXECUTION, S3_DATA, WAF, EKS_AUDIT."
  }

  validation {
    condition     = alltrue([for source in values(var.log_sources) : length(source.regions) > 0])
    error_message = "Every log_sources entry needs at least one region in regions."
  }
}

variable "subscribers" {
  description = "Data-access subscribers, keyed by subscriber name. Each value: account_id (12 digits, the subscriber's AWS account), external_id (2 to 1224 characters, shared with the subscriber), sources (set of keys of log_sources; checked by a precondition on the subscriber), access_type (S3 or LAKEFORMATION, default S3) and optional description."
  type = map(object({
    account_id  = string
    external_id = string
    sources     = set(string)
    access_type = optional(string, "S3")
    description = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for sub in values(var.subscribers) : can(regex("^[0-9]{12}$", sub.account_id))])
    error_message = "Every subscribers account_id must be a 12-digit AWS account ID."
  }

  validation {
    condition     = alltrue([for sub in values(var.subscribers) : length(sub.external_id) >= 2 && length(sub.external_id) <= 1224])
    error_message = "Every subscribers external_id must be 2 to 1224 characters."
  }

  validation {
    condition     = alltrue([for sub in values(var.subscribers) : contains(["S3", "LAKEFORMATION"], sub.access_type)])
    error_message = "subscribers access_type must be S3 or LAKEFORMATION."
  }

  validation {
    condition     = alltrue([for sub in values(var.subscribers) : length(sub.sources) > 0])
    error_message = "Every subscriber needs at least one source in sources."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags. At most 46. Provider default_tags count against the same 50-tag AWS limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}
