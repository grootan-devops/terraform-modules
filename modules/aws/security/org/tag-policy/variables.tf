variable "application" {
  description = "Application name. First part of the policy name <application>-<environment>-<name> and the Application tag. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, hyphens or underscores."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Policy name part. The policy is named <application>-<environment>-<name>. Letters, digits, hyphens and underscores. Validated, not truncated: the rendered name is at most 128 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 128
    error_message = "The rendered policy name has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 128. Shorten application or name."
  }
}

variable "description" {
  description = "Policy description. Null for none. At most 512 characters."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) <= 512
    error_message = "description must be at most 512 characters."
  }
}

variable "tags" {
  description = "Caller tags merged under the four governance tags (Application, Environment, Name, ManagedBy), which always win. At most 46 distinct keys counting the governance tags. Keys must not start with aws:."
  type        = map(string)
  default     = {}

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} distinct keys with the 4 governance tags. Allowed: at most 46."
  }

  validation {
    condition     = alltrue([for k in keys(var.tags) : !startswith(lower(k), "aws:")])
    error_message = "tags keys must not start with aws: (reserved by AWS)."
  }
}

variable "targets" {
  description = "Attachment targets, keyed by a stable name. Each value is a root ID (r-...), an OU ID (ou-...) or a 12-digit account ID. Empty means the policy is created but not attached."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.targets) : can(regex("^[A-Za-z0-9_-]+$", k))])
    error_message = "targets keys must be letters, digits, hyphens or underscores."
  }

  validation {
    condition     = alltrue([for v in values(var.targets) : can(regex("^(r-[0-9a-z]{4,32}|ou-[0-9a-z]{4,32}-[a-z0-9]{8,32}|[0-9]{12})$", v))])
    error_message = "Each target must be a root ID (r-xxxx), an OU ID (ou-xxxx-xxxxxxxx) or a 12-digit account ID."
  }
}

variable "tag_keys" {
  description = <<-EOT
    Tag keys the policy governs, keyed by the tag key. allowed_values (null for any value, otherwise
    a non-empty list of at most 256 characters each) and enforced_for (default empty) are optional.
    enforced_for is empty by default, so the policy reports non-compliance and blocks nothing. Each
    entry in enforced_for makes AWS block create and update of those resource types when a tag is
    missing or not allowed. Each entry is service:resource, for example ec2:instance.
    At least one key is required. The module adds no keys of its own.
  EOT
  type = map(object({
    allowed_values = optional(list(string), null)
    enforced_for   = optional(list(string), [])
  }))

  validation {
    condition     = length(var.tag_keys) > 0
    error_message = "At least one tag key is required."
  }

  validation {
    condition     = alltrue([for k in keys(var.tag_keys) : length(k) >= 1 && length(k) <= 128 && !startswith(lower(k), "aws:")])
    error_message = "Tag keys must be 1 to 128 characters and must not start with aws:."
  }

  validation {
    condition = alltrue([
      for t in values(var.tag_keys) :
      t.allowed_values == null ? true : (length(t.allowed_values) > 0 && alltrue([for v in t.allowed_values : length(v) <= 256]))
    ])
    error_message = "allowed_values must be null or a non-empty list of values of at most 256 characters each."
  }

  validation {
    condition     = alltrue([for t in values(var.tag_keys) : alltrue([for r in t.enforced_for : can(regex("^[a-z0-9-]+:[A-Za-z0-9*_-]+$", r))])])
    error_message = "enforced_for entries must look like service:resource, for example ec2:instance."
  }
}
