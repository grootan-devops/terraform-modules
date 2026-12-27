variable "application" {
  description = "First part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and -. Got \"${var.application}\"."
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
    condition     = can(regex("^[A-Za-z0-9-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 62
    error_message = "The rendered name <application>-<environment>-<name> must be at most 62 characters, because the name of a view has at most 64 with its key. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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

variable "index_type" {
  description = "Index of the Region of the provider: LOCAL for this Region only, AGGREGATOR to search all Regions here, or null when an index exists already or for views only. An account has one AGGREGATOR."
  type        = string
  default     = "LOCAL"

  validation {
    condition     = var.index_type == null || try(contains(["LOCAL", "AGGREGATOR"], var.index_type), false)
    error_message = "index_type must be LOCAL, AGGREGATOR or null. Got \"${coalesce(var.index_type, "null")}\"."
  }
}

variable "other_regions" {
  description = "More Regions that get a LOCAL index, so that the AGGREGATOR finds their resources. Needs no other provider."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for region in var.other_regions : try(can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region)), false)])
    error_message = "other_regions must be Region names such as eu-west-1. Got: ${join(", ", [for region in var.other_regions : coalesce(region, "null")])}."
  }
}

variable "views" {
  description = "Saved searches, by label. filter limits what the view finds, such as service:ec2 tag:Environment=prod. include_tags allows searching by tags, and a filter by tags needs it. scope is the ARN of the organization, an OU or an account, only in the management account or delegated administrator; null is this account. A change of scope makes a new view. default = true makes it the default view of the Region."
  type = map(object({
    filter       = optional(string, null)
    include_tags = optional(bool, true)
    scope        = optional(string, null)
    default      = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.views) <= 10
    error_message = "views allows at most 10 entries: AWS allows 10 views in a Region. Got ${length(var.views)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.views) : can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 64])
    error_message = "views keys take lowercase letters, digits and -, and <application>-<environment>-<name>-<key> must be at most 64 characters. Invalid keys: ${join(", ", [for key in keys(var.views) : key if !(can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 64)])}."
  }

  validation {
    condition     = alltrue([for item in values(var.views) : item != null])
    error_message = "views entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, item in var.views : key if item == null])}."
  }

  validation {
    condition     = alltrue([for key, item in var.views : item == null || try(item.filter == null || (length(trimspace(item.filter)) > 0 && length(item.filter) <= 2048), false)])
    error_message = "views filter must have 1 to 2,048 characters. Leave it out to find everything. Invalid keys: ${join(", ", [for key, item in var.views : key if !(item == null || try(item.filter == null || (length(trimspace(item.filter)) > 0 && length(item.filter) <= 2048), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.views : item == null || try(item.include_tags || item.filter == null || !can(regex("(^|\\s)-?tag(\\.key|\\.value)?:", item.filter)), false)])
    error_message = "views filter with tag:, tag.key: or tag.value: needs include_tags = true. Invalid keys: ${join(", ", [for key, item in var.views : key if !(item == null || try(item.include_tags || item.filter == null || !can(regex("(^|\\s)-?tag(\\.key|\\.value)?:", item.filter)), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.views : item == null || try(item.scope == null || can(regex("^arn:aws[a-z-]*:(organizations::[0-9]{12}:(organization/o-[a-z0-9]{10,32}|ou/o-[a-z0-9]{10,32}/ou-[a-z0-9]{4,32}-[a-z0-9]{8,32})|iam::[0-9]{12}:root)$", item.scope)), false)])
    error_message = "views scope must be the ARN of an organization, an OU, or an account (arn:aws:iam::<account>:root). Invalid keys: ${join(", ", [for key, item in var.views : key if !(item == null || try(item.scope == null || can(regex("^arn:aws[a-z-]*:(organizations::[0-9]{12}:(organization/o-[a-z0-9]{10,32}|ou/o-[a-z0-9]{10,32}/ou-[a-z0-9]{4,32}-[a-z0-9]{8,32})|iam::[0-9]{12}:root)$", item.scope)), false))])}."
  }

  validation {
    condition     = length([for view in values(var.views) : true if try(view.default, false)]) <= 1
    error_message = "Only one view can be the default of the Region. default is true in: ${join(", ", [for key, view in var.views : key if try(view.default, false)])}."
  }
}
