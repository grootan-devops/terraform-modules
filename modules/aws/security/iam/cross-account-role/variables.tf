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
  description = "Component name. The role is named <application>-<environment>-<name>, truncated with a hash above 64 characters. Non-empty; letters, digits and _ + = . @ - only."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ + = . @ -. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Additional tags for the role. At most 46 entries; keys 1 to 128 and values 0 to 256 characters; keys must not start with aws: in any case and must not differ only by case from a governance tag (Application, Environment, Name, ManagedBy). Governance tags are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (an IAM role takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case. Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }

  validation {
    condition     = length(distinct([for key in keys(var.tags) : lower(key)])) == length(var.tags)
    error_message = "tags keys must be unique ignoring case (IAM tag keys are not case-sensitive). Got: ${join(", ", keys(var.tags))}."
  }
}

variable "trust" {
  description = "Who may assume the role. account_ids lists 12-digit AWS account IDs. org_id (o-...) allows every account in an AWS Organization (aws:PrincipalOrgID). At least one is required. external_id is rendered as sts:ExternalId; it is required when third_party is true (a party outside your organization). require_mfa requires MFA for the assumed session."
  type = object({
    account_ids = optional(list(string), [])
    org_id      = optional(string, null)
    external_id = optional(string, null)
    third_party = optional(bool, false)
    require_mfa = optional(bool, false)
  })
  nullable = false

  validation {
    condition     = length(var.trust.account_ids) > 0 || var.trust.org_id != null
    error_message = "trust needs at least one principal: trust.account_ids (12-digit account IDs), trust.org_id (o-...), or both. A role with no trusted principal is not allowed."
  }

  validation {
    condition     = alltrue([for id in var.trust.account_ids : can(regex("^[0-9]{12}$", id))])
    error_message = "trust.account_ids must be 12-digit AWS account IDs. Invalid: ${jsonencode([for id in var.trust.account_ids : id if !can(regex("^[0-9]{12}$", id))])}."
  }

  validation {
    condition     = var.trust.org_id == null || can(regex("^o-[a-z0-9]{10,32}$", var.trust.org_id))
    error_message = "trust.org_id \"${coalesce(var.trust.org_id, "null")}\" must be an AWS Organizations ID such as o-a1b2c3d4e5 (o- followed by 10 to 32 lowercase letters or digits)."
  }

  validation {
    condition     = var.trust.external_id == null || (length(var.trust.external_id) >= 2 && length(var.trust.external_id) <= 1224 && can(regex("^[A-Za-z0-9_+=,.@:/-]+$", var.trust.external_id)))
    error_message = "trust.external_id must be 2 to 1224 characters of letters, digits and _ + = , . @ : / -."
  }

  validation {
    condition     = !var.trust.third_party || var.trust.external_id != null
    error_message = "trust.third_party is true but trust.external_id is not set. A third-party trust requires an external ID (confused deputy protection). Set trust.external_id, or set third_party = false for your own accounts."
  }
}

variable "max_session_duration" {
  description = "Maximum session duration in seconds, 3600 to 43200."
  type        = number
  default     = 3600
  nullable    = false

  validation {
    condition     = var.max_session_duration >= 3600 && var.max_session_duration <= 43200 && floor(var.max_session_duration) == var.max_session_duration
    error_message = "max_session_duration must be a whole number of seconds from 3600 to 43200. Got ${var.max_session_duration}."
  }
}

variable "path" {
  description = "IAM path for the role. Starts and ends with /."
  type        = string
  default     = "/"
  nullable    = false

  validation {
    condition     = can(regex("^/([!-~]+/)*$", var.path)) && length(var.path) <= 512
    error_message = "path must start and end with / and be at most 512 characters. Got \"${var.path}\"."
  }
}

variable "managed_policy_arns" {
  description = "IAM managed policy ARNs attached to the role (AWS managed or customer managed). Exclusive: other managed attachments are removed on apply."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be IAM policy ARNs (arn:<partition>:iam::<account or aws>:policy/<path>/<name>). Invalid: ${jsonencode([for arn in var.managed_policy_arns : arn if !can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])}."
  }
}

variable "inline_policies" {
  description = "Inline permission policies keyed by policy name (1 to 128 characters of letters, digits and _ + = , . @ -). Each value is an IAM policy JSON document. Exclusive: other inline policies are removed on apply."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.inline_policies) : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key))])
    error_message = "inline_policies keys must be 1 to 128 characters of letters, digits and _ + = , . @ -. Invalid: ${join(", ", [for key in keys(var.inline_policies) : key if !can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key))])}."
  }

  validation {
    condition     = alltrue([for doc in values(var.inline_policies) : can(jsondecode(doc))])
    error_message = "Each inline_policies value must be a JSON IAM policy document."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional permissions boundary policy ARN. It limits the role's effective permissions; the module adds no guardrail of its own."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:policy/.+$", coalesce(var.permissions_boundary_arn, "x")))
    error_message = "permissions_boundary_arn must be a customer managed policy ARN (arn:<partition>:iam::<account>:policy/<path>/<name>)."
  }
}
