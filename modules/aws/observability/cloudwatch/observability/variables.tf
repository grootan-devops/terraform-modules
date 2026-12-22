variable "application" {
  description = "Application label. Used in the rendered name <application>-<environment>-<name>, the Name and Application tags, and telemetry rule names."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9_.-]+$", var.application))
    error_message = "application ${jsonencode(var.application)} may contain only letters, digits, _, . and -. The rendered name feeds telemetry rule names, which allow only that set."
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
  description = "Component name. Used in the rendered name <application>-<environment>-<name> and as the prefix of every telemetry rule name."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9_.-]+$", var.name))
    error_message = "name ${jsonencode(var.name)} may contain only letters, digits, _, . and -."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 60
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters. The limit is 60 so that a telemetry rule name (rendered name, a hyphen and a rule key of up to 39 characters) stays within the 100-character rule name limit."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource. Governance tags (Application, Environment, Name, ManagedBy) are merged last and cannot be overridden."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "evaluation" {
  description = "Account-level telemetry evaluation (aws_observabilityadmin_telemetry_evaluation). Rules need it running in the account. create = false (default) means the caller already enabled it, or enables it in another stack. Regions are mutually exclusive with all_regions. The evaluation is account-wide and a singleton: create it in one stack per account."
  type = object({
    create      = optional(bool, false)
    all_regions = optional(bool, false)
    regions     = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = !(var.evaluation.all_regions && length(var.evaluation.regions) > 0)
    error_message = "evaluation.all_regions and evaluation.regions are mutually exclusive. Set one."
  }

  validation {
    condition     = alltrue([for region in var.evaluation.regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", region))])
    error_message = "evaluation.regions must be AWS Region codes such as us-east-1."
  }
}

variable "rules" {
  description = <<-EOT
    Telemetry rules keyed by a stable key. Each rule is named <application>-<environment>-<name>-<key>.
    telemetry_type is Logs, Metrics or Traces. resource_type is an AWS resource type such as AWS::EC2::VPC.
    all_regions and regions are mutually exclusive. allow_field_updates (drift remediation) is supported for
    AWS::EC2::VPC only. destination is required for Logs rules that send data to CloudWatch Logs.
    scope and selection_criteria pass through AWS syntax.
  EOT
  type = map(object({
    telemetry_type         = string
    resource_type          = optional(string, null)
    telemetry_source_types = optional(list(string), [])
    all_regions            = optional(bool, false)
    regions                = optional(set(string), [])
    allow_field_updates    = optional(bool, false)
    scope                  = optional(string, null)
    selection_criteria     = optional(string, null)
    destination = optional(object({
      destination_type    = string
      destination_pattern = optional(string, null)
      retention_in_days   = optional(number, null)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, rule in var.rules : contains(["Logs", "Metrics", "Traces"], rule.telemetry_type)])
    error_message = "rules[*].telemetry_type must be Logs, Metrics or Traces. Got ${jsonencode({ for key, rule in var.rules : key => rule.telemetry_type })}."
  }

  validation {
    condition     = alltrue([for key, rule in var.rules : can(regex("^[a-zA-Z0-9_.#/-]{1,39}$", key))])
    error_message = "rules keys must be 1 to 39 characters: letters, digits, _, ., #, / or -. The key is appended to the rule name, which AWS limits to 100 characters."
  }

  validation {
    condition     = alltrue([for key, rule in var.rules : !(rule.all_regions && length(rule.regions) > 0)])
    error_message = "rules[*].all_regions and rules[*].regions are mutually exclusive. Set one per rule."
  }

  validation {
    condition     = alltrue([for key, rule in var.rules : !rule.allow_field_updates || rule.resource_type == "AWS::EC2::VPC"])
    error_message = "allow_field_updates is supported only for resource_type AWS::EC2::VPC (VPC flow logs). Set it to false for other resource types."
  }

  validation {
    condition     = alltrue([for key, rule in var.rules : rule.destination == null || rule.destination.retention_in_days == null || rule.destination.retention_in_days > 0])
    error_message = "rules[*].destination.retention_in_days must be a positive number of days, or null for the service default."
  }

  validation {
    condition     = alltrue([for key, rule in var.rules : rule.telemetry_type != "Logs" || rule.destination == null || rule.destination.destination_type == "cloud-watch-logs"])
    error_message = "A Logs rule with a destination must use destination_type \"cloud-watch-logs\". Other destinations are not modelled by this module."
  }
}
