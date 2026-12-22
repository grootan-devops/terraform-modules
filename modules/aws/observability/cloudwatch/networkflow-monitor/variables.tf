variable "application" {
  description = "Application label, part of the rendered name application-environment-name and the Application tag. Non-empty; letters, digits and _ + = . @ - only."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ + = . @ -. Got \"${var.application}\"."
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
  description = "Component name, part of the rendered name application-environment-name (the monitor name). Non-empty; letters, digits and _ + = . @ - only. The rendered name is at most 255 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.name)) && length(var.application) + length(var.environment) + length(var.name) + 2 <= 255
    error_message = "name must be non-empty, contain only letters, digits and _ + = . @ -, and keep the rendered name at most 255 characters. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Additional tags. At most 46 entries. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries. Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case."
  }
}

variable "scope_arn" {
  description = "ARN of the VPC or subnet the monitor covers, for example arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0abc. Required; the module never builds an account-wide monitor."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:ec2:[a-z0-9-]+:[0-9]{12}:(vpc|subnet)/(vpc|subnet)-[0-9a-f]+$", var.scope_arn))
    error_message = "scope_arn must be a VPC or subnet ARN (arn:<partition>:ec2:<region>:<account>:vpc/vpc-... or subnet/subnet-...). Got \"${var.scope_arn}\"."
  }
}

variable "local_resources" {
  description = "Local resources to include in flow monitoring: list of { type, identifier }. type is an AWS resource type such as AWS::EC2::Subnet; identifier is the resource ARN. Empty list uses the provider default."
  type = list(object({
    type       = string
    identifier = string
  }))
  default  = []
  nullable = false

  validation {
    condition     = alltrue([for r in var.local_resources : startswith(r.type, "AWS::") && length(r.identifier) > 0])
    error_message = "Each local_resources entry needs a type starting with AWS:: and a non-empty identifier."
  }
}

variable "remote_resources" {
  description = "Remote resources to include in flow monitoring: list of { type, identifier }, same shape as local_resources. Empty list uses the provider default."
  type = list(object({
    type       = string
    identifier = string
  }))
  default  = []
  nullable = false

  validation {
    condition     = alltrue([for r in var.remote_resources : startswith(r.type, "AWS::") && length(r.identifier) > 0])
    error_message = "Each remote_resources entry needs a type starting with AWS:: and a non-empty identifier."
  }
}

