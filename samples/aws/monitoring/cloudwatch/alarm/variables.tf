variable "application" {
  description = "Application name. Used in alarm names and the Application tag."
  type        = string
}

variable "environment" {
  description = "Deployment environment: dev, staging or prod."
  type        = string
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod."
  }
}

variable "name" {
  description = "Name of the resource the alarms watch. Alarm names are <application>-<environment>-<name>-<alarm key>."
  type        = string
}

variable "alarms" {
  description = <<-EOT
    Alarms keyed by a stable string. A key is never renamed: renaming replaces the alarm.
    Set the key set to {} to create nothing. The caller removes a key to disable one alarm.
  EOT
  type = map(object({
    description         = string
    namespace           = string
    metric_name         = string
    dimensions          = map(string)
    statistic           = optional(string, "Maximum")
    period              = optional(number, 60)
    evaluation_periods  = number
    datapoints_to_alarm = number
    threshold           = number
    comparison_operator = string
    treat_missing_data  = optional(string, "missing")
  }))
  default = {}
  validation {
    condition = alltrue([
      for a in values(var.alarms) : contains([
        "GreaterThanOrEqualToThreshold", "GreaterThanThreshold",
        "LessThanThreshold", "LessThanOrEqualToThreshold",
      ], a.comparison_operator)
    ])
    error_message = "comparison_operator must be GreaterThanOrEqualToThreshold, GreaterThanThreshold, LessThanThreshold or LessThanOrEqualToThreshold."
  }
}

variable "alarm_actions" {
  description = "ARNs notified on ALARM and OK, for example an SNS topic. Empty means alarms record state only."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Additional tags. Governance tags (Application, Environment, Name, ManagedBy) are applied last and cannot be overridden."
  type        = map(string)
  default     = {}
}
