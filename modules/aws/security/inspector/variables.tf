variable "application" {
  description = "First part of the filter names and Name tags <application>-<environment>-<name>-<key>."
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
  description = "Last part of the filter names and Name tags <application>-<environment>-<name>-<key>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 62
    error_message = "The rendered name <application>-<environment>-<name> must be at most 62 characters, because a filter name has at most 64. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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

variable "delegated_admin_account_id" {
  description = "Account that manages Amazon Inspector for the organization. Set it only in a call that runs in the management account. null leaves it alone."
  type        = string
  default     = null

  validation {
    condition     = var.delegated_admin_account_id == null || can(regex("^[0-9]{12}$", var.delegated_admin_account_id))
    error_message = "delegated_admin_account_id must be a 12-digit account ID. Got \"${coalesce(var.delegated_admin_account_id, "null")}\"."
  }
}

variable "scan_types" {
  description = "What Inspector scans in this account: EC2, ECR, LAMBDA, LAMBDA_CODE, CODE_REPOSITORY. An empty set scans nothing."
  type        = set(string)
  default     = ["EC2", "ECR", "LAMBDA"]
  nullable    = false

  validation {
    condition     = length(setsubtract(var.scan_types, ["EC2", "ECR", "LAMBDA", "LAMBDA_CODE", "CODE_REPOSITORY"])) == 0
    error_message = "scan_types must be EC2, ECR, LAMBDA, LAMBDA_CODE or CODE_REPOSITORY. Got: ${join(", ", [for type in var.scan_types : coalesce(type, "null")])}."
  }

  validation {
    condition     = !contains(var.scan_types, "LAMBDA_CODE") || contains(var.scan_types, "LAMBDA")
    error_message = "scan_types needs LAMBDA when it has LAMBDA_CODE. Got: ${join(", ", [for type in var.scan_types : coalesce(type, "null")])}."
  }
}

variable "members" {
  description = "Member accounts to scan: account ID to scan types. Set it only in the delegated administrator account. An empty set adds the account without scanning it."
  type        = map(set(string))
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.members) : can(regex("^[0-9]{12}$", key))])
    error_message = "members keys must be 12-digit account IDs. Invalid keys: ${join(", ", [for key in keys(var.members) : key if !can(regex("^[0-9]{12}$", key))])}."
  }

  validation {
    condition     = alltrue([for types in values(var.members) : types != null])
    error_message = "members entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, types in var.members : key if types == null])}."
  }

  validation {
    condition     = alltrue([for key, types in var.members : types == null || try(length(setsubtract(types, ["EC2", "ECR", "LAMBDA", "LAMBDA_CODE", "CODE_REPOSITORY"])) == 0, false)])
    error_message = "members values must be EC2, ECR, LAMBDA, LAMBDA_CODE or CODE_REPOSITORY. Invalid keys: ${join(", ", [for key, types in var.members : key if !(types == null || try(length(setsubtract(types, ["EC2", "ECR", "LAMBDA", "LAMBDA_CODE", "CODE_REPOSITORY"])) == 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, types in var.members : types == null || try(!contains(types, "LAMBDA_CODE") || contains(types, "LAMBDA"), false)])
    error_message = "members need LAMBDA when they have LAMBDA_CODE. Invalid keys: ${join(", ", [for key, types in var.members : key if !(types == null || try(!contains(types, "LAMBDA_CODE") || contains(types, "LAMBDA"), false))])}."
  }

  validation {
    condition     = length(var.members) == 0 || length(var.scan_types) > 0
    error_message = "members need scan_types: Inspector must be on in the administrator account first. Got ${length(var.members)} members and no scan_types."
  }
}

variable "new_account_scan_types" {
  description = "What Inspector scans in accounts that join the organization later. Set it only in the delegated administrator account. An empty set scans nothing; null leaves the setting alone."
  type        = set(string)
  default     = null

  validation {
    condition     = var.new_account_scan_types == null || try(length(setsubtract(var.new_account_scan_types, ["EC2", "ECR", "LAMBDA", "LAMBDA_CODE", "CODE_REPOSITORY"])) == 0, false)
    error_message = "new_account_scan_types must be EC2, ECR, LAMBDA, LAMBDA_CODE or CODE_REPOSITORY. Got: ${join(", ", [for type in coalesce(var.new_account_scan_types, []) : coalesce(type, "null")])}."
  }

  validation {
    condition     = var.new_account_scan_types == null || try(!contains(var.new_account_scan_types, "LAMBDA_CODE") || contains(var.new_account_scan_types, "LAMBDA"), false)
    error_message = "new_account_scan_types needs LAMBDA when it has LAMBDA_CODE. Got: ${join(", ", [for type in coalesce(var.new_account_scan_types, []) : coalesce(type, "null")])}."
  }

  validation {
    condition     = var.new_account_scan_types == null || length(var.scan_types) > 0
    error_message = "new_account_scan_types needs scan_types: Inspector must be on in the administrator account first."
  }
}

variable "filters" {
  description = "Saved filters and suppression rules. Per label: suppress = true hides the findings and needs a reason; match maps a field to its rules; packages match vulnerable packages. Values of one field are combined with OR, fields with AND."
  type = map(object({
    description = optional(string, null)
    reason      = optional(string, null)
    suppress    = optional(bool, false)
    match = optional(map(list(object({
      comparison = optional(string, "EQUALS")
      value      = optional(string, null)
      key        = optional(string, null)
      min        = optional(number, null)
      max        = optional(number, null)
      start      = optional(string, null)
      end        = optional(string, null)
    }))), {})
    packages = optional(list(object({
      name                    = optional(string, null)
      version                 = optional(string, null)
      release                 = optional(string, null)
      epoch                   = optional(number, null)
      architecture            = optional(string, null)
      file_path               = optional(string, null)
      source_lambda_layer_arn = optional(string, null)
      source_layer_hash       = optional(string, null)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.filters) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "filters keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.filters) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for filter in values(var.filters) : filter != null])
    error_message = "filters entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, filter in var.filters : key if filter == null])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.filters) : length(var.application) + length(var.environment) + length(var.name) + length(key) + 3 <= 64])
    error_message = "filters names <application>-<environment>-<name>-<key> must be at most 64 characters. Too long: ${join(", ", [for key in keys(var.filters) : key if length(var.application) + length(var.environment) + length(var.name) + length(key) + 3 > 64])}."
  }

  validation {
    condition     = alltrue([for key, filter in var.filters : filter == null || try((filter.description == null || try(length(filter.description) >= 1 && length(filter.description) <= 512, false)) && (filter.reason == null || try(length(filter.reason) >= 1 && length(filter.reason) <= 512, false)), false)])
    error_message = "filters[*].description and reason must be 1 to 512 characters. Invalid keys: ${join(", ", [for key, filter in var.filters : key if !(filter == null || try((filter.description == null || try(length(filter.description) >= 1 && length(filter.description) <= 512, false)) && (filter.reason == null || try(length(filter.reason) >= 1 && length(filter.reason) <= 512, false)), false))])}."
  }

  validation {
    condition     = alltrue([for key, filter in var.filters : filter == null || try(filter.suppress == false || length(trimspace(filter.reason)) > 0, false)])
    error_message = "filters[*].reason is required when suppress is true, so that everybody can see why findings are hidden. Invalid keys: ${join(", ", [for key, filter in var.filters : key if !(filter == null || try(filter.suppress == false || length(trimspace(filter.reason)) > 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, filter in var.filters : filter == null || try(length(filter.match) + length(filter.packages) > 0, false)])
    error_message = "filters[*] need at least one entry in match or packages. Invalid keys: ${join(", ", [for key, filter in var.filters : key if !(filter == null || try(length(filter.match) + length(filter.packages) > 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, filter in var.filters : filter == null || try(length(setsubtract(keys(filter.match), concat(local.string_fields, local.number_fields, local.date_fields, ["port_range", "resource_tags"]))) == 0, false)])
    error_message = "filters[*].match has an unknown field. See the README for the names. Invalid keys: ${join(", ", [for key, filter in var.filters : key if !(filter == null || try(length(setsubtract(keys(filter.match), concat(local.string_fields, local.number_fields, local.date_fields, ["port_range", "resource_tags"]))) == 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, filter in var.filters : filter == null || try(alltrue([for rules in values(filter.match) : length(rules) >= 1 && length(rules) <= 10]) && length(filter.packages) <= 10, false)])
    error_message = "filters[*].match must have 1 to 10 entries for each field, and packages at most 10. Invalid keys: ${join(", ", [for key, filter in var.filters : key if !(filter == null || try(alltrue([for rules in values(filter.match) : length(rules) >= 1 && length(rules) <= 10]) && length(filter.packages) <= 10, false))])}."
  }

  validation {
    condition     = alltrue([for key, filter in var.filters : filter == null || try(alltrue([for field, rules in filter.match : alltrue([for rule in rules : !contains(local.string_fields, field) || contains(["EQUALS", "PREFIX", "NOT_EQUALS"], rule.comparison) && length(rule.value) >= 1 && length(rule.value) <= 1024])]), false)])
    error_message = "filters[*].match text fields need value, 1 to 1,024 characters, and comparison EQUALS, PREFIX or NOT_EQUALS. Invalid keys: ${join(", ", [for key, filter in var.filters : key if !(filter == null || try(alltrue([for field, rules in filter.match : alltrue([for rule in rules : !contains(local.string_fields, field) || contains(["EQUALS", "PREFIX", "NOT_EQUALS"], rule.comparison) && length(rule.value) >= 1 && length(rule.value) <= 1024])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, filter in var.filters : filter == null || try(alltrue([for rule in lookup(filter.match, "resource_tags", []) : rule.comparison == "EQUALS" && length(rule.key) >= 1 && length(rule.value) >= 0]), false)])
    error_message = "filters[*].match.resource_tags needs key and value, and allows only comparison EQUALS. Invalid keys: ${join(", ", [for key, filter in var.filters : key if !(filter == null || try(alltrue([for rule in lookup(filter.match, "resource_tags", []) : rule.comparison == "EQUALS" && length(rule.key) >= 1 && length(rule.value) >= 0]), false))])}."
  }

  validation {
    condition     = alltrue([for key, filter in var.filters : filter == null || try(alltrue([for field, rules in filter.match : alltrue([for rule in rules : !contains(concat(local.number_fields, ["port_range"]), field) || rule.min <= rule.max])]), false)])
    error_message = "filters[*].match number fields and port_range need min and max, with min not above max. Invalid keys: ${join(", ", [for key, filter in var.filters : key if !(filter == null || try(alltrue([for field, rules in filter.match : alltrue([for rule in rules : !contains(concat(local.number_fields, ["port_range"]), field) || rule.min <= rule.max])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, filter in var.filters : filter == null || try(alltrue([for field, rules in filter.match : alltrue([for rule in rules : !contains(local.date_fields, field) || (rule.start != null || rule.end != null) && (rule.start == null || can(formatdate("YYYY", rule.start))) && (rule.end == null || can(formatdate("YYYY", rule.end)))])]), false)])
    error_message = "filters[*].match date fields need start, end or both, such as 2026-01-31T00:00:00Z. Invalid keys: ${join(", ", [for key, filter in var.filters : key if !(filter == null || try(alltrue([for field, rules in filter.match : alltrue([for rule in rules : !contains(local.date_fields, field) || (rule.start != null || rule.end != null) && (rule.start == null || can(formatdate("YYYY", rule.start))) && (rule.end == null || can(formatdate("YYYY", rule.end)))])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, filter in var.filters : filter == null || try(alltrue([for package in filter.packages : length([for value in values(package) : value if value != null]) > 0]), false)])
    error_message = "filters[*].packages entries must set at least one field. Invalid keys: ${join(", ", [for key, filter in var.filters : key if !(filter == null || try(alltrue([for package in filter.packages : length([for value in values(package) : value if value != null]) > 0]), false))])}."
  }
}

variable "cis_scans" {
  description = "Repeated checks of the operating system of EC2 instances against the CIS Benchmarks, by a label. PAID for each instance and run, also in the free trial. instance_tags chooses the instances: a tag key to its values. level 1 (default) has the basic settings, 2 also the strict ones. every: week (default), day or month; on_weekdays, SUNDAY without it, for week, and only one for month; time and time_zone. accounts: SELF (default), or in the administrator account ALL_ACCOUNTS or account IDs. A change of accounts, instance_tags or on_weekdays makes the scan again."
  type = map(object({
    instance_tags = map(set(string))
    level         = optional(number, 1)
    every         = optional(string, "week")
    on_weekdays   = optional(set(string), null)
    time          = optional(string, "03:00")
    time_zone     = optional(string, "UTC")
    accounts      = optional(set(string), ["SELF"])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, scan in var.cis_scans : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))]) == 0
    error_message = "cis_scans keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key, scan in var.cis_scans : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = length([for key, scan in var.cis_scans : key if !try(length(scan.instance_tags) >= 1 && length(scan.instance_tags) <= 5 && alltrue([for tag, values in scan.instance_tags : can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=@-]{1,128}$", tag)) && length(values) >= 1 && length(values) <= 5 && alltrue([for value in values : length(value) >= 1 && length(value) <= 256])]), false)]) == 0
    error_message = "cis_scans[*].instance_tags needs 1 to 5 tag keys with letters, digits, spaces and _ . : / = @ -, each with 1 to 5 values of 1 to 256 characters. Invalid keys: ${join(", ", [for key, scan in var.cis_scans : key if !try(length(scan.instance_tags) >= 1 && length(scan.instance_tags) <= 5 && alltrue([for tag, values in scan.instance_tags : can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=@-]{1,128}$", tag)) && length(values) >= 1 && length(values) <= 5 && alltrue([for value in values : length(value) >= 1 && length(value) <= 256])]), false)])}."
  }

  validation {
    condition     = length([for key, scan in var.cis_scans : key if !try(contains([1, 2], scan.level), false)]) == 0
    error_message = "cis_scans[*].level must be 1 or 2. Invalid keys: ${join(", ", [for key, scan in var.cis_scans : key if !try(contains([1, 2], scan.level), false)])}."
  }

  validation {
    condition     = length([for key, scan in var.cis_scans : key if !try(contains(["day", "week", "month"], scan.every), false)]) == 0
    error_message = "cis_scans[*].every must be day, week or month. Invalid keys: ${join(", ", [for key, scan in var.cis_scans : key if !try(contains(["day", "week", "month"], scan.every), false)])}."
  }

  validation {
    condition     = length([for key, scan in var.cis_scans : key if !(scan.on_weekdays == null ? true : try(scan.every != "day" && length(scan.on_weekdays) >= 1 && (scan.every == "week" || length(scan.on_weekdays) == 1) && length(setsubtract(scan.on_weekdays, ["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY", "SUNDAY"])) == 0, false))]) == 0
    error_message = "cis_scans[*].on_weekdays must be names such as MONDAY: one or more with every = week, one with month, and none with day. Invalid keys: ${join(", ", [for key, scan in var.cis_scans : key if !(scan.on_weekdays == null ? true : try(scan.every != "day" && length(scan.on_weekdays) >= 1 && (scan.every == "week" || length(scan.on_weekdays) == 1) && length(setsubtract(scan.on_weekdays, ["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY", "SUNDAY"])) == 0, false))])}."
  }

  validation {
    condition     = length([for key, scan in var.cis_scans : key if !can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", scan.time)) || !can(regex("^[A-Za-z0-9_+/-]{1,50}$", scan.time_zone))]) == 0
    error_message = "cis_scans[*].time must be such as 03:00, and time_zone a name such as UTC or Europe/Berlin. Invalid keys: ${join(", ", [for key, scan in var.cis_scans : key if !can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", scan.time)) || !can(regex("^[A-Za-z0-9_+/-]{1,50}$", scan.time_zone))])}."
  }

  validation {
    condition     = length([for key, scan in var.cis_scans : key if !try(length(scan.accounts) >= 1 && length(scan.accounts) <= 10000 && alltrue([for account in scan.accounts : can(regex("^([0-9]{12}|ALL_ACCOUNTS|SELF)$", account))]) && (length(scan.accounts) == 1 || length(setintersection(scan.accounts, ["ALL_ACCOUNTS", "SELF"])) == 0), false)]) == 0
    error_message = "cis_scans[*].accounts must be only SELF, only ALL_ACCOUNTS, or up to 10,000 account IDs. Invalid keys: ${join(", ", [for key, scan in var.cis_scans : key if !try(length(scan.accounts) >= 1 && length(scan.accounts) <= 10000 && alltrue([for account in scan.accounts : can(regex("^([0-9]{12}|ALL_ACCOUNTS|SELF)$", account))]) && (length(scan.accounts) == 1 || length(setintersection(scan.accounts, ["ALL_ACCOUNTS", "SELF"])) == 0), false)])}."
  }

  validation {
    condition     = length(var.cis_scans) == 0 || alltrue([for key, value in var.tags : length(key) >= 2 && length(key) <= 127 && try(length(value) >= 1 && length(value) <= 255, false)])
    error_message = "With cis_scans every key in tags needs 2 to 127 characters and every value 1 to 255. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(length(key) >= 2 && length(key) <= 127 && try(length(value) >= 1 && length(value) <= 255, false))])}."
  }
}
