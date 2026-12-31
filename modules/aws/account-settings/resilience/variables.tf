variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. Not visible in AWS."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and have only letters, digits, _ and -. Got \"${var.application}\"."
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
  description = "Last part of the label in error messages. The settings themselves take no names and no tags."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "<application>-<environment>-<name> must be at most 200 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "autoshift_notifications" {
  description = "An event in EventBridge for every autoshift of AWS in this Region, also when none of your resources moves. An autoshift means that AWS sees a problem in one zone. Null leaves the setting alone."
  type        = bool
  default     = true
}

variable "safety_lever" {
  description = "Emergency stop of AWS Fault Injection Service. stop_all = true stops every running failure test of this account and Region and blocks new ones, also those of other teams. reason says why, in 1 to 256 characters. Null (default) does not touch it. AWS refuses a new reason without a change of stop_all."
  type = object({
    stop_all = bool
    reason   = string
  })
  default = null

  validation {
    condition     = var.safety_lever == null ? true : try(var.safety_lever.stop_all != null && length(trimspace(var.safety_lever.reason)) >= 1 && length(var.safety_lever.reason) <= 256, false)
    error_message = "safety_lever needs stop_all, and a reason of 1 to 256 characters."
  }
}
