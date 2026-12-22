variable "application" {
  description = "Application label. Used in the rendered name <application>-<environment>-<name> and the Application and Name tags."
  type        = string
  nullable    = false

  validation {
    condition     = length(var.application) > 0 && can(regex("^[a-zA-Z0-9_.-]+$", var.application))
    error_message = "application ${jsonencode(var.application)} must be non-empty and may contain only letters, digits, _, . and -."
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
  description = "Component name. Used in the rendered name <application>-<environment>-<name> and the Name tag. The Application Insights application itself is named by resource_group_name."
  type        = string
  nullable    = false

  validation {
    condition     = length(var.name) > 0 && can(regex("^[a-zA-Z0-9_.-]+$", var.name))
    error_message = "name ${jsonencode(var.name)} must be non-empty and may contain only letters, digits, _, . and -."
  }
}

variable "tags" {
  description = "Additional tags. Governance tags (Application, Environment, Name, ManagedBy) are merged last and cannot be overridden."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "resource_group_name" {
  description = "Name of the existing resource group whose resources form the Application Insights application. Required, including when grouping_type is ACCOUNT_BASED. The module does not create the group."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9_.-]{1,128}$", var.resource_group_name))
    error_message = "resource_group_name ${jsonencode(var.resource_group_name)} must be 1 to 128 characters: letters, digits, _, . and -."
  }
}

variable "auto_config_enabled" {
  description = "Whether Application Insights configures unmonitored resources in the group. Default false: the module does not change monitoring of resources it does not own."
  type        = bool
  default     = false
  nullable    = false
}

variable "auto_create" {
  description = "Whether Application Insights applies the recommended configuration to every resource in the group. Default false, so the caller opts in explicitly."
  type        = bool
  default     = false
  nullable    = false
}

variable "cwe_monitor_enabled" {
  description = "Whether Application Insights listens to CloudWatch Events for the application's resources (for example instance terminated, failed deployment). Default false."
  type        = bool
  default     = false
  nullable    = false
}

variable "grouping_type" {
  description = "null (default) builds the application from resource_group_name. ACCOUNT_BASED builds it from every resource in the account."
  type        = string
  default     = null

  validation {
    condition     = var.grouping_type == null || var.grouping_type == "ACCOUNT_BASED"
    error_message = "grouping_type must be null or ACCOUNT_BASED. Got ${jsonencode(var.grouping_type)}."
  }
}

variable "ops_center_enabled" {
  description = "Whether Application Insights creates OpsCenter OpsItems for problems it detects. Default false."
  type        = bool
  default     = false
  nullable    = false
}

variable "ops_item_sns_topic_arn" {
  description = "SNS topic ARN notified about updates to the OpsItems. Needs ops_center_enabled = true. Default null."
  type        = string
  default     = null

  validation {
    condition     = var.ops_item_sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[a-zA-Z0-9_-]{1,256}$", var.ops_item_sns_topic_arn))
    error_message = "ops_item_sns_topic_arn must be an SNS topic ARN or null."
  }

  validation {
    condition     = var.ops_item_sns_topic_arn == null || var.ops_center_enabled
    error_message = "ops_item_sns_topic_arn is used only for OpsItems. Set ops_center_enabled = true, or leave ops_item_sns_topic_arn null."
  }
}
