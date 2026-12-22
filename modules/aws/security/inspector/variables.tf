variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag."
  type        = string
  nullable    = false
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or switch depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Instance name. Last part of the rendered name <application>-<environment>-<name>, which prefixes every filter name and sets the Name tag."
  type        = string
  nullable    = false
}

variable "tags" {
  description = "Caller tags for every filter. The mandatory tags (Application, Environment, Name, ManagedBy) merge last and win. The enabler and organization resources take no tags."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(merge(var.tags, { Application = "", Environment = "", Name = "", ManagedBy = "" })) <= 46
    error_message = "tags has ${length(var.tags)} keys. With the four mandatory tags a resource may carry at most 46 module tags (standard 12); remove caller tags."
  }
}

variable "enabler" {
  description = "Amazon Inspector scan enablement for this account and Region. Off by default because scanning is charged per resource. account_ids is the calling account or member accounts associated with this delegated administrator; resource_types is any of EC2, ECR, LAMBDA, LAMBDA_CODE, CODE_REPOSITORY."
  type = object({
    create         = optional(bool, false)
    account_ids    = optional(set(string), [])
    resource_types = optional(set(string), [])
  })
  default  = {}
  nullable = false

  # V1
  validation {
    condition = (
      alltrue([for id in var.enabler.account_ids : can(regex("^[0-9]{12}$", id))]) &&
      length(var.enabler.account_ids) <= 100 &&
      (!var.enabler.create || length(var.enabler.account_ids) > 0)
    )
    error_message = "enabler.account_ids is ${jsonencode(var.enabler.account_ids)}. Each element must be a 12-digit account ID, at most 100 of them, and at least one is required when enabler.create = true."
  }

  # V2
  validation {
    condition = (
      alltrue([for type in var.enabler.resource_types : contains(["EC2", "ECR", "LAMBDA", "LAMBDA_CODE", "CODE_REPOSITORY"], type)]) &&
      (!var.enabler.create || length(var.enabler.resource_types) > 0)
    )
    error_message = "enabler.resource_types is ${jsonencode(var.enabler.resource_types)}. Allowed values: EC2, ECR, LAMBDA, LAMBDA_CODE, CODE_REPOSITORY; at least one is required when enabler.create = true."
  }

  # V3: AWS requires Lambda standard scanning before Lambda code scanning.
  validation {
    condition     = !contains(var.enabler.resource_types, "LAMBDA_CODE") || contains(var.enabler.resource_types, "LAMBDA")
    error_message = "enabler.resource_types is ${jsonencode(var.enabler.resource_types)}. LAMBDA_CODE requires LAMBDA in the same set (Lambda code scanning needs Lambda standard scanning)."
  }
}

variable "organization" {
  description = "Organization setup. delegated_admin_account_id is set only in the management account's instance. auto_enable and member_account_ids are set only in the delegated administrator's instance; the module cannot check the account at plan time."
  type = object({
    delegated_admin_account_id = optional(string, null)
    auto_enable = optional(object({
      ec2             = bool
      ecr             = bool
      code_repository = optional(bool, false)
      lambda          = optional(bool, false)
      lambda_code     = optional(bool, false)
    }), null)
    member_account_ids = optional(set(string), [])
  })
  default  = {}
  nullable = false

  # V4
  validation {
    condition     = var.organization.delegated_admin_account_id == null ? true : can(regex("^[0-9]{12}$", var.organization.delegated_admin_account_id))
    error_message = "organization.delegated_admin_account_id is \"${coalesce(var.organization.delegated_admin_account_id, "null")}\". It must be a 12-digit account ID."
  }

  # V5
  validation {
    condition     = alltrue([for id in var.organization.member_account_ids : can(regex("^[0-9]{12}$", id))])
    error_message = "organization.member_account_ids is ${jsonencode(var.organization.member_account_ids)}. Each element must be a 12-digit account ID."
  }

  # V6: the provider docs require lambda = true when lambda_code = true.
  validation {
    condition     = var.organization.auto_enable == null ? true : (!var.organization.auto_enable.lambda_code || var.organization.auto_enable.lambda)
    error_message = "organization.auto_enable sets lambda_code = true with lambda = false. Lambda code scanning needs Lambda standard scanning; set lambda = true."
  }
}

variable "filters" {
  description = "Inspector finding filters keyed by name. action NONE keeps matching findings visible; SUPPRESS hides them and requires reason. criteria is a typed subset of the provider's filter_criteria; each list takes { comparison = EQUALS | PREFIX | NOT_EQUALS, value }."
  type = map(object({
    action      = optional(string, "NONE")
    description = optional(string, null)
    reason      = optional(string, null)
    criteria = object({
      aws_account_id   = optional(list(object({ comparison = string, value = string })), [])
      resource_id      = optional(list(object({ comparison = string, value = string })), [])
      resource_type    = optional(list(object({ comparison = string, value = string })), [])
      severity         = optional(list(object({ comparison = string, value = string })), [])
      finding_status   = optional(list(object({ comparison = string, value = string })), [])
      finding_type     = optional(list(object({ comparison = string, value = string })), [])
      vulnerability_id = optional(list(object({ comparison = string, value = string })), [])
      title            = optional(list(object({ comparison = string, value = string })), [])
      component_id     = optional(list(object({ comparison = string, value = string })), [])
    })
    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  # V7
  validation {
    condition     = alltrue([for key in keys(var.filters) : can(regex("^[A-Za-z0-9_-]{1,128}$", key))])
    error_message = "filters keys are ${jsonencode(keys(var.filters))}. Each key must match ^[A-Za-z0-9_-]{1,128}$ (letters, digits, underscore, hyphen; no spaces)."
  }

  # V8
  validation {
    condition     = alltrue([for filter in values(var.filters) : contains(["NONE", "SUPPRESS"], filter.action)])
    error_message = "filters actions are ${jsonencode({ for key, filter in var.filters : key => filter.action })}. Allowed values: NONE, SUPPRESS."
  }

  # V9: at least one criterion per filter.
  validation {
    condition     = alltrue([for filter in values(var.filters) : length(flatten([for field, entries in filter.criteria : entries])) > 0])
    error_message = "filters ${jsonencode([for key, filter in var.filters : key if length(flatten([for field, entries in filter.criteria : entries])) == 0])} have no criteria. Each filter needs at least one non-empty criteria list."
  }

  # V9: comparison values from the provider docs (string filter).
  validation {
    condition = alltrue(flatten([
      for filter in values(var.filters) : [
        for field, entries in filter.criteria : [
          for entry in entries : contains(["EQUALS", "PREFIX", "NOT_EQUALS"], entry.comparison)
        ]
      ]
    ]))
    error_message = "filters use comparison values ${jsonencode(distinct(flatten([for filter in values(var.filters) : [for field, entries in filter.criteria : [for entry in entries : entry.comparison]]])))}. Allowed values: EQUALS, PREFIX, NOT_EQUALS."
  }

  # V9: Inspector API FilterCriteria allows 1 to 10 entries per field and StringFilter values of
  # 1 to 1024 characters.
  validation {
    condition = alltrue(flatten([
      for filter in values(var.filters) : [
        for field, entries in filter.criteria : concat(
          [length(entries) <= 10],
          [for entry in entries : length(entry.value) >= 1 && length(entry.value) <= 1024],
        )
      ]
    ]))
    error_message = "A filters criteria list has more than 10 entries or a value outside 1 to 1024 characters. Inspector allows at most 10 entries per criteria field and values of 1 to 1024 characters."
  }

  # V10: a suppression rule records why it hides findings.
  validation {
    condition     = alltrue([for filter in values(var.filters) : filter.action != "SUPPRESS" || try(length(trimspace(filter.reason)) > 0, false)])
    error_message = "filters ${jsonencode([for key, filter in var.filters : key if filter.action == "SUPPRESS" && try(length(trimspace(filter.reason)) == 0, true)])} set action = \"SUPPRESS\" without reason. A SUPPRESS filter requires a non-empty reason."
  }

  # Inspector API CreateFilter: description and reason are 1 to 512 characters.
  validation {
    condition = alltrue(flatten([
      for filter in values(var.filters) : [
        for text in [filter.description, filter.reason] : text == null ? true : (length(text) >= 1 && length(text) <= 512)
      ]
    ]))
    error_message = "filters ${jsonencode([for key, filter in var.filters : key if anytrue([for text in [filter.description, filter.reason] : text == null ? false : (length(text) < 1 || length(text) > 512)])])} have a description or reason outside 1 to 512 characters."
  }

  # V11: the filter name <application>-<environment>-<name>-<key> follows the Inspector API rule
  # (3 to 64 characters: letters, digits, dot, underscore, hyphen).
  validation {
    condition     = alltrue([for key in keys(var.filters) : can(regex("^[A-Za-z0-9._-]{3,64}$", "${var.application}-${var.environment}-${var.name}-${key}"))])
    error_message = "Filter names ${jsonencode([for key in keys(var.filters) : "${var.application}-${var.environment}-${var.name}-${key}" if !can(regex("^[A-Za-z0-9._-]{3,64}$", "${var.application}-${var.environment}-${var.name}-${key}"))])} are invalid. A filter name <application>-<environment>-<name>-<key> must be 3 to 64 characters of letters, digits, dot, underscore or hyphen; shorten name or the key."
  }

  # Standard 12: at most 46 module tags per filter (caller, per-filter and mandatory tags together).
  validation {
    condition     = alltrue([for filter in values(var.filters) : length(merge(var.tags, filter.tags, { Application = "", Environment = "", Name = "", ManagedBy = "" })) <= 46])
    error_message = "filters ${jsonencode([for key, filter in var.filters : key if length(merge(var.tags, filter.tags, { Application = "", Environment = "", Name = "", ManagedBy = "" })) > 46])} carry more than 46 tags with tags, their own tags and the four mandatory tags. Remove caller tags."
  }
}
