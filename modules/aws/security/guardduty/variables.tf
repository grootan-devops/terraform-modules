variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag. Letters, digits, hyphens and underscores."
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
  description = "Name part of the rendered name <application>-<environment>-<name>, used for the Name tag. Letters, digits, hyphens and underscores, at most 128 characters rendered."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 128
    error_message = "The rendered name has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 128. Shorten name."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the detector. At most 46."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed KMS key that encrypts the findings export (publishing destination kms_key_arn). Required. Create the key with security/kms at the root of your stack and pass its arn. Aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "findings_bucket_arn" {
  description = "ARN of the S3 bucket that receives findings exports, from storage/s3/standard. Required. The bucket policy statements from this module must be applied to it. The destination takes the bucket ARN only, so no prefix applies."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.findings_bucket_arn))
    error_message = "findings_bucket_arn is \"${var.findings_bucket_arn}\". Allowed: an S3 bucket ARN arn:<partition>:s3:::<bucket name>, with no object path."
  }
}

variable "finding_publishing_frequency" {
  description = "How often updated findings are exported. Default FIFTEEN_MINUTES."
  type        = string
  default     = "FIFTEEN_MINUTES"
  nullable    = false

  validation {
    condition     = contains(["FIFTEEN_MINUTES", "ONE_HOUR", "SIX_HOURS"], var.finding_publishing_frequency)
    error_message = "finding_publishing_frequency is \"${var.finding_publishing_frequency}\". Allowed values: FIFTEEN_MINUTES, ONE_HOUR, SIX_HOURS."
  }
}

variable "features" {
  description = "GuardDuty features keyed by name. status is ENABLED or DISABLED. additional_configuration is a map of option name to ENABLED or DISABLED and applies only to RUNTIME_MONITORING (EKS_ADDON_MANAGEMENT, ECS_FARGATE_AGENT_MANAGEMENT, EC2_AGENT_MANAGEMENT) and EKS_RUNTIME_MONITORING (EKS_ADDON_MANAGEMENT). Defaults enable S3 data events, EKS audit logs, EBS malware protection, RDS login events and Lambda network logs."
  type = map(object({
    status                   = optional(string, "ENABLED")
    additional_configuration = optional(map(string), {})
  }))
  default = {
    S3_DATA_EVENTS         = { status = "ENABLED" }
    EKS_AUDIT_LOGS         = { status = "ENABLED" }
    EBS_MALWARE_PROTECTION = { status = "ENABLED" }
    RDS_LOGIN_EVENTS       = { status = "ENABLED" }
    LAMBDA_NETWORK_LOGS    = { status = "ENABLED" }
  }
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.features) : contains(["S3_DATA_EVENTS", "EKS_AUDIT_LOGS", "EBS_MALWARE_PROTECTION", "RDS_LOGIN_EVENTS", "LAMBDA_NETWORK_LOGS", "EKS_RUNTIME_MONITORING", "RUNTIME_MONITORING"], name)])
    error_message = "features keys ${jsonencode([for name in keys(var.features) : name if !contains(["S3_DATA_EVENTS", "EKS_AUDIT_LOGS", "EBS_MALWARE_PROTECTION", "RDS_LOGIN_EVENTS", "LAMBDA_NETWORK_LOGS", "EKS_RUNTIME_MONITORING", "RUNTIME_MONITORING"], name)])} are not GuardDuty features. Allowed: S3_DATA_EVENTS, EKS_AUDIT_LOGS, EBS_MALWARE_PROTECTION, RDS_LOGIN_EVENTS, LAMBDA_NETWORK_LOGS, EKS_RUNTIME_MONITORING, RUNTIME_MONITORING."
  }

  validation {
    condition     = alltrue([for feature in values(var.features) : contains(["ENABLED", "DISABLED"], feature.status)])
    error_message = "features with an invalid status: ${jsonencode({ for name, feature in var.features : name => feature.status if !contains(["ENABLED", "DISABLED"], feature.status) })}. Allowed: ENABLED or DISABLED."
  }

  validation {
    condition     = alltrue([for name, feature in var.features : alltrue([for option in keys(feature.additional_configuration) : contains(lookup({ EKS_RUNTIME_MONITORING = ["EKS_ADDON_MANAGEMENT"], RUNTIME_MONITORING = ["EKS_ADDON_MANAGEMENT", "ECS_FARGATE_AGENT_MANAGEMENT", "EC2_AGENT_MANAGEMENT"] }, name, []), option)])])
    error_message = "features additional_configuration options are not allowed for their feature. Allowed: EKS_ADDON_MANAGEMENT on EKS_RUNTIME_MONITORING; EKS_ADDON_MANAGEMENT, ECS_FARGATE_AGENT_MANAGEMENT and EC2_AGENT_MANAGEMENT on RUNTIME_MONITORING; none elsewhere."
  }

  validation {
    condition     = alltrue([for feature in values(var.features) : alltrue([for value in values(feature.additional_configuration) : contains(["ENABLED", "DISABLED"], value)])])
    error_message = "features additional_configuration values must be ENABLED or DISABLED."
  }
}
