variable "application" {
  description = "First part of the Name tag <application>-<environment>-<name>."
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
  description = "Last part of the Name tag <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 256
    error_message = "The rendered name <application>-<environment>-<name> must be at most 256 characters, the limit of a tag value. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9+=._:/-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits and + = . _ : / -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9+=._:/-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "description" {
  description = "Description of the policy store, at most 150 characters."
  type        = string
  default     = null

  validation {
    condition     = var.description == null || try(length(var.description) >= 1 && length(var.description) <= 150, false)
    error_message = "description must be 1 to 150 characters. Got ${try(length(var.description), 0)}."
  }
}

variable "encryption" {
  description = "Encryption at rest of the policy store and everything in it: customer_key uses kms_key_arn, aws_key uses a key that AWS owns. AWS always encrypts. A change replaces the store."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key. Required while encryption is customer_key. It must be symmetric and in the same account and Region, and its policy must allow Verified Permissions; see the README. Create it with security/kms. A change replaces the store."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "schema_json" {
  description = "Cedar schema as JSON: the types of users and resources of your app, and what can be done with them. Needed for policies unless validate_policies is false."
  type        = string
  default     = null

  validation {
    condition     = var.schema_json == null || can(keys(jsondecode(var.schema_json)))
    error_message = "schema_json must be a JSON object. Use jsonencode."
  }

  validation {
    condition     = var.schema_json == null || try(length(var.schema_json) <= 100000, false)
    error_message = "schema_json allows at most 100,000 characters. Got ${try(length(var.schema_json), 0)}."
  }
}

variable "validate_policies" {
  description = "AWS refuses a policy that does not fit schema_json, such as one with a misspelled action."
  type        = bool
  default     = true
  nullable    = false

  validation {
    condition     = !var.validate_policies || var.schema_json != null || length(var.policies) + length(var.policy_templates) == 0
    error_message = "validate_policies = true needs schema_json as soon as there are policies."
  }
}

variable "deletion_protection" {
  description = "AWS refuses to delete the policy store. Set false and apply before you destroy it."
  type        = bool
  default     = true
  nullable    = false
}

variable "policies" {
  description = "Fixed rules of the app, in Cedar. Per label: statement and description."
  type = map(object({
    statement   = string
    description = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.policies) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "policies keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.policies) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for policy in values(var.policies) : policy != null])
    error_message = "policies entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, policy in var.policies : key if policy == null])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(can(regex("(permit|forbid)\\s*\\(", policy.statement)) && length(policy.statement) <= 10000, false)])
    error_message = "policies[*].statement must be one Cedar policy with permit(...) or forbid(...), at most 10,000 characters. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(can(regex("(permit|forbid)\\s*\\(", policy.statement)) && length(policy.statement) <= 10000, false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(!can(regex("\\?(principal|resource)", policy.statement)), false)])
    error_message = "policies[*].statement must not have ?principal or ?resource. Use policy_templates for that. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(!can(regex("\\?(principal|resource)", policy.statement)), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(policy.description == null || try(length(policy.description) >= 1 && length(policy.description) <= 150, false), false)])
    error_message = "policies[*].description must be 1 to 150 characters. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(policy.description == null || try(length(policy.description) >= 1 && length(policy.description) <= 150, false), false))])}."
  }
}

variable "policy_templates" {
  description = "Rules with blanks, ?principal and ?resource. Per label: statement, description and grants. Each grant fills in the blanks for one user and one resource. An app can also add grants while it runs."
  type = map(object({
    statement   = string
    description = optional(string, null)
    grants = optional(map(object({
      principal = optional(object({ type = string, id = string }), null)
      resource  = optional(object({ type = string, id = string }), null)
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.policy_templates) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "policy_templates keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.policy_templates) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for template in values(var.policy_templates) : template != null])
    error_message = "policy_templates entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, template in var.policy_templates : key if template == null])}."
  }

  validation {
    condition     = alltrue([for key, template in var.policy_templates : template == null || try(can(regex("(permit|forbid)\\s*\\(", template.statement)) && length(template.statement) <= 10000, false)])
    error_message = "policy_templates[*].statement must be one Cedar policy with permit(...) or forbid(...), at most 10,000 characters. Invalid keys: ${join(", ", [for key, template in var.policy_templates : key if !(template == null || try(can(regex("(permit|forbid)\\s*\\(", template.statement)) && length(template.statement) <= 10000, false))])}."
  }

  validation {
    condition     = alltrue([for key, template in var.policy_templates : template == null || try(can(regex("\\?(principal|resource)", template.statement)), false)])
    error_message = "policy_templates[*].statement needs ?principal, ?resource or both. Use policies for a rule without them. Invalid keys: ${join(", ", [for key, template in var.policy_templates : key if !(template == null || try(can(regex("\\?(principal|resource)", template.statement)), false))])}."
  }

  validation {
    condition     = alltrue([for key, template in var.policy_templates : template == null || try(template.description == null || try(length(template.description) >= 1 && length(template.description) <= 150, false), false)])
    error_message = "policy_templates[*].description must be 1 to 150 characters. Invalid keys: ${join(", ", [for key, template in var.policy_templates : key if !(template == null || try(template.description == null || try(length(template.description) >= 1 && length(template.description) <= 150, false), false))])}."
  }

  validation {
    condition     = alltrue([for key, template in var.policy_templates : template == null || try(alltrue([for key, grant in template.grants : can(regex("^[a-z][a-z0-9_-]{0,63}$", key)) && grant != null]), false)])
    error_message = "policy_templates[*].grants keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64, and entries must not be null. Invalid keys: ${join(", ", [for key, template in var.policy_templates : key if !(template == null || try(alltrue([for key, grant in template.grants : can(regex("^[a-z][a-z0-9_-]{0,63}$", key)) && grant != null]), false))])}."
  }

  validation {
    condition     = alltrue([for key, template in var.policy_templates : template == null || try(alltrue([for grant in values(template.grants) : grant == null || try((grant.principal != null) == can(regex("\\?principal", template.statement)) && (grant.resource != null) == can(regex("\\?resource", template.statement)), false)]), false)])
    error_message = "policy_templates[*].grants must set principal exactly when the statement has ?principal, and resource exactly when it has ?resource. Invalid keys: ${join(", ", [for key, template in var.policy_templates : key if !(template == null || try(alltrue([for grant in values(template.grants) : grant == null || try((grant.principal != null) == can(regex("\\?principal", template.statement)) && (grant.resource != null) == can(regex("\\?resource", template.statement)), false)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, template in var.policy_templates : template == null || try(alltrue([for grant in values(template.grants) : alltrue([for entity in [try(grant.principal, null), try(grant.resource, null)] : entity == null || try(can(regex("^[A-Za-z_][A-Za-z0-9_]*(::[A-Za-z_][A-Za-z0-9_]*)*$", entity.type)) && length(entity.type) <= 200 && length(entity.id) >= 1 && length(entity.id) <= 200, false)])]), false)])
    error_message = "policy_templates[*].grants[*] principal and resource need type, such as Shop::User, and id, 1 to 200 characters. Invalid keys: ${join(", ", [for key, template in var.policy_templates : key if !(template == null || try(alltrue([for grant in values(template.grants) : alltrue([for entity in [try(grant.principal, null), try(grant.resource, null)] : entity == null || try(can(regex("^[A-Za-z_][A-Za-z0-9_]*(::[A-Za-z_][A-Za-z0-9_]*)*$", entity.type)) && length(entity.type) <= 200 && length(entity.id) >= 1 && length(entity.id) <= 200, false)])]), false))])}."
  }

  validation {
    condition     = length(var.policy_templates) <= 40
    error_message = "policy_templates allows at most 40 entries. Got ${length(var.policy_templates)}."
  }
}

variable "identity_source" {
  description = "Where the users of the app sign in, so that the app can send their token instead of a user ID. Either cognito or oidc. user_type is the Cedar type of the users. A policy store has at most one."
  type = object({
    user_type = optional(string, null)
    cognito = optional(object({
      user_pool_arn = string
      client_ids    = optional(set(string), [])
      group_type    = optional(string, null)
    }), null)
    oidc = optional(object({
      issuer      = string
      token       = optional(string, "access")
      audiences   = optional(set(string), [])
      user_claim  = optional(string, "sub")
      user_prefix = optional(string, null)
      group_claim = optional(string, null)
      group_type  = optional(string, null)
    }), null)
  })
  default = null

  validation {
    condition     = var.identity_source == null || try((var.identity_source.cognito != null) != (var.identity_source.oidc != null), false)
    error_message = "identity_source needs either cognito or oidc."
  }

  validation {
    condition     = var.identity_source == null || try(var.identity_source.cognito == null || can(regex("^arn:aws[a-z-]*:cognito-idp:[a-z0-9-]+:[0-9]{12}:userpool/.+$", var.identity_source.cognito.user_pool_arn)), false)
    error_message = "identity_source.cognito.user_pool_arn must be the ARN of a Cognito user pool. Got \"${try(coalesce(var.identity_source.cognito.user_pool_arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.identity_source == null || try(var.identity_source.oidc == null || can(regex("^https://[^\\s]+$", var.identity_source.oidc.issuer)), false)
    error_message = "identity_source.oidc.issuer must start with https://. Got \"${try(coalesce(var.identity_source.oidc.issuer, "null"), "null")}\"."
  }

  validation {
    condition     = var.identity_source == null || try(var.identity_source.oidc == null || contains(["access", "identity"], var.identity_source.oidc.token), false)
    error_message = "identity_source.oidc.token must be access or identity. Got \"${try(coalesce(var.identity_source.oidc.token, "null"), "null")}\"."
  }

  validation {
    condition     = var.identity_source == null || try(length(var.identity_source.oidc == null ? var.identity_source.cognito.client_ids : var.identity_source.oidc.audiences) > 0, false)
    error_message = "identity_source needs cognito.client_ids or oidc.audiences. Without them, tokens that were made for any other app are accepted too."
  }

  validation {
    condition     = var.identity_source == null || try(var.identity_source.oidc == null || (var.identity_source.oidc.group_claim == null) == (var.identity_source.oidc.group_type == null), false)
    error_message = "identity_source.oidc needs group_claim and group_type together."
  }

  validation {
    condition     = var.identity_source == null || try(alltrue([for type in [var.identity_source.user_type, try(var.identity_source.cognito.group_type, null), try(var.identity_source.oidc.group_type, null)] : type == null || can(regex("^[A-Za-z_][A-Za-z0-9_]*(::[A-Za-z_][A-Za-z0-9_]*)*$", type))]), false)
    error_message = "identity_source user_type and group_type must be Cedar types such as Shop::User."
  }
}
