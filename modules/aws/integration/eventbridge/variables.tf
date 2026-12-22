variable "application" {
  description = "The name of the application."
  type        = string
}

variable "environment" {
  description = "Deployment environment label. One of dev, staging or prod."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging, prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "The name suffix for EventBridge resources. Rendered as <application>-<environment>-<name>."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{1,40}$", var.name))
    error_message = "name must be 1 to 40 lowercase letters, digits or hyphens. Got \"${var.name}\"."
  }
}

variable "create_bus" {
  description = "Controls whether to create a custom event bus. If false, rules and targets attach to the default event bus and bus_policy must be null."
  type        = bool
  default     = true
}

variable "bus_name" {
  description = "The name of the event bus to create (required if create_bus is true)."
  type        = string
  default     = ""
}

variable "kms_key_arn" {
  description = "ARN (or key ID) of the customer managed KMS key that encrypts the event bus, archives and schedules. Required. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "archives" {
  description = "Map of event archives on the custom bus, keyed by name suffix. Requires create_bus = true. Archive name is <rendered name>-<key>."
  type = map(object({
    description    = optional(string, null)
    event_pattern  = optional(string, null)
    retention_days = optional(number, 0)
  }))
  default = {}

  validation {
    condition     = length(var.archives) == 0 || var.create_bus
    error_message = "archives need a custom bus. Set create_bus = true; the module does not archive the default event bus."
  }

  validation {
    condition     = alltrue([for a in values(var.archives) : a.retention_days >= 0 && a.retention_days <= 3653])
    error_message = "archive retention_days must be between 0 (indefinite) and 3653."
  }
}

variable "schedules" {
  description = "Map of EventBridge Scheduler schedules in the default schedule group, keyed by name suffix. Schedule name is <rendered name>-<key>."
  type = map(object({
    schedule_expression          = string
    schedule_expression_timezone = optional(string, "UTC")
    description                  = optional(string, null)
    state                        = optional(string, "ENABLED")
    target_arn                   = string
    role_arn                     = string
    input                        = optional(string, null)
  }))
  default = {}

  validation {
    condition     = alltrue([for s in values(var.schedules) : contains(["ENABLED", "DISABLED"], s.state)])
    error_message = "schedule state must be ENABLED or DISABLED."
  }

  validation {
    condition     = alltrue([for s in values(var.schedules) : can(regex("^(cron\\(.+\\)|rate\\(.+\\)|at\\(.+\\))$", s.schedule_expression))])
    error_message = "schedule_expression must be a cron(...), rate(...) or at(...) expression."
  }
}

variable "bus_tags" {
  description = "A map of tags to assign to the event bus."
  type        = map(string)
  default     = {}
}

variable "rules" {
  description = "Map of EventBridge rules to create. The key is the rule name."
  type = map(object({
    description         = optional(string, null)
    event_pattern       = optional(string, null)      # JSON pattern
    schedule_expression = optional(string, null)      # Cron or rate
    state               = optional(string, "ENABLED") # ENABLED, DISABLED, or ENABLED_WITH_ALL_CLOUDTRAIL_MANAGEMENT_EVENTS
    role_arn            = optional(string, null)      # IAM Role ARN associated with the rule
    force_destroy       = optional(bool, false)
    tags                = optional(map(string), {})
  }))
  default = {}
}

variable "targets" {
  description = "Map of targets to associate with the EventBridge rules."
  type = map(object({
    rule_name = string                 # Key matching a rule in the 'rules' map
    arn       = string                 # Target ARN (SNS topic, SQS queue, Step Function, etc.)
    role_arn  = optional(string, null) # IAM role ARN to assume (required for Step Functions)

    # Input modifiers
    input      = optional(string, null)
    input_path = optional(string, null)
    input_transformer = optional(object({
      input_paths    = map(string)
      input_template = string
    }), null)

    # DLQ and Retry configuration
    dead_letter_arn = optional(string, null)
    retry_policy = optional(object({
      maximum_event_age_in_seconds = optional(number, null)
      maximum_retry_attempts       = optional(number, null)
    }), null)

    # SQS Specific Target Options
    sqs_target = optional(object({
      message_group_id = optional(string, null)
    }), null)
  }))
  default = {}
}

variable "bus_policy" {
  description = "JSON resource policy for the custom event bus this module creates. Requires create_bus = true; the module never writes a policy on the default bus or on a bus it does not create."
  type        = string
  default     = null

  validation {
    condition     = var.bus_policy == null || var.create_bus
    error_message = "bus_policy is set while create_bus = false. The module only writes a policy on the custom event bus it creates, never on the default event bus (one per Region, shared by the whole account) or on an existing bus. Allowed: create_bus = true with any bus_policy, or create_bus = false with bus_policy = null (manage that bus's policy in the caller stack)."
  }
}

variable "tags" {
  description = "Common tags to apply to all resources."
  type        = map(string)
  default     = {}
}

variable "cloudwatch_logs" {
  description = "Creates a log group named /aws/events/<rendered name>. The module writes no CloudWatch Logs resource policy; the caller grants EventBridge write access."
  type = object({
    retention_in_days           = number
    kms_key_arn                 = optional(string, null)
    deletion_protection_enabled = optional(bool, false)
  })
  default = null
}
