variable "application" {
  description = "First part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ . -. Got \"${var.application}\"."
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
  description = "Last part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 300
    error_message = "The rendered name <application>-<environment>-<name> must be at most 300 characters, the limit for the name of a group. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "groups" {
  description = "Groups of resources, by label. Use match_tags: a tag to its values; a resource must have every tag, with any of the values. resource_types limits the types, all by default. configuration is only for groups that an AWS service uses, such as AWS::EC2::HostManagement: type to parameters to values. It stands instead of match_tags; only AWS::NetworkFirewall::RuleGroup needs both. resource_arns puts resources in such a group."
  type = map(object({
    description    = optional(string, null)
    match_tags     = optional(map(list(string)), {})
    resource_types = optional(set(string), ["AWS::AllSupported"])
    configuration  = optional(map(map(list(string))), {})
    resource_arns  = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.groups) : can(regex("^[a-zA-Z0-9][a-zA-Z0-9_.-]*$", key))])
    error_message = "groups keys take letters, digits and _ . -. Invalid keys: ${join(", ", [for key in keys(var.groups) : key if !can(regex("^[a-zA-Z0-9][a-zA-Z0-9_.-]*$", key))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.groups) : length("${var.application}-${var.environment}-${var.name}-${key}") <= 300 && !startswith(lower(var.application), "aws")])
    error_message = "The name of a group, <application>-<environment>-<name>-<key>, must be at most 300 characters and must not start with aws. Invalid keys: ${join(", ", [for key in keys(var.groups) : key if !(length("${var.application}-${var.environment}-${var.name}-${key}") <= 300 && !startswith(lower(var.application), "aws"))])}."
  }

  validation {
    condition     = alltrue([for item in values(var.groups) : item != null])
    error_message = "groups entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, item in var.groups : key if item == null])}."
  }

  validation {
    condition     = alltrue([for key, item in var.groups : item == null || try(contains(keys(item.configuration), "AWS::NetworkFirewall::RuleGroup") ? length(item.match_tags) > 0 : (length(item.match_tags) > 0) != (length(item.configuration) > 0), false)])
    error_message = "groups need match_tags or configuration. Only AWS::NetworkFirewall::RuleGroup needs both, AWS allows it for no other configuration. Invalid keys: ${join(", ", [for key, item in var.groups : key if !(item == null || try(contains(keys(item.configuration), "AWS::NetworkFirewall::RuleGroup") ? length(item.match_tags) > 0 : (length(item.match_tags) > 0) != (length(item.configuration) > 0), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.groups : item == null || try(item.description == null || (length(item.description) <= 1024 && can(regex("^[\\sa-zA-Z0-9_.-]+$", item.description))), false)])
    error_message = "groups description takes letters, digits, spaces and _ . -, at most 1,024. Invalid keys: ${join(", ", [for key, item in var.groups : key if !(item == null || try(item.description == null || (length(item.description) <= 1024 && can(regex("^[\\sa-zA-Z0-9_.-]+$", item.description))), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.groups : item == null || try(length(item.match_tags) <= 50 && alltrue([for tag, values in item.match_tags : length(tag) >= 1 && length(tag) <= 128 && length(values) <= 20 && alltrue([for value in values : length(value) <= 256])]), false)])
    error_message = "groups match_tags takes at most 50 tags with at most 20 values each. An empty list finds every value. Invalid keys: ${join(", ", [for key, item in var.groups : key if !(item == null || try(length(item.match_tags) <= 50 && alltrue([for tag, values in item.match_tags : length(tag) >= 1 && length(tag) <= 128 && length(values) <= 20 && alltrue([for value in values : length(value) <= 256])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.groups : item == null || try(length(item.resource_types) > 0 && alltrue([for type in item.resource_types : can(regex("^AWS::[A-Za-z0-9]+(::[A-Za-z0-9]+)?$", type))]), false)])
    error_message = "groups resource_types must be types such as AWS::EC2::Instance, or AWS::AllSupported. Invalid keys: ${join(", ", [for key, item in var.groups : key if !(item == null || try(length(item.resource_types) > 0 && alltrue([for type in item.resource_types : can(regex("^AWS::[A-Za-z0-9]+(::[A-Za-z0-9]+)?$", type))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.groups : item == null || try(length(item.configuration) <= 2 && alltrue([for type in keys(item.configuration) : can(regex("^AWS::[A-Za-z0-9]+::[A-Za-z0-9]+$", type))]), false)])
    error_message = "groups configuration takes at most 2 types, such as AWS::EC2::HostManagement and AWS::ResourceGroups::Generic. Invalid keys: ${join(", ", [for key, item in var.groups : key if !(item == null || try(length(item.configuration) <= 2 && alltrue([for type in keys(item.configuration) : can(regex("^AWS::[A-Za-z0-9]+::[A-Za-z0-9]+$", type))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.groups : item == null || try(length(item.resource_arns) == 0 || length(setintersection(keys(item.configuration), ["AWS::EC2::HostManagement", "AWS::EC2::CapacityReservationPool", "AWS::ResourceGroups::ApplicationGroup"])) > 0, false)])
    error_message = "groups resource_arns works only with a configuration of AWS::EC2::HostManagement, AWS::EC2::CapacityReservationPool or AWS::ResourceGroups::ApplicationGroup. For other resources use match_tags. Invalid keys: ${join(", ", [for key, item in var.groups : key if !(item == null || try(length(item.resource_arns) == 0 || length(setintersection(keys(item.configuration), ["AWS::EC2::HostManagement", "AWS::EC2::CapacityReservationPool", "AWS::ResourceGroups::ApplicationGroup"])) > 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.groups : item == null || try(alltrue([for arn in values(item.resource_arns) : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:([0-9]{12})?:.+$", arn))]), false)])
    error_message = "groups resource_arns must be ARNs. Invalid keys: ${join(", ", [for key, item in var.groups : key if !(item == null || try(alltrue([for arn in values(item.resource_arns) : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:([0-9]{12})?:.+$", arn))]), false))])}."
  }
}
