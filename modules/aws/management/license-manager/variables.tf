variable "application" {
  description = "Application label. Renders the base name application-environment-name and the Application tag."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.application))
    error_message = "application must be lowercase letters, digits and hyphens, and start and end with a letter or digit. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging, prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Short name of this License Manager stack. Renders the base name application-environment-name, used in the Name tag."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.name))
    error_message = "name must be lowercase letters, digits and hyphens, and start and end with a letter or digit. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 64
    error_message = "The rendered name ${var.application}-${var.environment}-${var.name} is ${length("${var.application}-${var.environment}-${var.name}")} characters; the maximum is 64."
  }
}

variable "tags" {
  description = "Caller tags merged into every license configuration. The mandatory tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags plus the four mandatory tags must be 46 keys or fewer. Got ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))}."
  }
}

variable "configurations" {
  description = "License configurations keyed by license configuration name. license_counting_type is vCPU, Instance, Core or Socket. license_count_hard_limit = true needs license_count. license_rules use the form #ruleName=value, with the rule names the counting type allows (Core: allowedTenancy, licenseAffinityToHost, minimumCores, maximumCores; Instance: allowedTenancy, minimumVcpus, maximumVcpus; Socket: allowedTenancy, licenseAffinityToHost, minimumSockets, maximumSockets; vCPU: allowedTenancy, honorVcpuOptimization, minimumVcpus, maximumVcpus)."
  type = map(object({
    description              = optional(string, null)
    license_counting_type    = string
    license_count            = optional(number, null)
    license_count_hard_limit = optional(bool, false)
    license_rules            = optional(list(string), [])
    tags                     = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.configurations) : can(regex("^[A-Za-z0-9 _.-]{1,128}$", key))])
    error_message = "configurations keys (the license configuration name) must be 1 to 128 letters, digits, spaces, underscores, periods or hyphens. Got [${join(", ", keys(var.configurations))}]."
  }

  validation {
    condition     = alltrue([for configuration in values(var.configurations) : contains(["vCPU", "Instance", "Core", "Socket"], configuration.license_counting_type)])
    error_message = "configurations.*.license_counting_type must be one of vCPU, Instance, Core, Socket (case-sensitive). Got [${join(", ", [for key, configuration in var.configurations : "${key}=${configuration.license_counting_type}"])}]."
  }

  validation {
    condition = alltrue([
      for configuration in values(var.configurations) : configuration.license_count == null ? true : configuration.license_count >= 0 && floor(configuration.license_count) == configuration.license_count
    ])
    error_message = "configurations.*.license_count must be a whole number of 0 or more when set. Got [${join(", ", [for key, configuration in var.configurations : "${key}=${configuration.license_count == null ? "null" : configuration.license_count}"])}]."
  }

  validation {
    condition = alltrue([
      for configuration in values(var.configurations) : configuration.license_count_hard_limit ? configuration.license_count != null : true
    ])
    error_message = "configurations.*.license_count_hard_limit = true needs license_count. Missing in [${join(", ", [for key, configuration in var.configurations : key if configuration.license_count_hard_limit && configuration.license_count == null])}]."
  }

  validation {
    condition = alltrue(flatten([
      for configuration in values(var.configurations) : [for rule in configuration.license_rules : can(regex("^#[A-Za-z][A-Za-z0-9]*=[^=\\s]+$", rule))]
    ]))
    error_message = "configurations.*.license_rules entries must have the form #ruleName=value (for example #minimumSockets=2). Got [${join(", ", flatten([for key, configuration in var.configurations : [for rule in configuration.license_rules : "${key}: ${rule}"]]))}]."
  }

  # Rule names allowed for the counting type (local.license_rule_names). A malformed rule or an
  # unknown counting type is left to the rules above.
  validation {
    condition = alltrue(flatten([
      for configuration in values(var.configurations) : [
        for rule in configuration.license_rules : try(contains(local.license_rule_names[configuration.license_counting_type], regex("^#([A-Za-z][A-Za-z0-9]*)=", rule)[0]), true)
      ]
    ]))
    error_message = "configurations.*.license_rules use rule names the counting type does not allow. Wrong in [${join("; ", flatten([for key, configuration in var.configurations : [for rule in configuration.license_rules : "${key} (${configuration.license_counting_type}): ${rule}" if !try(contains(local.license_rule_names[configuration.license_counting_type], regex("^#([A-Za-z][A-Za-z0-9]*)=", rule)[0]), true)]]))}]. Allowed: Core allowedTenancy, licenseAffinityToHost, minimumCores, maximumCores; Instance allowedTenancy, minimumVcpus, maximumVcpus; Socket allowedTenancy, licenseAffinityToHost, minimumSockets, maximumSockets; vCPU allowedTenancy, honorVcpuOptimization, minimumVcpus, maximumVcpus."
  }

  # Rule values (local.license_rule_value_patterns). A malformed rule or an unknown rule name is left
  # to the rules above.
  validation {
    condition = alltrue(flatten([
      for configuration in values(var.configurations) : [
        for rule in configuration.license_rules : try(
          lookup(local.license_rule_value_patterns, regex("^#([A-Za-z][A-Za-z0-9]*)=", rule)[0], null) == null ? true : length(regexall(local.license_rule_value_patterns[regex("^#([A-Za-z][A-Za-z0-9]*)=", rule)[0]], regex("^#[A-Za-z][A-Za-z0-9]*=([^=\\s]+)$", rule)[0])) > 0,
          true
        )
      ]
    ]))
    error_message = "configurations.*.license_rules have values out of range. Wrong in [${join("; ", flatten([for key, configuration in var.configurations : [for rule in configuration.license_rules : "${key}: ${rule}" if !try(lookup(local.license_rule_value_patterns, regex("^#([A-Za-z][A-Za-z0-9]*)=", rule)[0], null) == null ? true : length(regexall(local.license_rule_value_patterns[regex("^#([A-Za-z][A-Za-z0-9]*)=", rule)[0]], regex("^#[A-Za-z][A-Za-z0-9]*=([^=\\s]+)$", rule)[0])) > 0, true)]]))}]. Allowed: allowedTenancy a comma-separated list of EC2-Default, EC2-DedicatedHost, EC2-DedicatedInstance; licenseAffinityToHost 1 to 180 (days); honorVcpuOptimization True or False; minimum* a whole number of 1 or more; maximum* a whole number from 1 to 10000."
  }

  validation {
    condition     = alltrue([for configuration in values(var.configurations) : configuration.description == null ? true : length(trimspace(configuration.description)) > 0])
    error_message = "configurations.*.description must be non-empty when set. Empty in [${join(", ", [for key, configuration in var.configurations : key if try(length(trimspace(configuration.description)) == 0, false)])}]."
  }

  validation {
    condition = alltrue([
      for configuration in values(var.configurations) : length(setunion(keys(var.tags), keys(configuration.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    ])
    error_message = "tags plus configurations.*.tags plus the four mandatory tags must be 46 keys or fewer per configuration. Too many in [${join(", ", [for key, configuration in var.configurations : key if length(setunion(keys(var.tags), keys(configuration.tags), ["Application", "Environment", "Name", "ManagedBy"])) > 46])}]."
  }
}

variable "associations" {
  description = "Associations of a license configuration with a resource, keyed by a stable association key. license_configuration_key is a key of configurations; resource_arn is the ARN of the resource (for example an AMI or instance) in this account."
  type = map(object({
    license_configuration_key = string
    resource_arn              = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.associations) : can(regex("^[A-Za-z0-9_-]{1,128}$", key))])
    error_message = "associations keys must be 1 to 128 letters, digits, underscores or hyphens. Got [${join(", ", keys(var.associations))}]."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : contains(keys(var.configurations), association.license_configuration_key)])
    error_message = "associations.*.license_configuration_key must be a key of configurations ([${join(", ", keys(var.configurations))}]). Got [${join(", ", [for key, association in var.associations : "${key}=${association.license_configuration_key}"])}]."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:([0-9]{12})?:.+$", association.resource_arn))])
    error_message = "associations.*.resource_arn must be an ARN (arn:<partition>:<service>:<region>:<account>:<resource>; the account may be empty, as in an AMI ARN). Got [${join(", ", [for key, association in var.associations : "${key}=${association.resource_arn}"])}]."
  }

  validation {
    condition     = length(distinct([for association in values(var.associations) : "${association.license_configuration_key}|${association.resource_arn}"])) == length(var.associations)
    error_message = "associations must not repeat a license_configuration_key and resource_arn pair. Got [${join(", ", [for key, association in var.associations : "${key}=${association.license_configuration_key}|${association.resource_arn}"])}]."
  }
}
