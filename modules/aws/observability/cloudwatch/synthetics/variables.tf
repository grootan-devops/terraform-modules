variable "application" {
  description = "Application label, part of the canary name and the Application tag. Lowercase letters, digits, hyphens and underscores only (canary name rules). Non-empty."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9_-]+$", var.application))
    error_message = "application must be lowercase letters, digits, hyphens or underscores (canary name rules). Got \"${var.application}\"."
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
  description = "Component name, part of the canary name. Lowercase letters, digits, hyphens and underscores only. The canary name is the rendered name lowercased; above 21 characters it is truncated to 16 characters, -, and a 4-character MD5 hash."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9_-]+$", var.name))
    error_message = "name must be lowercase letters, digits, hyphens or underscores (canary name rules). Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Additional tags. At most 46 entries. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries. Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case."
  }
}

variable "kms_key_arn" {
  description = "ARN (or key ID) of the customer managed KMS key that encrypts the canary artifacts (SSE-KMS). Required. Create the key with security/kms at the root of your stack and pass its arn. The execution role is granted decrypt and data-key actions on this key; the key policy must also allow the role (see README)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "artifact_s3_location" {
  description = "S3 location for canary artifacts, as s3://bucket or s3://bucket/prefix. The bucket is caller-owned and never created here. The execution role gets put and read access under this prefix only."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^s3://[a-z0-9][a-z0-9.-]{1,61}[a-z0-9](/[^ ]*)?$", var.artifact_s3_location))
    error_message = "artifact_s3_location must be s3://bucket or s3://bucket/prefix. Got \"${var.artifact_s3_location}\"."
  }
}

variable "code" {
  description = "Canary script source in S3: s3_bucket and s3_key (a zip file), optional s3_version, and handler (for example index.handler). The execution role gets read access to this object only."
  type = object({
    s3_bucket  = string
    s3_key     = string
    s3_version = optional(string, null)
    handler    = string
  })
  nullable = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.code.s3_bucket))
    error_message = "code.s3_bucket must be a valid S3 bucket name."
  }

  validation {
    condition     = length(var.code.s3_key) > 0 && endswith(lower(var.code.s3_key), ".zip")
    error_message = "code.s3_key must name a .zip object."
  }

  validation {
    condition     = length(var.code.handler) > 0
    error_message = "code.handler must not be empty."
  }
}

variable "runtime_version" {
  description = "Synthetics runtime, for example syn-nodejs-puppeteer-9.1 or syn-python-selenium-4.0. Must start with syn-."
  type        = string
  default     = "syn-nodejs-puppeteer-9.1"
  nullable    = false

  validation {
    condition     = can(regex("^syn-[a-z0-9-]+-[0-9]+(\\.[0-9]+)*$", var.runtime_version))
    error_message = "runtime_version must be a Synthetics runtime such as syn-nodejs-puppeteer-9.1. Got \"${var.runtime_version}\"."
  }
}

variable "schedule_expression" {
  description = "Run schedule: rate(...) or cron(...) expression."
  type        = string
  default     = "rate(1 hour)"
  nullable    = false

  validation {
    condition     = can(regex("^(rate|cron)\\(.+\\)$", var.schedule_expression))
    error_message = "schedule_expression must be a rate(...) or cron(...) expression. Got \"${var.schedule_expression}\"."
  }
}

variable "memory_in_mb" {
  description = "Canary memory in MB: 960 to 3008, in 64 MB steps."
  type        = number
  default     = 960
  nullable    = false

  validation {
    condition     = var.memory_in_mb >= 960 && var.memory_in_mb <= 3008 && var.memory_in_mb % 64 == 0
    error_message = "memory_in_mb must be 960 to 3008 in 64 MB steps. Got ${var.memory_in_mb}."
  }
}

variable "timeout_in_seconds" {
  description = "Maximum run time of one canary run, in seconds. 1 to 900."
  type        = number
  default     = 300
  nullable    = false

  validation {
    condition     = var.timeout_in_seconds >= 1 && var.timeout_in_seconds <= 900
    error_message = "timeout_in_seconds must be between 1 and 900. Got ${var.timeout_in_seconds}."
  }
}

variable "active_tracing" {
  description = "Enable X-Ray active tracing. When true the execution role gets the X-Ray write actions."
  type        = bool
  default     = false
  nullable    = false
}

variable "environment_variables" {
  description = "Environment variables for the canary script. Visible in the console and API; do not put secrets here (standard 06)."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "success_retention_days" {
  description = "Days to keep successful run artifacts, 1 to 455."
  type        = number
  default     = 31
  nullable    = false

  validation {
    condition     = var.success_retention_days >= 1 && var.success_retention_days <= 455
    error_message = "success_retention_days must be between 1 and 455. Got ${var.success_retention_days}."
  }
}

variable "failure_retention_days" {
  description = "Days to keep failed run artifacts, 1 to 455."
  type        = number
  default     = 31
  nullable    = false

  validation {
    condition     = var.failure_retention_days >= 1 && var.failure_retention_days <= 455
    error_message = "failure_retention_days must be between 1 and 455. Got ${var.failure_retention_days}."
  }
}

variable "start_canary" {
  description = "Start the canary on apply. false leaves it stopped."
  type        = bool
  default     = true
  nullable    = false
}
