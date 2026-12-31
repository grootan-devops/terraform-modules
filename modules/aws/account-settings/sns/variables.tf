variable "application" {
  description = "First part of the name <application>-<environment>-<name>. It names the role and the alarms. Letters, digits, - and _."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9A-Za-z_-]+$", var.application))
    error_message = "application must have only letters, digits, - and _. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Letters, digits, - and _."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9A-Za-z_-]+$", var.name))
    error_message = "name must have only letters, digits, - and _. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "The name <application>-<environment>-<name> must be at most 200 characters, because it is also part of other names. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the role, the log groups and the alarms. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "monthly_spend_limit" {
  description = "Most US dollars a month for SMS of this account and Region, a whole number from 1. The default 1 is also the quota of a new account. AWS stops sending some minutes after the limit. Above the quota the apply fails: ask AWS Support for more first."
  type        = number
  default     = 1
  nullable    = false

  validation {
    condition     = var.monthly_spend_limit >= 1 && floor(var.monthly_spend_limit) == var.monthly_spend_limit
    error_message = "monthly_spend_limit must be a whole number from 1. Got ${var.monthly_spend_limit}. The provider does not send 0. To send no SMS, deny sns:Publish to phone numbers in IAM."
  }
}

variable "default_sms_type" {
  description = "Type of an SMS that names none: Promotional (default) costs least, Transactional arrives most reliably, for codes and alarms."
  type        = string
  default     = "Promotional"
  nullable    = false

  validation {
    condition     = contains(["Promotional", "Transactional"], var.default_sms_type)
    error_message = "default_sms_type must be Promotional or Transactional. Got \"${var.default_sms_type}\"."
  }
}

variable "default_sender_id" {
  description = "Name that a phone shows as the sender, 1 to 11 letters and digits with at least one letter. Not every country allows it, and some want a registration first."
  type        = string
  default     = null

  validation {
    condition     = var.default_sender_id == null || can(regex("^[A-Za-z0-9]{1,11}$", var.default_sender_id)) && can(regex("[A-Za-z]", var.default_sender_id))
    error_message = "default_sender_id must be 1 to 11 letters and digits, with at least one letter. Got \"${coalesce(var.default_sender_id, "null")}\"."
  }
}

variable "usage_report_bucket_name" {
  description = "Name of an S3 bucket that gets a daily CSV file about every SMS, with the phone numbers. The policy of the bucket must allow sns.amazonaws.com, see the README. Null sends no report."
  type        = string
  default     = null

  validation {
    condition     = var.usage_report_bucket_name == null || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.usage_report_bucket_name))
    error_message = "usage_report_bucket_name must be the name of an S3 bucket, not its ARN. Got \"${coalesce(var.usage_report_bucket_name, "null")}\"."
  }
}

variable "delivery_logs" {
  description = "Logs about each SMS in CloudWatch, with the phone number, price and result, off by default. success_sample_rate is the percentage of successful SMS to log; 0 (default) logs only failures. retention_in_days is 3 by default. role = { arn } uses your own role; managed_policy_arns and permissions_boundary_arn are for the created one."
  type = object({
    create                   = optional(bool, false)
    success_sample_rate      = optional(number, 0)
    retention_in_days        = optional(number, 3)
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(range(0, 101), var.delivery_logs.success_sample_rate)
    error_message = "delivery_logs.success_sample_rate must be a whole number from 0 to 100. Got ${var.delivery_logs.success_sample_rate}."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.delivery_logs.retention_in_days)
    error_message = "delivery_logs.retention_in_days must be 0 (forever), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.delivery_logs.retention_in_days}."
  }

  validation {
    condition     = var.delivery_logs.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.delivery_logs.role.arn)) && length(var.delivery_logs.managed_policy_arns) == 0 && var.delivery_logs.permissions_boundary_arn == null
    error_message = "delivery_logs.role.arn must be the ARN of an IAM role, without managed_policy_arns and permissions_boundary_arn, which are for the role of the module."
  }

  validation {
    condition     = alltrue([for arn in concat(var.delivery_logs.managed_policy_arns, compact([var.delivery_logs.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "delivery_logs.managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies. Got ${join(", ", concat(var.delivery_logs.managed_policy_arns, compact([var.delivery_logs.permissions_boundary_arn])))}."
  }
}

variable "encryption" {
  description = "Encryption of the delivery logs: customer_key uses kms_key_arn, aws_key uses a key that AWS owns. It has no effect while the logs are off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key for the delivery logs, in the same account and Region. Needed when delivery_logs.create is true and encryption is customer_key, not allowed with aws_key."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = var.encryption == "customer_key" ? var.kms_key_arn != null || !var.delivery_logs.create : var.kms_key_arn == null
    error_message = "kms_key_arn is needed when delivery_logs.create is true and encryption is customer_key, and not allowed with aws_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: spend (default 80 percent of monthly_spend_limit, in US dollars) and success_rate (alarm below the threshold, a share from 0 to 1, which exists only with a threshold). disabled skips single alarms and thresholds changes them."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds take ${join(", ", local.alarm_keys)}. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold > 0, false)]) && try(var.alarms.thresholds["success_rate"] <= 1, true)
    error_message = "alarms.thresholds must be above 0, and success_rate at most 1. Got ${jsonencode(var.alarms.thresholds)}."
  }
}
