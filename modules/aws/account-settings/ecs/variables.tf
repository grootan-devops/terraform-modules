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

variable "container_insights" {
  description = "Default for new clusters: off, basic or enhanced, more metrics of tasks and containers in CloudWatch. basic and enhanced are paid. Clusters of compute/ecs always set their own value. Null (default) leaves the setting alone."
  type        = string
  default     = null

  validation {
    condition     = var.container_insights == null ? true : contains(["off", "basic", "enhanced"], var.container_insights)
    error_message = "container_insights must be null, off, basic or enhanced. Got \"${coalesce(var.container_insights, "null")}\"."
  }
}

variable "fargate_update_wait_days" {
  description = "How long AWS waits after its message before it replaces Fargate tasks for a security update: 0, 7 or 14 days. Null (default) leaves the setting alone, AWS starts with 7."
  type        = number
  default     = null

  validation {
    condition     = var.fargate_update_wait_days == null ? true : contains([0, 7, 14], var.fargate_update_wait_days)
    error_message = "fargate_update_wait_days must be null, 0, 7 or 14. Got ${var.fargate_update_wait_days == null ? "null" : var.fargate_update_wait_days}."
  }
}

variable "fargate_update_windows" {
  description = "true lets AWS replace Fargate tasks inside your EC2 event windows. AWS calls it a one-time step for the account, so there is no false. Null (default) leaves the setting alone."
  type        = bool
  default     = null

  validation {
    condition     = var.fargate_update_windows == null ? true : var.fargate_update_windows
    error_message = "fargate_update_windows must be true or null: AWS describes no way back."
  }
}

variable "fargate_fips" {
  description = "Validated encryption (FIPS 140) for new Fargate tasks, only in the AWS GovCloud (US) Regions and only for X86_64. Null (default) leaves the setting alone."
  type        = bool
  default     = null
}

variable "ipv6_addresses" {
  description = "An IPv6 address, next to the IPv4 one, for new tasks in subnets with IPv6. Null (default) leaves the setting alone."
  type        = bool
  default     = null
}

variable "more_tasks_per_server" {
  description = "More network cards for new EC2 servers, and so more tasks on each (awsvpcTrunking). Not for Fargate. Null (default) leaves the setting alone."
  type        = bool
  default     = null
}

variable "default_log_mode" {
  description = "What a container does when its logs cannot be sent, unless its log settings say it: non-blocking runs on and can lose lines, blocking keeps every line and can stop the app. Null (default) leaves the setting alone, AWS starts with non-blocking."
  type        = string
  default     = null

  validation {
    condition     = var.default_log_mode == null ? true : contains(["blocking", "non-blocking"], var.default_log_mode)
    error_message = "default_log_mode must be null, blocking or non-blocking. Got \"${coalesce(var.default_log_mode, "null")}\"."
  }
}
