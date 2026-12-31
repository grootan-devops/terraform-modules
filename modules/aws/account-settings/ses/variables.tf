variable "application" {
  description = "First part of the alarm names <application>-<environment>-<name>-ses-<alarm>. The settings themselves take no names and no tags."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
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
  description = "Last part of <application>-<environment>-<name>. All three together have at most 90 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 90
    error_message = "The name <application>-<environment>-<name> must be at most 90 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the alarms. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false) && !startswith(lower(key), "aws:")])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, must not start with aws:, and values have at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false) && !startswith(lower(key), "aws:"))])}."
  }
}

variable "suppressed_reasons" {
  description = "Why SES puts an address on the suppression list of the account and sends no more mail to it: BOUNCE, COMPLAINT or both (default). An empty set turns the list off. null leaves the setting alone. Destroy changes nothing in AWS."
  type        = set(string)
  default     = ["BOUNCE", "COMPLAINT"]

  validation {
    condition     = var.suppressed_reasons == null ? true : length(setsubtract(var.suppressed_reasons, ["BOUNCE", "COMPLAINT"])) == 0
    error_message = "suppressed_reasons takes only BOUNCE and COMPLAINT. Got ${jsonencode(var.suppressed_reasons)}."
  }
}

variable "virtual_deliverability_manager" {
  description = "Virtual Deliverability Manager, a paid dashboard about your delivery, off by default: set enabled = true. engagement_metrics also counts opens and clicks. optimized_shared_delivery lets SES choose the best shared IP address. Both are off by default and need enabled. null leaves the setting alone. Destroy turns it off."
  type = object({
    enabled                   = optional(bool, false)
    engagement_metrics        = optional(bool, false)
    optimized_shared_delivery = optional(bool, false)
  })
  default = {}

  validation {
    condition     = var.virtual_deliverability_manager == null ? true : var.virtual_deliverability_manager.enabled || !(var.virtual_deliverability_manager.engagement_metrics || var.virtual_deliverability_manager.optimized_shared_delivery)
    error_message = "virtual_deliverability_manager.engagement_metrics and optimized_shared_delivery need enabled = true, which is paid."
  }
}

variable "alarms" {
  description = "CloudWatch alarms for all mail of the account in this Region, off by default. Keys are bounce_rate (0.02, which is 2 %) and complaint_rate (0.001, which is 0.1 %), the highest rates that AWS recommends. disabled skips single keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["bounce_rate", "complaint_rate"])) == 0
    error_message = "alarms.thresholds and alarms.disabled take only bounce_rate and complaint_rate. Got ${join(", ", setunion(keys(var.alarms.thresholds), var.alarms.disabled))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold > 0 && threshold <= 1, false)])
    error_message = "alarms.thresholds are shares from 0 to 1, without 0: 0.02 is 2 %. Got ${jsonencode(var.alarms.thresholds)}."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be the ARN of a standard SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }
}
