variable "application" {
  description = "Application label. First part of the role name <application>-<environment>-<name>. Letters, digits and _ + = . @ -. Changing it replaces the role."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ + = . @ - (the IAM role name character set without the comma, which IAM tag values reject). Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. No default depends on it. Changing it replaces the role."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Role name part of <application>-<environment>-<name>. Above 64 characters the role name is shortened and ends in a hash. Changing it replaces the role."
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
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "description" {
  description = "Role description, at most 1,000 characters. Null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) <= 1000 && can(regex("^[\\t\\n\\r\\x20-\\x7E\\xA1-\\xFF]*$", var.description))
    error_message = "description must be null or at most 1,000 characters from tab, line feed, carriage return, printable ASCII and U+00A1 to U+00FF. Got ${var.description == null ? 0 : length(var.description)} characters. Invalid characters: ${var.description == null ? "none" : coalesce(join("", distinct(regexall("[^\\t\\n\\r\\x20-\\x7E\\xA1-\\xFF]", var.description))), "none")}."
  }
}

variable "path" {
  description = "IAM path of the role, its instance profile and, unless they set their own, its managed policies. Changing it replaces them."
  type        = string
  default     = "/"
  nullable    = false

  validation {
    condition     = length(var.path) <= 512 && can(regex("^/$|^/[!-~]+/$", var.path))
    error_message = "path must be / or start and end with / with printable ASCII between, at most 512 characters. Got \"${var.path}\" (${length(var.path)} characters)."
  }
}

variable "max_session_duration" {
  description = "Longest session in seconds for callers that use the CLI or API, 3600 to 43200. It does not limit AWS services."
  type        = number
  default     = 3600
  nullable    = false

  validation {
    condition     = floor(var.max_session_duration) == var.max_session_duration && var.max_session_duration >= 3600 && var.max_session_duration <= 43200
    error_message = "max_session_duration must be a whole number of seconds from 3600 to 43200. Got ${var.max_session_duration}."
  }
}

variable "permissions_boundary_arn" {
  description = "Policy ARN that caps what the role can do. Null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn)) && length(var.permissions_boundary_arn) >= 20 && length(var.permissions_boundary_arn) <= 2048
    error_message = "permissions_boundary_arn must be null or an IAM policy ARN (arn:<partition>:iam::<aws or account>:policy/<path><name>, 20 to 2,048 characters). Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "force_detach_policies" {
  description = "Detach policies added outside this module when the role is destroyed. With false, the destroy fails if there are any."
  type        = bool
  default     = false
  nullable    = false
}

variable "trusted_services" {
  description = "AWS service principals that may assume the role, for example lambda.amazonaws.com. Pass role.arn to that service."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.trusted_services) + length(var.trusted_principals) + length(var.trusted_oidc) + length(var.trusted_saml) > 0
    error_message = "Nobody can assume the role. Set at least one of trusted_services, trusted_principals, trusted_oidc and trusted_saml."
  }

  validation {
    condition     = alltrue([for service in var.trusted_services : try(can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.amazonaws\\.com(\\.cn)?$", service)) && !contains(["cognito-identity.amazonaws.com", "cognito-identity.amazonaws.com.cn"], service), false)])
    error_message = "trusted_services takes AWS service principals only. Use trusted_principals, trusted_oidc or trusted_saml for anything else; cognito-identity is not supported. Got ${join(", ", [for service in var.trusted_services : coalesce(service, "null") if !try(can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.amazonaws\\.com(\\.cn)?$", service)) && !contains(["cognito-identity.amazonaws.com", "cognito-identity.amazonaws.com.cn"], service), false)])}."
  }
}

variable "trust_conditions" {
  description = "Limits per trusted service: source_accounts (aws:SourceAccount) and source_arns (aws:SourceArn, wildcards allowed). Both together must match. Use it only for a service that sends these keys."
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

variable "trusted_principals" {
  description = "Accounts, roles, users or an organization that may assume the role. Per label: account_ids, arns and organization_id say who; external_id and require_mfa add limits. organization_id alone trusts every account in it; with account_ids or arns, both must match. third_party = true makes external_id required."
  type = map(object({
    account_ids     = optional(set(string), [])
    arns            = optional(set(string), [])
    organization_id = optional(string, null)
    external_id     = optional(string, null)
    third_party     = optional(bool, false)
    require_mfa     = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for principal in values(var.trusted_principals) : principal != null])
    error_message = "trusted_principals entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, principal in var.trusted_principals : key if principal == null])}."
  }

  validation {
    condition     = alltrue([for key, principal in var.trusted_principals : principal == null || try(length(principal.account_ids) + length(principal.arns) > 0 || principal.organization_id != null, false)])
    error_message = "trusted_principals entries need at least one of account_ids, arns and organization_id. Invalid keys: ${join(", ", [for key, principal in var.trusted_principals : key if !(principal == null || try(length(principal.account_ids) + length(principal.arns) > 0 || principal.organization_id != null, false))])}."
  }

  validation {
    condition     = alltrue([for key, principal in var.trusted_principals : principal == null || try(alltrue([for id in principal.account_ids : can(regex("^[0-9]{12}$", id))]), false)])
    error_message = "trusted_principals[*].account_ids must be 12-digit account IDs. Invalid keys: ${join(", ", [for key, principal in var.trusted_principals : key if !(principal == null || try(alltrue([for id in principal.account_ids : can(regex("^[0-9]{12}$", id))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, principal in var.trusted_principals : principal == null || try(alltrue([for arn in principal.arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[!-)+->@-~]+$", arn))]), false)])
    error_message = "trusted_principals[*].arns must be IAM role or user ARNs without wildcards. Invalid keys: ${join(", ", [for key, principal in var.trusted_principals : key if !(principal == null || try(alltrue([for arn in principal.arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[!-)+->@-~]+$", arn))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, principal in var.trusted_principals : principal == null || try(principal.organization_id == null ? true : can(regex("^o-[a-z0-9]{10,32}$", principal.organization_id)), false)])
    error_message = "trusted_principals[*].organization_id must look like o-a1b2c3d4e5. Invalid keys: ${join(", ", [for key, principal in var.trusted_principals : key if !(principal == null || try(principal.organization_id == null ? true : can(regex("^o-[a-z0-9]{10,32}$", principal.organization_id)), false))])}."
  }

  validation {
    condition     = alltrue([for key, principal in var.trusted_principals : principal == null || try(principal.external_id == null ? true : can(regex("^[A-Za-z0-9_+=,.@:/-]{2,}$", principal.external_id)) && length(principal.external_id) <= 1224, false)])
    error_message = "trusted_principals[*].external_id must be 2 to 1,224 letters, digits and _ + = , . @ : / -. Invalid keys: ${join(", ", [for key, principal in var.trusted_principals : key if !(principal == null || try(principal.external_id == null ? true : can(regex("^[A-Za-z0-9_+=,.@:/-]{2,}$", principal.external_id)) && length(principal.external_id) <= 1224, false))])}."
  }

  validation {
    condition     = alltrue([for key, principal in var.trusted_principals : principal == null || try(!principal.third_party || principal.external_id != null, false)])
    error_message = "trusted_principals[*].third_party = true needs external_id, so that another customer of that company cannot use the role. Invalid keys: ${join(", ", [for key, principal in var.trusted_principals : key if !(principal == null || try(!principal.third_party || principal.external_id != null, false))])}."
  }
}

variable "trusted_oidc" {
  description = "OIDC identities that may assume the role, such as GitHub Actions or an EKS service account. Per label: the provider ARN from security/iam/identity-provider, the audiences, and the subjects (* and ? allowed after the owner)."
  type = map(object({
    provider_arn = string
    audiences    = optional(set(string), ["sts.amazonaws.com"])
    subjects     = set(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for oidc in values(var.trusted_oidc) : oidc != null])
    error_message = "trusted_oidc entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, oidc in var.trusted_oidc : key if oidc == null])}."
  }

  validation {
    condition     = alltrue([for key, oidc in var.trusted_oidc : oidc == null || try(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:oidc-provider/.+$", oidc.provider_arn)), false)])
    error_message = "trusted_oidc[*].provider_arn must be an IAM OIDC provider ARN. Invalid keys: ${join(", ", [for key, oidc in var.trusted_oidc : key if !(oidc == null || try(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:oidc-provider/.+$", oidc.provider_arn)), false))])}."
  }

  validation {
    condition     = alltrue([for key, oidc in var.trusted_oidc : oidc == null || try(length(oidc.audiences) > 0 && alltrue([for audience in oidc.audiences : can(regex("^[^*?]+$", audience))]), false)])
    error_message = "trusted_oidc[*].audiences need at least one exact value. Invalid keys: ${join(", ", [for key, oidc in var.trusted_oidc : key if !(oidc == null || try(length(oidc.audiences) > 0 && alltrue([for audience in oidc.audiences : can(regex("^[^*?]+$", audience))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, oidc in var.trusted_oidc : oidc == null || try(length(oidc.subjects) > 0 && alltrue([for subject in oidc.subjects : subject != "" && !can(regex("^[^*?:]*:?[*?]|^(repo|project_path):[^/]*[*?]", subject))]), false)])
    error_message = "trusted_oidc[*].subjects need at least one value that names the owner, such as repo:my-org/my-repo:ref:refs/heads/main. A wildcard before the owner, such as repo:*, would let strangers in. Invalid keys: ${join(", ", [for key, oidc in var.trusted_oidc : key if !(oidc == null || try(length(oidc.subjects) > 0 && alltrue([for subject in oidc.subjects : subject != "" && !can(regex("^[^*?:]*:?[*?]|^(repo|project_path):[^/]*[*?]", subject))]), false))])}."
  }
}

variable "trusted_saml" {
  description = "SAML identity providers whose users may assume the role. Per label: the provider ARN, in the same account as the role, and the sign-in endpoints accepted as saml:aud. Empty audiences use the global sign-in endpoint of the partition."
  type = map(object({
    provider_arn = string
    audiences    = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for saml in values(var.trusted_saml) : saml != null])
    error_message = "trusted_saml entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, saml in var.trusted_saml : key if saml == null])}."
  }

  validation {
    condition     = alltrue([for key, saml in var.trusted_saml : saml == null || try(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:saml-provider/[A-Za-z0-9._-]+$", saml.provider_arn)), false)])
    error_message = "trusted_saml[*].provider_arn must be an IAM SAML provider ARN. Invalid keys: ${join(", ", [for key, saml in var.trusted_saml : key if !(saml == null || try(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:saml-provider/[A-Za-z0-9._-]+$", saml.provider_arn)), false))])}."
  }

  validation {
    condition     = alltrue([for key, saml in var.trusted_saml : saml == null || try(alltrue([for audience in saml.audiences : can(regex("^https://[^*?]+$", audience))]), false)])
    error_message = "trusted_saml[*].audiences must be https:// sign-in URLs without wildcards. Invalid keys: ${join(", ", [for key, saml in var.trusted_saml : key if !(saml == null || try(alltrue([for audience in saml.audiences : can(regex("^https://[^*?]+$", audience))]), false))])}."
  }
}

variable "inline_policies" {
  description = "Policies written directly on the role (aws_iam_role_policy): policy name to json (a full document) or statements (Sid to effect, actions, resources and conditions)."
  type = map(object({
    json = optional(string, null)
    statements = optional(map(object({
      effect    = optional(string, "Allow")
      actions   = list(string)
      resources = list(string)
      conditions = optional(list(object({
        test     = string
        variable = string
        values   = list(string)
      })), [])
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for policy in values(var.inline_policies) : policy != null])
    error_message = "inline_policies entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, policy in var.inline_policies : key if policy == null])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key))])
    error_message = "inline_policies keys must be 1 to 128 letters, digits and _ + = , . @ -. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key)))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try((policy.json != null) != (length(policy.statements) > 0), false)])
    error_message = "inline_policies entries need exactly one of json and statements. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try((policy.json != null) != (length(policy.statements) > 0), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(policy.json == null ? true : can(keys(jsondecode(policy.json))), false)])
    error_message = "inline_policies[*].json must be a policy document: a JSON object. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(policy.json == null ? true : can(keys(jsondecode(policy.json))), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for sid in keys(policy.statements) : can(regex("^[A-Za-z0-9]+$", sid))]), false)])
    error_message = "inline_policies[*].statements keys become the Sid: letters and digits only. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for sid in keys(policy.statements) : can(regex("^[A-Za-z0-9]+$", sid))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for statement in values(policy.statements) : contains(["Allow", "Deny"], statement.effect)]), false)])
    error_message = "inline_policies[*].statements[*].effect must be Allow or Deny. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : contains(["Allow", "Deny"], statement.effect)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex(statement.effect == "Deny" ? "^([*]|[a-z0-9-]+:[A-Za-z0-9*]+)$" : "^[a-z0-9-]+:[A-Za-z0-9]+$", action))])]), false)])
    error_message = "inline_policies[*].statements[*].actions need at least one service:Action. Allow takes exact names; only Deny accepts wildcards. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex(statement.effect == "Deny" ? "^([*]|[a-z0-9-]+:[A-Za-z0-9*]+)$" : "^[a-z0-9-]+:[A-Za-z0-9]+$", action))])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.resources) > 0 && alltrue([for resource in statement.resources : resource == "*" || can(regex("^arn:aws[a-z-]*:", resource))])]), false)])
    error_message = "inline_policies[*].statements[*].resources need at least one ARN, or * for an action that has no resource type. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.resources) > 0 && alltrue([for resource in statement.resources : resource == "*" || can(regex("^arn:aws[a-z-]*:", resource))])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for statement in values(policy.statements) : alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : format("%s %s", condition.test, lower(condition.variable))])) == length(statement.conditions)]), false)])
    error_message = "inline_policies[*].statements[*].conditions need at least one value each, and each test and variable pair may appear once. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : format("%s %s", condition.test, lower(condition.variable))])) == length(statement.conditions)]), false))])}."
  }
}

variable "managed_policies" {
  description = "Standalone policies to create and attach (aws_iam_policy): name suffix to json or statements, as in inline_policies. The policy is named <application>-<environment>-<name>-<key>. Changing description or path replaces it."
  type = map(object({
    description = optional(string, null)
    path        = optional(string, null)
    json        = optional(string, null)
    statements = optional(map(object({
      effect    = optional(string, "Allow")
      actions   = list(string)
      resources = list(string)
      conditions = optional(list(object({
        test     = string
        variable = string
        values   = list(string)
      })), [])
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for policy in values(var.managed_policies) : policy != null])
    error_message = "managed_policies entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, policy in var.managed_policies : key if policy == null])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.managed_policies : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key))])
    error_message = "managed_policies keys must be 1 to 128 letters, digits and _ + = , . @ -. Invalid keys: ${join(", ", [for key, policy in var.managed_policies : key if !(can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key)))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.managed_policies : policy == null || try((policy.json != null) != (length(policy.statements) > 0), false)])
    error_message = "managed_policies entries need exactly one of json and statements. Invalid keys: ${join(", ", [for key, policy in var.managed_policies : key if !(policy == null || try((policy.json != null) != (length(policy.statements) > 0), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.managed_policies : policy == null || try(policy.json == null ? true : can(keys(jsondecode(policy.json))), false)])
    error_message = "managed_policies[*].json must be a policy document: a JSON object. Invalid keys: ${join(", ", [for key, policy in var.managed_policies : key if !(policy == null || try(policy.json == null ? true : can(keys(jsondecode(policy.json))), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.managed_policies : policy == null || try(alltrue([for sid in keys(policy.statements) : can(regex("^[A-Za-z0-9]+$", sid))]), false)])
    error_message = "managed_policies[*].statements keys become the Sid: letters and digits only. Invalid keys: ${join(", ", [for key, policy in var.managed_policies : key if !(policy == null || try(alltrue([for sid in keys(policy.statements) : can(regex("^[A-Za-z0-9]+$", sid))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.managed_policies : policy == null || try(alltrue([for statement in values(policy.statements) : contains(["Allow", "Deny"], statement.effect)]), false)])
    error_message = "managed_policies[*].statements[*].effect must be Allow or Deny. Invalid keys: ${join(", ", [for key, policy in var.managed_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : contains(["Allow", "Deny"], statement.effect)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.managed_policies : policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex(statement.effect == "Deny" ? "^([*]|[a-z0-9-]+:[A-Za-z0-9*]+)$" : "^[a-z0-9-]+:[A-Za-z0-9]+$", action))])]), false)])
    error_message = "managed_policies[*].statements[*].actions need at least one service:Action. Allow takes exact names; only Deny accepts wildcards. Invalid keys: ${join(", ", [for key, policy in var.managed_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex(statement.effect == "Deny" ? "^([*]|[a-z0-9-]+:[A-Za-z0-9*]+)$" : "^[a-z0-9-]+:[A-Za-z0-9]+$", action))])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.managed_policies : policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.resources) > 0 && alltrue([for resource in statement.resources : resource == "*" || can(regex("^arn:aws[a-z-]*:", resource))])]), false)])
    error_message = "managed_policies[*].statements[*].resources need at least one ARN, or * for an action that has no resource type. Invalid keys: ${join(", ", [for key, policy in var.managed_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.resources) > 0 && alltrue([for resource in statement.resources : resource == "*" || can(regex("^arn:aws[a-z-]*:", resource))])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.managed_policies : policy == null || try(alltrue([for statement in values(policy.statements) : alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : format("%s %s", condition.test, lower(condition.variable))])) == length(statement.conditions)]), false)])
    error_message = "managed_policies[*].statements[*].conditions need at least one value each, and each test and variable pair may appear once. Invalid keys: ${join(", ", [for key, policy in var.managed_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : format("%s %s", condition.test, lower(condition.variable))])) == length(statement.conditions)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.managed_policies : policy == null || try(policy.description == null ? true : length(policy.description) <= 1000, false)])
    error_message = "managed_policies[*].description must be at most 1,000 characters. Invalid keys: ${join(", ", [for key, policy in var.managed_policies : key if !(policy == null || try(policy.description == null ? true : length(policy.description) <= 1000, false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.managed_policies : policy == null || try(policy.path == null ? true : length(policy.path) <= 512 && can(regex("^/$|^/[!-~]+/$", policy.path)), false)])
    error_message = "managed_policies[*].path must be / or start and end with /, at most 512 characters. Invalid keys: ${join(", ", [for key, policy in var.managed_policies : key if !(policy == null || try(policy.path == null ? true : length(policy.path) <= 512 && can(regex("^/$|^/[!-~]+/$", policy.path)), false))])}."
  }
}

variable "managed_policy_arns" {
  description = "Existing policies to attach: stable label to policy ARN, AWS managed or your own."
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

variable "remove_unlisted_inline_policies" {
  description = "Remove inline policies that someone added to the role outside this module (aws_iam_role_policies_exclusive)."
  type        = bool
  default     = true
  nullable    = false
}

variable "remove_unlisted_policy_attachments" {
  description = "Detach policies that someone attached to the role outside this module (aws_iam_role_policy_attachments_exclusive). List policies attached by another stack in keep_policy_arns, or set false."
  type        = bool
  default     = true
  nullable    = false
}

variable "keep_inline_policy_names" {
  description = "Names of inline policies written by another stack or tool that remove_unlisted_inline_policies must leave alone. The policies of this module are always kept."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for name in var.keep_inline_policy_names : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", name))])
    error_message = "keep_inline_policy_names must be 1 to 128 letters, digits and _ + = , . @ -. Invalid: ${join(", ", [for name in var.keep_inline_policy_names : coalesce(name, "null") if !can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", name))])}."
  }

  validation {
    condition     = length(var.keep_inline_policy_names) == 0 || var.remove_unlisted_inline_policies
    error_message = "keep_inline_policy_names has no effect when remove_unlisted_inline_policies is false. Got: ${join(", ", [for name in var.keep_inline_policy_names : coalesce(name, "null")])}."
  }
}

variable "keep_policy_arns" {
  description = "ARNs of policies attached by another stack or tool that remove_unlisted_policy_attachments must leave attached. A listed policy that is not attached gets attached. The policies of this module are always kept."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.keep_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "keep_policy_arns must be IAM policy ARNs. Invalid: ${join(", ", [for arn in var.keep_policy_arns : coalesce(arn, "null") if !can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])}."
  }

  validation {
    condition     = length(var.keep_policy_arns) == 0 || var.remove_unlisted_policy_attachments
    error_message = "keep_policy_arns has no effect when remove_unlisted_policy_attachments is false. Got: ${join(", ", [for arn in var.keep_policy_arns : coalesce(arn, "null")])}."
  }
}

variable "create_instance_profile" {
  description = "Create an instance profile with the name of the role, so that EC2 instances can use it. Needs ec2.amazonaws.com in trusted_services."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.create_instance_profile || length(setintersection(var.trusted_services, ["ec2.amazonaws.com", "ec2.amazonaws.com.cn"])) > 0
    error_message = "create_instance_profile = true needs ec2.amazonaws.com in trusted_services. Got: ${join(", ", var.trusted_services)}."
  }
}
