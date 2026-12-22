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
  description = "Short name of this Resource Explorer stack. Renders the base name application-environment-name, used in the Name tag."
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
  description = "Caller tags merged into the index and every view. The mandatory tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags plus the four mandatory tags must be 46 keys or fewer. Got ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))}."
  }
}

variable "index" {
  description = "Resource Explorer index for this Region. type is LOCAL (default) or AGGREGATOR. Only one Region per account may hold the AGGREGATOR index; the module cannot check other Regions."
  type = object({
    type = optional(string, "LOCAL")
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["LOCAL", "AGGREGATOR"], var.index.type)
    error_message = "index.type must be LOCAL or AGGREGATOR. Got \"${coalesce(var.index.type, "null")}\"."
  }
}

variable "views" {
  description = "Resource Explorer views keyed by view name. filters is a search query string of at most 2048 characters; included_properties accepts only \"tags\"; scope is an account root, OU or organization ARN (null means this account). At most one view may set default_view = true."
  type = map(object({
    default_view        = optional(bool, false)
    filters             = optional(string, null)
    included_properties = optional(set(string), [])
    scope               = optional(string, null)
    tags                = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.views) : can(regex("^[A-Za-z0-9-]{1,64}$", key))])
    error_message = "views keys (the view name) must be 1 to 64 letters, digits or hyphens. Got [${join(", ", keys(var.views))}]."
  }

  validation {
    condition     = alltrue([for view in values(var.views) : view.filters == null ? true : length(trimspace(view.filters)) > 0])
    error_message = "views.*.filters must be a non-empty search query string when set. Empty in [${join(", ", [for key, view in var.views : key if try(length(trimspace(view.filters)) == 0, false)])}]."
  }

  # SearchFilter.FilterString is at most 2048 characters (CreateView API reference).
  validation {
    condition     = alltrue([for view in values(var.views) : view.filters == null ? true : length(view.filters) <= 2048])
    error_message = "views.*.filters must be at most 2048 characters. Too long in [${join(", ", [for key, view in var.views : "${key} (${length(view.filters)})" if view.filters == null ? false : length(view.filters) > 2048])}]."
  }

  validation {
    condition     = alltrue(flatten([for view in values(var.views) : [for property in view.included_properties : property == "tags"]]))
    error_message = "views.*.included_properties accepts only \"tags\". Got [${join(", ", flatten([for key, view in var.views : [for property in view.included_properties : "${key}: ${property}"]]))}]."
  }

  validation {
    condition = alltrue([
      for view in values(var.views) : view.scope == null ? true : anytrue([
        can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:root$", view.scope)),
        can(regex("^arn:aws[a-z-]*:organizations::[0-9]{12}:ou/o-[a-z0-9]{10,32}/ou-[0-9a-z]{4,32}-[a-z0-9]{8,32}$", view.scope)),
        can(regex("^arn:aws[a-z-]*:organizations::[0-9]{12}:organization/o-[a-z0-9]{10,32}$", view.scope)),
      ])
    ])
    error_message = "views.*.scope must be an account root ARN (arn:<partition>:iam::<account>:root), an OU ARN (arn:<partition>:organizations::<account>:ou/o-<id>/ou-<4 to 32>-<8 to 32>) or an organization ARN (arn:<partition>:organizations::<account>:organization/o-<id>). Got [${join(", ", [for key, view in var.views : "${key}=${view.scope}" if view.scope != null])}]."
  }

  validation {
    condition     = length([for view in values(var.views) : view if view.default_view]) <= 1
    error_message = "At most one view may set default_view = true (the default view is per Region). Got [${join(", ", [for key, view in var.views : key if view.default_view])}]."
  }

  validation {
    condition = alltrue([
      for view in values(var.views) : length(setunion(keys(var.tags), keys(view.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    ])
    error_message = "tags plus views.*.tags plus the four mandatory tags must be 46 keys or fewer per view. Too many in [${join(", ", [for key, view in var.views : key if length(setunion(keys(var.tags), keys(view.tags), ["Application", "Environment", "Name", "ManagedBy"])) > 46])}]."
  }
}
