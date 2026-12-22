variable "application" {
  description = "Application label. Used in the rendered name <application>-<environment>-<name> and the Application and Name tags."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9_.-]+$", var.application))
    error_message = "application ${jsonencode(var.application)} may contain only letters, digits, _, . and -. The rendered name is the Evidently project name."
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
  description = "Component name. The Evidently project is named <application>-<environment>-<name>. Features and segments are named by their map keys."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9_.-]+$", var.name))
    error_message = "name ${jsonencode(var.name)} may contain only letters, digits, _, . and -."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 127
    error_message = "The rendered project name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters. The Evidently project name limit is 127."
  }
}

variable "tags" {
  description = "Additional tags. Governance tags (Application, Environment, Name, ManagedBy) are merged last and cannot be overridden."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "description" {
  description = "Project description. Null omits it."
  type        = string
  default     = null
}

variable "data_delivery" {
  description = "Where Evidently stores evaluation events for longer-term storage. Null (default) means Evidently keeps them only for experiment results. Set exactly one destination: a CloudWatch Logs log group (create it with observability/cloudwatch/log-group so it carries a customer key) or an S3 bucket with an optional prefix."
  type = object({
    cloudwatch_logs_log_group = optional(string, null)
    s3_bucket                 = optional(string, null)
    s3_prefix                 = optional(string, null)
  })
  default = null

  validation {
    condition     = var.data_delivery == null || !(var.data_delivery.cloudwatch_logs_log_group != null && var.data_delivery.s3_bucket != null)
    error_message = "data_delivery takes one destination: cloudwatch_logs_log_group or s3_bucket, not both."
  }

  validation {
    condition     = var.data_delivery == null || var.data_delivery.cloudwatch_logs_log_group != null || var.data_delivery.s3_bucket != null
    error_message = "data_delivery must set cloudwatch_logs_log_group or s3_bucket. Set data_delivery to null to store no events."
  }

  validation {
    condition     = var.data_delivery == null || var.data_delivery.s3_prefix == null || var.data_delivery.s3_bucket != null
    error_message = "data_delivery.s3_prefix is valid only with s3_bucket."
  }

  validation {
    condition     = var.data_delivery == null || var.data_delivery.s3_bucket == null || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.data_delivery.s3_bucket))
    error_message = "data_delivery.s3_bucket must be a bucket name (3 to 63 lowercase letters, digits, dots and hyphens)."
  }
}

variable "features" {
  description = <<-EOT
    Feature flags keyed by feature name (letters, digits, _, . and -; 1 to 127 characters).
    Each feature has one or more variations keyed by variation name. A variation sets exactly one of
    bool_value, long_value, double_value or string_value, and every variation of a feature sets the
    same kind. default_variation must name a variation; null serves the first variation.
    entity_overrides maps a user or account ID to a variation name of the same feature.
    evaluation_strategy is ALL_RULES (serve traffic allocated by launches or experiments) or
    DEFAULT_VARIATION (always serve the default). No launch or experiment is created by this module.
  EOT
  type = map(object({
    description         = optional(string, null)
    default_variation   = optional(string, null)
    evaluation_strategy = optional(string, "ALL_RULES")
    entity_overrides    = optional(map(string), {})
    variations = map(object({
      bool_value   = optional(bool, null)
      long_value   = optional(number, null)
      double_value = optional(number, null)
      string_value = optional(string, null)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, feature in var.features : can(regex("^[a-zA-Z0-9_.-]{1,127}$", key))])
    error_message = "features keys must be 1 to 127 characters: letters, digits, _, . and -."
  }

  validation {
    condition     = alltrue([for key, feature in var.features : length(feature.variations) > 0])
    error_message = "Every feature needs at least one variation."
  }

  validation {
    condition     = alltrue([for key, feature in var.features : alltrue([for variation in values(feature.variations) : length([for value in [variation.bool_value, variation.long_value, variation.double_value, variation.string_value] : value if value != null]) == 1])])
    error_message = "Each variation must set exactly one of bool_value, long_value, double_value or string_value."
  }

  validation {
    condition     = alltrue([for key, feature in var.features : length(distinct([for variation in values(feature.variations) : variation.bool_value != null ? "BOOLEAN" : variation.long_value != null ? "LONG" : variation.double_value != null ? "DOUBLE" : "STRING"])) <= 1])
    error_message = "All variations of one feature must use the same value type (bool_value, long_value, double_value or string_value)."
  }

  validation {
    condition     = alltrue([for key, feature in var.features : alltrue([for variation in keys(feature.variations) : can(regex("^[a-zA-Z0-9_.-]{1,127}$", variation))])])
    error_message = "Variation names must be 1 to 127 characters: letters, digits, _, . and -."
  }

  validation {
    condition     = alltrue([for key, feature in var.features : feature.default_variation == null || contains(keys(feature.variations), feature.default_variation)])
    error_message = "default_variation must name one of the feature's variations."
  }

  validation {
    condition     = alltrue([for key, feature in var.features : contains(["ALL_RULES", "DEFAULT_VARIATION"], feature.evaluation_strategy)])
    error_message = "evaluation_strategy must be ALL_RULES or DEFAULT_VARIATION."
  }

  validation {
    condition     = alltrue([for key, feature in var.features : alltrue([for user, variation in feature.entity_overrides : contains(keys(feature.variations), variation)])])
    error_message = "entity_overrides values must name a variation of the same feature."
  }
}

variable "segments" {
  description = "Evaluation segments keyed by segment name (letters, digits, _, . and -; 1 to 127 characters). pattern is the segment rule as a JSON string, per the Evidently segment pattern syntax."
  type = map(object({
    description = optional(string, null)
    pattern     = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, segment in var.segments : can(regex("^[a-zA-Z0-9_.-]{1,127}$", key))])
    error_message = "segments keys must be 1 to 127 characters: letters, digits, _, . and -."
  }

  validation {
    condition     = alltrue([for key, segment in var.segments : can(jsondecode(segment.pattern))])
    error_message = "segments[*].pattern must be a valid JSON string."
  }
}
