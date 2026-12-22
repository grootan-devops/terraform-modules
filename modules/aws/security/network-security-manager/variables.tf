variable "application" {
  description = "Application name. First part of every object name <application>-<environment>-<key> and the Application tag. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, hyphens or underscores."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. Part of every object name."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "scopes" {
  description = "Scopes keyed by name part. Each value: vpc_arns (non-empty set of VPC ARNs, for example module.vpc.arn), resource_type (default AWS::EC2::VPC), optional account_ids and organizational_units (both sets; empty means every account in the organization), and description."
  type = map(object({
    vpc_arns             = set(string)
    resource_type        = optional(string, "AWS::EC2::VPC")
    account_ids          = optional(set(string), [])
    organizational_units = optional(set(string), [])
    description          = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, s in var.scopes : length(s.vpc_arns) > 0])
    error_message = "Every scope needs at least one VPC ARN in vpc_arns."
  }

  validation {
    condition     = alltrue(flatten([for key, s in var.scopes : [for arn in s.vpc_arns : can(regex("^arn:aws[a-z-]*:ec2:[a-z0-9-]+:[0-9]{12}:vpc/vpc-[0-9a-f]{8,17}$", arn))]]))
    error_message = "Every vpc_arns entry must be a VPC ARN arn:<partition>:ec2:<region>:<12-digit account>:vpc/vpc-<id>."
  }

  validation {
    condition     = alltrue(flatten([for key, s in var.scopes : [for id in s.account_ids : can(regex("^[0-9]{12}$", id))]]))
    error_message = "Every scope account_ids entry must be a 12-digit AWS account ID."
  }

  validation {
    condition     = alltrue(flatten([for key, s in var.scopes : [for ou in s.organizational_units : can(regex("^(r-[0-9a-z]{4,32}|ou-[0-9a-z]{4,32}-[a-z0-9]{8,32})$", ou))]]))
    error_message = "Every scope organizational_units entry must be a root ID (r-...) or organizational unit ID (ou-...)."
  }

  validation {
    condition     = alltrue([for key, s in var.scopes : can(regex("^AWS::[A-Za-z0-9]+::[A-Za-z0-9]+$", s.resource_type))])
    error_message = "resource_type must look like AWS::EC2::VPC (the CloudFormation resource type form)."
  }

  validation {
    condition     = alltrue([for key in keys(var.scopes) : can(regex("^[A-Za-z0-9_-]{1,40}$", key))])
    error_message = "scopes keys must be letters, digits, hyphens or underscores, at most 40 characters."
  }
}

variable "rules" {
  description = "Network Security Manager rules keyed by name part. Each value: firewall_type, type, configuration (the rule body, passed through unchanged), and description. The enumerations for firewall_type and type are not validated beyond non-empty; check them against the AWS user guide."
  type = map(object({
    firewall_type = string
    type          = string
    configuration = string
    description   = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, r in var.rules : r.firewall_type != "" && r.type != "" && r.configuration != ""])
    error_message = "Every rule needs non-empty firewall_type, type and configuration."
  }

  validation {
    condition     = alltrue([for key in keys(var.rules) : can(regex("^[A-Za-z0-9_-]{1,40}$", key))])
    error_message = "rules keys must be letters, digits, hyphens or underscores, at most 40 characters."
  }
}

variable "templates" {
  description = "Templates keyed by name part. Each value: firewall_type, rule_keys (non-empty set of keys of rules; checked by a precondition), and description."
  type = map(object({
    firewall_type = string
    rule_keys     = set(string)
    description   = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, t in var.templates : length(t.rule_keys) > 0])
    error_message = "Every template needs at least one rule key in rule_keys."
  }
}

variable "policies" {
  description = "Policies keyed by name part. Each value: firewall_type, priority (whole number, at least 1), description, remediation_enabled and resources_clean_up (both default false), and exactly one of template_key (a key of templates) or rule_key (a key of rules)."
  type = map(object({
    firewall_type       = string
    priority            = number
    description         = optional(string)
    remediation_enabled = optional(bool, false)
    resources_clean_up  = optional(bool, false)
    template_key        = optional(string)
    rule_key            = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, p in var.policies : (p.template_key == null) != (p.rule_key == null)])
    error_message = "Each policy needs exactly one of template_key or rule_key."
  }

  validation {
    condition     = alltrue([for key, p in var.policies : p.priority >= 1 && floor(p.priority) == p.priority])
    error_message = "A policy priority must be a whole number of at least 1."
  }
}

variable "deployments" {
  description = "Deployments keyed by name part. Each value: scope (key of scopes), policies (non-empty set of keys of policies), description, and enable_cross_account_visibility (default false; turning it on exposes deployment data across the organization)."
  type = map(object({
    scope                           = string
    policies                        = set(string)
    description                     = optional(string)
    enable_cross_account_visibility = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, d in var.deployments : length(d.policies) > 0])
    error_message = "Every deployment needs at least one policy key in policies."
  }
}

variable "tags" {
  description = "Caller tags merged under the governance tags on every object. At most 46. Provider default_tags count against the same 50-tag AWS limit."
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
