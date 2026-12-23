variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name>, used in classification job names and the Application tag. Letters, digits, hyphens and underscores."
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
  description = "Name part of the rendered name. Letters, digits, hyphens and underscores. Each job is named <application>-<environment>-<name>-<job key>, which must be at most 500 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on classification jobs. At most 46."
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
  description = "ARN or key ID of the customer managed KMS key that encrypts the classification findings export (s3_destination kms_key_arn). Required. Create the key with security/kms at the root of your stack and pass its arn. Aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "findings_bucket_arn" {
  description = "ARN of the S3 bucket that receives classification findings, from storage/s3/standard. Required. The module derives the bucket name from it. Apply this module's bucket_policy_statements to the bucket."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.findings_bucket_arn))
    error_message = "findings_bucket_arn is \"${var.findings_bucket_arn}\". Allowed: an S3 bucket ARN arn:<partition>:s3:::<bucket name>, with no object path."
  }
}

variable "findings_key_prefix" {
  description = "Key prefix in the findings bucket for classification findings. No leading or trailing slash. Default macie-findings."
  type        = string
  default     = "macie-findings"
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9!_.*'()-][A-Za-z0-9!_.*'()/-]*[A-Za-z0-9!_.*'()-]$|^[A-Za-z0-9!_.*'()-]$", var.findings_key_prefix))
    error_message = "findings_key_prefix \"${var.findings_key_prefix}\" is invalid. Allowed: letters, digits and !_.*'() with inner slashes, and no leading or trailing slash."
  }
}

variable "finding_publishing_frequency" {
  description = "How often policy findings are published. Default FIFTEEN_MINUTES."
  type        = string
  default     = "FIFTEEN_MINUTES"
  nullable    = false

  validation {
    condition     = contains(["FIFTEEN_MINUTES", "ONE_HOUR", "SIX_HOURS"], var.finding_publishing_frequency)
    error_message = "finding_publishing_frequency is \"${var.finding_publishing_frequency}\". Allowed values: FIFTEEN_MINUTES, ONE_HOUR, SIX_HOURS."
  }
}

variable "classification_jobs" {
  description = "Classification jobs keyed by a short name. job_type ONE_TIME runs once when created (and cannot be changed later); SCHEDULED needs schedule (frequency DAILY, WEEKLY with weekly_day, or MONTHLY with monthly_day). bucket_names are buckets in account_id. sampling_percentage (1 to 100) samples objects; default 100. Jobs are named <application>-<environment>-<name>-<key>."
  type = map(object({
    job_type            = string
    account_id          = string
    bucket_names        = list(string)
    sampling_percentage = optional(number, 100)
    description         = optional(string)
    schedule = optional(object({
      frequency   = string
      weekly_day  = optional(string, "MONDAY")
      monthly_day = optional(number, 1)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.classification_jobs) : can(regex("^[a-z0-9-]{1,40}$", key))])
    error_message = "classification_jobs keys ${jsonencode([for key in keys(var.classification_jobs) : key if !can(regex("^[a-z0-9-]{1,40}$", key))])} are invalid. Allowed: 1 to 40 lowercase letters, digits or hyphens."
  }

  validation {
    condition     = alltrue([for job in values(var.classification_jobs) : contains(["ONE_TIME", "SCHEDULED"], job.job_type)])
    error_message = "classification_jobs job_type must be ONE_TIME or SCHEDULED."
  }

  validation {
    condition     = alltrue([for job in values(var.classification_jobs) : can(regex("^[0-9]{12}$", job.account_id))])
    error_message = "classification_jobs account_id must be a 12-digit account ID."
  }

  validation {
    condition     = alltrue([for job in values(var.classification_jobs) : length(job.bucket_names) >= 1 && alltrue([for bucket in job.bucket_names : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", bucket))])])
    error_message = "classification_jobs bucket_names must each be a bucket name, and each job needs at least one bucket."
  }

  validation {
    condition     = alltrue([for job in values(var.classification_jobs) : job.sampling_percentage >= 1 && job.sampling_percentage <= 100])
    error_message = "classification_jobs sampling_percentage must be between 1 and 100."
  }

  validation {
    condition     = alltrue([for job in values(var.classification_jobs) : job.job_type == "ONE_TIME" ? job.schedule == null : job.schedule != null])
    error_message = "classification_jobs: a SCHEDULED job needs schedule, and a ONE_TIME job must not set it. Set schedule for SCHEDULED jobs and remove it from ONE_TIME jobs."
  }

  validation {
    condition     = alltrue([for job in values(var.classification_jobs) : job.schedule == null || contains(["DAILY", "WEEKLY", "MONTHLY"], job.schedule.frequency)])
    error_message = "classification_jobs schedule.frequency must be DAILY, WEEKLY or MONTHLY."
  }

  validation {
    condition     = alltrue([for job in values(var.classification_jobs) : job.schedule == null || job.schedule.frequency != "WEEKLY" || contains(["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY", "SUNDAY"], job.schedule.weekly_day)])
    error_message = "classification_jobs schedule.weekly_day must be MONDAY through SUNDAY when frequency is WEEKLY."
  }

  validation {
    condition     = alltrue([for job in values(var.classification_jobs) : job.schedule == null || job.schedule.frequency != "MONTHLY" || (job.schedule.monthly_day >= 1 && job.schedule.monthly_day <= 31)])
    error_message = "classification_jobs schedule.monthly_day must be between 1 and 31 when frequency is MONTHLY."
  }
}
