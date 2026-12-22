variable "application" {
  description = "Application name. First part of the AppConfig application name <application>-<environment>-<name> and the Application tag. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, hyphens or underscores."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. Part of the application name. Not the same as the AppConfig environments in the environments input."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Name part of the AppConfig application: <application>-<environment>-<name>, at most 64 characters in total. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed KMS key set as kms_key_identifier on every configuration profile. Required. Create the key with security/kms and pass its arn. Aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "environments" {
  description = "AppConfig environments keyed by environment name (letters, digits, hyphens, underscores; at most 64 characters). Each value: optional description and monitors, a list of up to 5 CloudWatch alarms (alarm_arn, optional alarm_role_arn) that roll a deployment back when they fire. Alarm ARNs come from observability/cloudwatch/alarm."
  type = map(object({
    description = optional(string)
    monitors = optional(list(object({
      alarm_arn      = string
      alarm_role_arn = optional(string)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, e in var.environments : can(regex("^[A-Za-z0-9_-]{1,64}$", key))])
    error_message = "environments keys must be letters, digits, hyphens or underscores, 1 to 64 characters."
  }

  validation {
    condition     = alltrue([for key, e in var.environments : length(e.monitors) <= 5])
    error_message = "An environment has more than 5 monitors. Allowed: at most 5 alarms per environment."
  }

  validation {
    condition     = alltrue(flatten([for key, e in var.environments : [for m in e.monitors : can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:.+$", m.alarm_arn))]]))
    error_message = "Every monitors alarm_arn must be a CloudWatch alarm ARN arn:<partition>:cloudwatch:<region>:<account>:alarm:<name>."
  }
}

variable "profiles" {
  description = "Configuration profiles keyed by name (letters, digits, hyphens, underscores, dots; at most 63 characters). Each value: description, type (AWS.AppConfig.FeatureFlags or AWS.Freeform), exactly one source: hosted (content, content_type, optional version_label) or ssm_parameter_name (an SSM parameter from management/ssm), retrieval_role_arn (required for an SSM source; the caller creates it and it trusts appconfig.amazonaws.com), and optional validators (JSON_SCHEMA or LAMBDA)."
  type = map(object({
    description = optional(string)
    type        = optional(string, "AWS.Freeform")
    hosted = optional(object({
      content       = string
      content_type  = optional(string, "application/json")
      version_label = optional(string)
    }))
    ssm_parameter_name = optional(string)
    retrieval_role_arn = optional(string)
    validators = optional(list(object({
      type    = string
      content = optional(string)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, p in var.profiles : contains(["AWS.AppConfig.FeatureFlags", "AWS.Freeform"], p.type)])
    error_message = "profiles type must be AWS.AppConfig.FeatureFlags or AWS.Freeform."
  }

  validation {
    condition     = alltrue([for key, p in var.profiles : (p.hosted == null) != (p.ssm_parameter_name == null)])
    error_message = "Each profile needs exactly one source: hosted or ssm_parameter_name."
  }

  validation {
    condition     = alltrue([for key, p in var.profiles : p.ssm_parameter_name == null || p.retrieval_role_arn != null])
    error_message = "A profile with ssm_parameter_name needs retrieval_role_arn."
  }

  validation {
    condition     = alltrue([for key, p in var.profiles : p.ssm_parameter_name == null || can(regex("^/?[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*$", p.ssm_parameter_name))])
    error_message = "ssm_parameter_name must be an SSM parameter name or path, for example /shop/prod/config/hosts."
  }

  validation {
    condition     = alltrue([for key, p in var.profiles : can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,62}$", key))])
    error_message = "profiles keys must start with a letter or digit, then letters, digits, dots, hyphens or underscores, at most 63 characters."
  }

  validation {
    condition     = alltrue([for key, p in var.profiles : alltrue([for v in p.validators : contains(["JSON_SCHEMA", "LAMBDA"], v.type)])])
    error_message = "validators type must be JSON_SCHEMA or LAMBDA."
  }
}

variable "strategies" {
  description = "Custom deployment strategies keyed by name part. Each value: deployment_duration_in_minutes (0 to 1440), growth_factor (1 to 100), growth_type (LINEAR or EXPONENTIAL, default LINEAR), final_bake_time_in_minutes (0 to 1440, default 10), replicate_to (NONE or SSM_DOCUMENT, default NONE) and description. Predefined AppConfig.* strategies are referenced by ID in deployments and are not created here."
  type = map(object({
    deployment_duration_in_minutes = number
    growth_factor                  = number
    growth_type                    = optional(string, "LINEAR")
    final_bake_time_in_minutes     = optional(number, 10)
    replicate_to                   = optional(string, "NONE")
    description                    = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, s in var.strategies : s.deployment_duration_in_minutes >= 0 && s.deployment_duration_in_minutes <= 1440])
    error_message = "deployment_duration_in_minutes must be 0 to 1440."
  }

  validation {
    condition     = alltrue([for key, s in var.strategies : s.growth_factor >= 1 && s.growth_factor <= 100])
    error_message = "growth_factor must be 1 to 100."
  }

  validation {
    condition     = alltrue([for key, s in var.strategies : contains(["LINEAR", "EXPONENTIAL"], s.growth_type) && contains(["NONE", "SSM_DOCUMENT"], s.replicate_to) && s.final_bake_time_in_minutes >= 0 && s.final_bake_time_in_minutes <= 1440])
    error_message = "strategies growth_type must be LINEAR or EXPONENTIAL, replicate_to must be NONE or SSM_DOCUMENT, and final_bake_time_in_minutes must be 0 to 1440."
  }
}

variable "deployments" {
  description = "Deployments keyed by name part. Each value: environment (key of environments), profile (key of profiles), strategy (key of strategies, or a predefined AppConfig.* ID such as AppConfig.AllAtOnce), optional configuration_version (required for an SSM profile; for a hosted profile the module deploys the version it creates), and optional description."
  type = map(object({
    environment           = string
    profile               = string
    strategy              = string
    configuration_version = optional(string)
    description           = optional(string)
  }))
  default  = {}
  nullable = false
}

variable "tags" {
  description = "Caller tags merged under the governance tags on the application, environments, profiles, strategies and deployments. At most 46. Provider default_tags count against the same 50-tag AWS limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}
