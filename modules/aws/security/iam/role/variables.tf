variable "application" {
  description = "Application label, part of the rendered name application-environment-name and the Application tag. Non-empty; letters, digits and _ + = . @ - only."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ + = . @ - (the IAM role name character set without the comma, which IAM tag values reject). Got \"${var.application}\"."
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
  description = "Component name, part of the rendered name application-environment-name, which is the role name (above 64 characters: the first 58, -, and a 5-character MD5 hash) and the Name tag. Non-empty; letters, digits and _ + = . @ - only. The rendered name is at most 256 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ + = . @ - (the IAM role name character set without the comma, which IAM tag values reject). Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 256
    error_message = "The rendered name <application>-<environment>-<name> must be at most 256 characters (the Name tag value limit). Got application=${length(var.application)}, environment=${length(var.environment)}, name=${length(var.name)}, rendered=${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "tags" {
  description = "Additional tags for the role. At most 46 entries; keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -; keys must not start with aws: in any case, must be unique ignoring case, and must not be a case variant of Application, Environment, Name or ManagedBy. Governance tags are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (an IAM role takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition = alltrue([
      for key, value in var.tags :
      can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))
    ])
    error_message = "tags keys must be 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }

  validation {
    condition     = length(distinct([for key in keys(var.tags) : lower(key)])) == length(var.tags)
    error_message = "tags keys must be unique ignoring case (IAM tag keys are not case-sensitive). Got: ${join(", ", keys(var.tags))}."
  }

  validation {
    condition = alltrue([
      for key in keys(var.tags) :
      !contains(["application", "environment", "name", "managedby"], lower(key)) || contains(["Application", "Environment", "Name", "ManagedBy"], key)
    ])
    error_message = "tags keys must not differ only by case from a governance tag (Application, Environment, Name, ManagedBy). Invalid: ${join(", ", [for key in keys(var.tags) : key if contains(["application", "environment", "name", "managedby"], lower(key)) && !contains(["Application", "Environment", "Name", "ManagedBy"], key)])}."
  }
}

variable "trusted_services" {
  description = "AWS service principals allowed to assume the role, for example lambda.amazonaws.com. At least one; each service.amazonaws.com or service.amazonaws.com.cn. cognito-identity (a federated principal), account, role, OIDC and SAML principals and * are rejected."
  type        = set(string)
  nullable    = false

  validation {
    condition     = length(var.trusted_services) >= 1
    error_message = "trusted_services must hold at least one AWS service principal, for example lambda.amazonaws.com."
  }

  validation {
    condition     = alltrue([for service in var.trusted_services : try(can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.amazonaws\\.com(\\.cn)?$", service)) && !contains(["cognito-identity.amazonaws.com", "cognito-identity.amazonaws.com.cn"], service), false)])
    error_message = "Only AWS service principals are supported. Federated (including cognito-identity.amazonaws.com), AWS-account and OIDC principals are out of scope, got ${join(", ", [for service in var.trusted_services : coalesce(service, "null") if !try(can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.amazonaws\\.com(\\.cn)?$", service)) && !contains(["cognito-identity.amazonaws.com", "cognito-identity.amazonaws.com.cn"], service), false)])}."
  }
}

variable "trust_conditions" {
  description = "Optional confused-deputy conditions per service principal; each key is an entry of trusted_services. source_accounts (12-digit account IDs) renders StringEquals aws:SourceAccount and source_arns (ARNs in the current partition, wildcards allowed in Region and account) renders ArnLike aws:SourceArn; at least one must be non-empty, and both together are ANDed."
  type = map(object({
    source_accounts = optional(list(string), [])
    source_arns     = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for service in keys(var.trust_conditions) : contains(var.trusted_services, service)])
    error_message = "trust_conditions keys must be entries of trusted_services (${join(", ", sort(var.trusted_services))}). Unknown: ${join(", ", [for service in keys(var.trust_conditions) : service if !contains(var.trusted_services, service)])}."
  }

  validation {
    condition     = alltrue([for service, condition in var.trust_conditions : try(length(condition.source_accounts) > 0 || length(condition.source_arns) > 0, false)])
    error_message = "Each trust_conditions entry needs a non-empty source_accounts or source_arns. Empty: ${join(", ", [for service, condition in var.trust_conditions : service if !try(length(condition.source_accounts) > 0 || length(condition.source_arns) > 0, false)])}."
  }

  validation {
    condition     = alltrue(flatten([for service, condition in var.trust_conditions : [for account in try(condition.source_accounts, []) : can(regex("^[0-9]{12}$", account))]]))
    error_message = "trust_conditions source_accounts must be 12-digit AWS account IDs. Invalid: ${join(", ", flatten([for service, condition in var.trust_conditions : [for account in try(condition.source_accounts, []) : "${service}=${coalesce(account, "null")}" if !can(regex("^[0-9]{12}$", account))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for service, condition in var.trust_conditions : [for arn in try(condition.source_arns, []) : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9*-]*:[0-9*]*:.+$", arn))]]))
    error_message = "trust_conditions source_arns must be ARNs (arn:<partition>:<service>:<region>:<account>:<resource>, wildcards allowed in region and account). Invalid: ${join(", ", flatten([for service, condition in var.trust_conditions : [for arn in try(condition.source_arns, []) : "${service}=${coalesce(arn, "null")}" if !can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9*-]*:[0-9*]*:.+$", arn))]]))}."
  }
}

variable "inline_policies" {
  description = "Inline policies owned by the role: policy name (1 to 128 characters of letters, digits and _ + = , . @ -) to policy JSON object, for example from aws_iam_policy_document. Passed through unchanged with no action or resource check. Inline policies not listed are removed on apply."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.inline_policies) : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key))])
    error_message = "inline_policies keys are policy names: 1 to 128 characters of letters, digits and _ + = , . @ -. Invalid: ${join(", ", [for key in keys(var.inline_policies) : key if !can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : try(can(jsondecode(policy)) && startswith(trimspace(policy), "{"), false)])
    error_message = "inline_policies values must be JSON policy documents (a JSON object). Invalid: ${join(", ", [for key, policy in var.inline_policies : key if !try(can(jsondecode(policy)) && startswith(trimspace(policy), "{"), false)])}."
  }
}

variable "managed_policy_arns" {
  description = "Managed policies attached to the role: stable key (^[a-z][a-z0-9_]{0,63}$) to IAM policy ARN (AWS managed or customer managed, 20 to 2,048 characters, in the current partition). No ARN under two keys. Attachments not listed are removed on apply."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.managed_policy_arns) : can(regex("^[a-z][a-z0-9_]{0,63}$", key))])
    error_message = "managed_policy_arns keys must match ^[a-z][a-z0-9_]{0,63}$. Invalid: ${join(", ", [for key in keys(var.managed_policy_arns) : key if !can(regex("^[a-z][a-z0-9_]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for key, arn in var.managed_policy_arns : try(can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn)) && length(arn) >= 20 && length(arn) <= 2048, false)])
    error_message = "managed_policy_arns values must be IAM policy ARNs (arn:<partition>:iam::<aws or account>:policy/<path><name>, 20 to 2,048 characters). Invalid keys: ${join(", ", [for key, arn in var.managed_policy_arns : key if !try(can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn)) && length(arn) >= 20 && length(arn) <= 2048, false)])}."
  }

  validation {
    condition     = length(distinct(values(var.managed_policy_arns))) == length(var.managed_policy_arns)
    error_message = "managed_policy_arns must not list the same ARN under two keys. Duplicated: ${join(", ", distinct([for key, arn in var.managed_policy_arns : arn if length([for other in values(var.managed_policy_arns) : other if other == arn]) > 1]))}."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN (20 to 2,048 characters, in the current partition) set as the role's permissions boundary. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn)) && length(var.permissions_boundary_arn) >= 20 && length(var.permissions_boundary_arn) <= 2048
    error_message = "permissions_boundary_arn must be null or an IAM policy ARN (arn:<partition>:iam::<aws or account>:policy/<path><name>, 20 to 2,048 characters). Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "max_session_duration" {
  description = "Maximum session duration in seconds for sessions assumed through the AWS CLI or API, 3600 to 43200. It does not limit sessions AWS services assume."
  type        = number
  default     = 3600
  nullable    = false

  validation {
    condition     = floor(var.max_session_duration) == var.max_session_duration && var.max_session_duration >= 3600 && var.max_session_duration <= 43200
    error_message = "max_session_duration must be a whole number of seconds from 3600 to 43200. Got ${var.max_session_duration}."
  }
}

variable "path" {
  description = "IAM path for the role: / or /path/ of printable ASCII, at most 512 characters. Changing it replaces the role."
  type        = string
  default     = "/"
  nullable    = false

  validation {
    condition     = length(var.path) <= 512 && can(regex("^/$|^/[!-~]+/$", var.path))
    error_message = "path must be / or start and end with / with printable ASCII between, at most 512 characters. Got \"${var.path}\" (${length(var.path)} characters)."
  }
}

variable "description" {
  description = "Optional role description: at most 1,000 characters of tab, line feed, carriage return, printable ASCII and U+00A1 to U+00FF. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) <= 1000 && can(regex("^[\\t\\n\\r\\x20-\\x7E\\xA1-\\xFF]*$", var.description))
    error_message = "description must be null or at most 1,000 characters from tab, line feed, carriage return, printable ASCII and U+00A1 to U+00FF. Got ${var.description == null ? 0 : length(var.description)} characters. Invalid characters: ${var.description == null ? "none" : coalesce(join("", distinct(regexall("[^\\t\\n\\r\\x20-\\x7E\\xA1-\\xFF]", var.description))), "none")}."
  }
}
