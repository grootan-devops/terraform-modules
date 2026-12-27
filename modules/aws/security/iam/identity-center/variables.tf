variable "application" {
  description = "Application tag of everything the module creates."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ + = . @ -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. Only a tag here; Identity Center serves every account."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Label for this call. It is in the Name tag <application>-<environment>-<name>-<key>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ + = . @ -. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (the module keeps to 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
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
    error_message = "tags keys must be unique ignoring case (so that no two keys look alike). Got: ${join(", ", keys(var.tags))}."
  }

  validation {
    condition = alltrue([
      for key in keys(var.tags) :
      !contains(["application", "environment", "name", "managedby"], lower(key)) || contains(["Application", "Environment", "Name", "ManagedBy"], key)
    ])
    error_message = "tags keys must not differ only by case from a governance tag (Application, Environment, Name, ManagedBy). Invalid: ${join(", ", [for key in keys(var.tags) : key if contains(["application", "environment", "name", "managedby"], lower(key)) && !contains(["Application", "Environment", "Name", "ManagedBy"], key)])}."
  }
}

variable "groups" {
  description = "Groups to create in the Identity Center directory: name to description. Leave empty when an identity provider or Active Directory sends them."
  type = map(object({
    description = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.groups) : length(key) >= 1 && length(key) <= 1024 && !strcontains(key, "/")])
    error_message = "groups keys are group names of 1 to 1,024 characters without /. Invalid keys: ${join(", ", [for key in keys(var.groups) : key if length(key) < 1 || length(key) > 1024 || strcontains(key, "/")])}."
  }

  validation {
    condition     = alltrue([for group in values(var.groups) : group != null])
    error_message = "groups entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, group in var.groups : key if group == null])}."
  }

  validation {
    condition     = alltrue([for key, group in var.groups : group == null || try(group.description == null || (length(group.description) >= 1 && length(group.description) <= 1024), false)])
    error_message = "groups[*].description must be 1 to 1,024 characters. Invalid keys: ${join(", ", [for key, group in var.groups : key if !(group == null || try(group.description == null || (length(group.description) >= 1 && length(group.description) <= 1024), false))])}."
  }
}

variable "users" {
  description = "Users to create in the Identity Center directory: user name to given_name, family_name, groups and optional details such as email, display_name, title, phone_number and address. The user name is the email unless you set email. Leave empty when an identity provider or Active Directory sends them. Changing the user name creates another user."
  type = map(object({
    given_name         = string
    family_name        = string
    email              = optional(string, null)
    display_name       = optional(string, null)
    title              = optional(string, null)
    middle_name        = optional(string, null)
    honorific_prefix   = optional(string, null)
    honorific_suffix   = optional(string, null)
    nickname           = optional(string, null)
    user_type          = optional(string, null)
    phone_number       = optional(string, null)
    locale             = optional(string, null)
    preferred_language = optional(string, null)
    timezone           = optional(string, null)
    profile_url        = optional(string, null)
    address = optional(object({
      street_address = optional(string, null)
      locality       = optional(string, null)
      region         = optional(string, null)
      postal_code    = optional(string, null)
      country        = optional(string, null)
    }), null)
    groups = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.users) : can(regex("^[\\p{L}\\p{M}\\p{S}\\p{N}\\p{P}]{1,128}$", key)) && !strcontains(key, "/")])
    error_message = "users keys are user names of 1 to 128 characters without spaces and /. Invalid keys: ${join(", ", [for key in keys(var.users) : key if !can(regex("^[\\p{L}\\p{M}\\p{S}\\p{N}\\p{P}]{1,128}$", key)) || strcontains(key, "/")])}."
  }

  validation {
    condition     = alltrue([for user in values(var.users) : user != null])
    error_message = "users entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, user in var.users : key if user == null])}."
  }

  validation {
    condition     = alltrue([for key, user in var.users : user == null || try(length(user.given_name) >= 1 && length(user.given_name) <= 1024 && length(user.family_name) >= 1 && length(user.family_name) <= 1024, false)])
    error_message = "users[*].given_name and family_name must be 1 to 1,024 characters. Invalid keys: ${join(", ", [for key, user in var.users : key if !(user == null || try(length(user.given_name) >= 1 && length(user.given_name) <= 1024 && length(user.family_name) >= 1 && length(user.family_name) <= 1024, false))])}."
  }

  validation {
    condition     = alltrue([for key, user in var.users : user == null || try(can(regex("^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$", coalesce(user.email, key))), false)])
    error_message = "users need an email: set email, or use an email address as the user name. Invalid keys: ${join(", ", [for key, user in var.users : key if !(user == null || try(can(regex("^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$", coalesce(user.email, key))), false))])}."
  }

  validation {
    condition     = alltrue([for key, user in var.users : user == null || try(alltrue([for text in concat([user.display_name, user.title, user.middle_name, user.honorific_prefix, user.honorific_suffix, user.nickname, user.user_type, user.phone_number, user.locale, user.preferred_language, user.timezone, user.profile_url], user.address == null ? [] : values(user.address)) : text == null || (length(text) >= 1 && length(text) <= 1024)]), false)])
    error_message = "users[*] details must be 1 to 1,024 characters each. Leave out what you do not need. Invalid keys: ${join(", ", [for key, user in var.users : key if !(user == null || try(alltrue([for text in concat([user.display_name, user.title, user.middle_name, user.honorific_prefix, user.honorific_suffix, user.nickname, user.user_type, user.phone_number, user.locale, user.preferred_language, user.timezone, user.profile_url], user.address == null ? [] : values(user.address)) : text == null || (length(text) >= 1 && length(text) <= 1024)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, user in var.users : try(user.address, null) == null || try(anytrue([for text in values(user.address) : text != null]), false)])
    error_message = "users[*].address needs at least one field. Invalid keys: ${join(", ", [for key, user in var.users : key if !(try(user.address, null) == null || try(anytrue([for text in values(user.address) : text != null]), false))])}."
  }

  validation {
    condition     = alltrue([for key, user in var.users : user == null || try(alltrue([for name in user.groups : length(name) >= 1 && length(name) <= 1024]), false)])
    error_message = "users[*].groups must be group names, not IDs. Invalid keys: ${join(", ", [for key, user in var.users : key if !(user == null || try(alltrue([for name in user.groups : length(name) >= 1 && length(name) <= 1024]), false))])}."
  }
}

variable "permission_sets" {
  description = "Permission sets: name to what a person may do with it. managed_policy_arns are AWS managed policies; customer_managed_policies are your own, by name and path, and must exist in every account; statements or json write the inline policy. session_hours is 1 to 12. Changing the name replaces the set."
  type = map(object({
    description         = optional(string, null)
    session_hours       = optional(number, 1)
    relay_state         = optional(string, null)
    managed_policy_arns = optional(set(string), [])
    customer_managed_policies = optional(list(object({
      name = string
      path = optional(string, "/")
    })), [])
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
    permissions_boundary = optional(object({
      managed_policy_arn = optional(string, null)
      customer_managed_policy = optional(object({
        name = string
        path = optional(string, "/")
      }), null)
    }), null)
    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.permission_sets) : can(regex("^[A-Za-z0-9_+=.@-]{1,32}$", key))])
    error_message = "permission_sets keys are names of 1 to 32 letters, digits and _ + = . @ -. Invalid keys: ${join(", ", [for key in keys(var.permission_sets) : key if !can(regex("^[A-Za-z0-9_+=.@-]{1,32}$", key))])}."
  }

  validation {
    condition     = alltrue([for set in values(var.permission_sets) : set != null])
    error_message = "permission_sets entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, set in var.permission_sets : key if set == null])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(set.description == null || (length(set.description) >= 1 && length(set.description) <= 700), false)])
    error_message = "permission_sets[*].description must be 1 to 700 characters. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(set.description == null || (length(set.description) >= 1 && length(set.description) <= 700), false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(floor(set.session_hours) == set.session_hours && set.session_hours >= 1 && set.session_hours <= 12, false)])
    error_message = "permission_sets[*].session_hours must be a whole number from 1 to 12. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(floor(set.session_hours) == set.session_hours && set.session_hours >= 1 && set.session_hours <= 12, false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(set.relay_state == null || (length(set.relay_state) >= 1 && length(set.relay_state) <= 240), false)])
    error_message = "permission_sets[*].relay_state must be 1 to 240 characters. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(set.relay_state == null || (length(set.relay_state) >= 1 && length(set.relay_state) <= 240), false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(alltrue([for arn in set.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::aws:policy/.+$", arn))]), false)])
    error_message = "permission_sets[*].managed_policy_arns takes AWS managed policies only, such as arn:aws:iam::aws:policy/ReadOnlyAccess. Put your own policies in customer_managed_policies. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(alltrue([for arn in set.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::aws:policy/.+$", arn))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(alltrue([for policy in set.customer_managed_policies : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", policy.name)) && can(regex("^/([!-~]*/)?$", policy.path)) && length(policy.path) <= 512]) && length(distinct(set.customer_managed_policies[*].name)) == length(set.customer_managed_policies), false)])
    error_message = "permission_sets[*].customer_managed_policies need a policy name, not an ARN, and a path that starts and ends with /. Each name may appear once. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(alltrue([for policy in set.customer_managed_policies : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", policy.name)) && can(regex("^/([!-~]*/)?$", policy.path)) && length(policy.path) <= 512]) && length(distinct(set.customer_managed_policies[*].name)) == length(set.customer_managed_policies), false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(length(set.managed_policy_arns) + length(set.customer_managed_policies) <= 25, false)])
    error_message = "A permission set takes at most 25 managed policies together. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(length(set.managed_policy_arns) + length(set.customer_managed_policies) <= 25, false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(set.json == null || length(set.statements) == 0, false)])
    error_message = "permission_sets take json or statements, not both. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(set.json == null || length(set.statements) == 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(set.json == null || can(keys(jsondecode(set.json))), false)])
    error_message = "permission_sets[*].json must be a JSON object. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(set.json == null || can(keys(jsondecode(set.json))), false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(alltrue([for sid in keys(set.statements) : can(regex("^[A-Za-z0-9]+$", sid))]), false)])
    error_message = "permission_sets[*].statements keys become the Sid: letters and digits only. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(alltrue([for sid in keys(set.statements) : can(regex("^[A-Za-z0-9]+$", sid))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(alltrue([for statement in values(set.statements) : contains(["Allow", "Deny"], statement.effect)]), false)])
    error_message = "permission_sets[*].statements[*].effect must be Allow or Deny. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(alltrue([for statement in values(set.statements) : contains(["Allow", "Deny"], statement.effect)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(alltrue([for statement in values(set.statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex(statement.effect == "Deny" ? "^([*]|[a-z0-9-]+:[A-Za-z0-9*]+)$" : "^[a-z0-9-]+:[A-Za-z0-9]+$", action))])]), false)])
    error_message = "permission_sets[*].statements[*].actions need at least one service:Action. Allow takes exact names; only Deny accepts wildcards. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(alltrue([for statement in values(set.statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex(statement.effect == "Deny" ? "^([*]|[a-z0-9-]+:[A-Za-z0-9*]+)$" : "^[a-z0-9-]+:[A-Za-z0-9]+$", action))])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(alltrue([for statement in values(set.statements) : length(statement.resources) > 0 && alltrue([for resource in statement.resources : resource == "*" || can(regex("^arn:aws[a-z-]*:", resource))])]), false)])
    error_message = "permission_sets[*].statements[*].resources need at least one ARN or *. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(alltrue([for statement in values(set.statements) : length(statement.resources) > 0 && alltrue([for resource in statement.resources : resource == "*" || can(regex("^arn:aws[a-z-]*:", resource))])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(alltrue([for statement in values(set.statements) : alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : format("%s %s", condition.test, lower(condition.variable))])) == length(statement.conditions)]), false)])
    error_message = "permission_sets[*].statements[*].conditions need at least one value each, and each test and variable pair may appear once. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(alltrue([for statement in values(set.statements) : alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : format("%s %s", condition.test, lower(condition.variable))])) == length(statement.conditions)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(set.permissions_boundary == null || (set.permissions_boundary.managed_policy_arn != null) != (set.permissions_boundary.customer_managed_policy != null), false)])
    error_message = "permission_sets[*].permissions_boundary needs exactly one of managed_policy_arn and customer_managed_policy. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(set.permissions_boundary == null || (set.permissions_boundary.managed_policy_arn != null) != (set.permissions_boundary.customer_managed_policy != null), false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(try(set.permissions_boundary.managed_policy_arn, null) == null || can(regex("^arn:aws[a-z-]*:iam::aws:policy/.+$", set.permissions_boundary.managed_policy_arn)), false)])
    error_message = "permission_sets[*].permissions_boundary.managed_policy_arn takes an AWS managed policy only. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(try(set.permissions_boundary.managed_policy_arn, null) == null || can(regex("^arn:aws[a-z-]*:iam::aws:policy/.+$", set.permissions_boundary.managed_policy_arn)), false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(alltrue([for policy in [try(set.permissions_boundary.customer_managed_policy, null)] : policy == null || (can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", policy.name)) && can(regex("^/([!-~]*/)?$", policy.path)) && length(policy.path) <= 512)]), false)])
    error_message = "permission_sets[*].permissions_boundary.customer_managed_policy needs a policy name and a path that starts and ends with /. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(alltrue([for policy in [try(set.permissions_boundary.customer_managed_policy, null)] : policy == null || (can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", policy.name)) && can(regex("^/([!-~]*/)?$", policy.path)) && length(policy.path) <= 512)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, set in var.permission_sets : set == null || try(length(merge(var.tags, set.tags)) <= 46 && alltrue([for key, value in set.tags : !startswith(lower(key), "aws:") && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))]), false)])
    error_message = "permission_sets[*].tags with tags allow at most 46 entries of letters, digits, spaces and _ . : / = + @ -, and no key may start with aws:. Invalid keys: ${join(", ", [for key, set in var.permission_sets : key if !(set == null || try(length(merge(var.tags, set.tags)) <= 46 && alltrue([for key, value in set.tags : !startswith(lower(key), "aws:") && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))]), false))])}."
  }
}

variable "accounts" {
  description = "Labels for account IDs, one for each ID, so that account_access is readable. Pass account_ids of the organization module. A new label for an account can take the access away until a second apply, see the README."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for id in values(var.accounts) : can(regex("^[0-9]{12}$", id))])
    error_message = "accounts values must be 12-digit account IDs. Invalid keys: ${join(", ", [for key, id in var.accounts : key if !can(regex("^[0-9]{12}$", id))])}."
  }

  validation {
    condition     = length(distinct(values(var.accounts))) == length(var.accounts)
    error_message = "accounts must have one label for each account ID, or the same access would be created twice. Got: ${join(", ", [for key, id in var.accounts : "${key} = ${coalesce(id, "null")}"])}."
  }
}

variable "account_access" {
  description = "Who gets which permission sets in which accounts. Per label: groups and users by name, permission_sets by name, and accounts as labels from accounts or as IDs. Everybody listed gets every set in every account listed. A name that this module does not create must exist already."
  type = map(object({
    groups          = optional(set(string), [])
    users           = optional(set(string), [])
    permission_sets = set(string)
    accounts        = set(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.account_access) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "account_access keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.account_access) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for access in values(var.account_access) : access != null])
    error_message = "account_access entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, access in var.account_access : key if access == null])}."
  }

  validation {
    condition     = alltrue([for key, access in var.account_access : access == null || try(length(access.groups) + length(access.users) > 0 && length(access.permission_sets) > 0 && length(access.accounts) > 0, false)])
    error_message = "account_access entries need at least one group or user, one permission set and one account. Invalid keys: ${join(", ", [for key, access in var.account_access : key if !(access == null || try(length(access.groups) + length(access.users) > 0 && length(access.permission_sets) > 0 && length(access.accounts) > 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, access in var.account_access : access == null || try(alltrue([for name in setunion(access.groups, access.users) : length(name) >= 1 && length(name) <= 1024]), false)])
    error_message = "account_access[*].groups and users must be names, not IDs. Invalid keys: ${join(", ", [for key, access in var.account_access : key if !(access == null || try(alltrue([for name in setunion(access.groups, access.users) : length(name) >= 1 && length(name) <= 1024]), false))])}."
  }

  validation {
    condition     = alltrue([for key, access in var.account_access : access == null || try(alltrue([for set in access.permission_sets : can(regex("^[A-Za-z0-9_+=,.@-]{1,32}$", set))]), false)])
    error_message = "account_access[*].permission_sets must be permission set names, not ARNs. Invalid keys: ${join(", ", [for key, access in var.account_access : key if !(access == null || try(alltrue([for set in access.permission_sets : can(regex("^[A-Za-z0-9_+=,.@-]{1,32}$", set))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, access in var.account_access : access == null || try(alltrue([for account in access.accounts : contains(keys(var.accounts), account) || can(regex("^[0-9]{12}$", account))]), false)])
    error_message = "account_access[*].accounts must be labels from accounts or 12-digit account IDs. Invalid keys: ${join(", ", [for key, access in var.account_access : key if !(access == null || try(alltrue([for account in access.accounts : contains(keys(var.accounts), account) || can(regex("^[0-9]{12}$", account))]), false))])}."
  }
}

variable "applications" {
  description = "OAuth 2.0 applications of your own. Per label: name, description, url, which also shows it in the access portal, enabled; assignment_required, groups and users for who may use it; access_scopes, scope to the application ARNs it may call. AWS allows SAML applications only in the console."
  type = map(object({
    name                = optional(string, null)
    description         = optional(string, null)
    url                 = optional(string, null)
    enabled             = optional(bool, true)
    assignment_required = optional(bool, true)
    groups              = optional(set(string), [])
    users               = optional(set(string), [])
    access_scopes       = optional(map(set(string)), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.applications) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "applications keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.applications) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for application in values(var.applications) : application != null])
    error_message = "applications entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, application in var.applications : key if application == null])}."
  }

  validation {
    condition     = alltrue([for key, application in var.applications : application == null || try(length(coalesce(application.name, key)) <= 100 && (application.description == null || (length(application.description) >= 1 && length(application.description) <= 128)), false)])
    error_message = "applications[*].name must be at most 100 characters and description 1 to 128. Invalid keys: ${join(", ", [for key, application in var.applications : key if !(application == null || try(length(coalesce(application.name, key)) <= 100 && (application.description == null || (length(application.description) >= 1 && length(application.description) <= 128)), false))])}."
  }

  validation {
    condition     = alltrue([for key, application in var.applications : application == null || try(application.url == null || (can(regex("^https?://[^[:space:]]+$", application.url)) && length(application.url) <= 512), false)])
    error_message = "applications[*].url must be an http or https URL of at most 512 characters. Invalid keys: ${join(", ", [for key, application in var.applications : key if !(application == null || try(application.url == null || (can(regex("^https?://[^[:space:]]+$", application.url)) && length(application.url) <= 512), false))])}."
  }

  validation {
    condition     = alltrue([for key, application in var.applications : application == null || try(alltrue([for name in setunion(application.groups, application.users) : length(name) >= 1 && length(name) <= 1024]), false)])
    error_message = "applications[*].groups and users must be names, not IDs. Invalid keys: ${join(", ", [for key, application in var.applications : key if !(application == null || try(alltrue([for name in setunion(application.groups, application.users) : length(name) >= 1 && length(name) <= 1024]), false))])}."
  }

  validation {
    condition     = alltrue([for key, application in var.applications : application == null || try(length(application.access_scopes) <= 25 && alltrue([for scope, targets in application.access_scopes : can(regex("^[A-Za-z0-9_]{1,50}(:[A-Za-z0-9_]{1,50}){0,2}$", scope)) && length(targets) <= 10 && alltrue([for target in targets : can(regex("^arn:aws[a-z-]*:sso::", target))])]), false)])
    error_message = "applications[*].access_scopes allow at most 25 scopes such as sso:account:access, each with at most 10 application ARNs. Invalid keys: ${join(", ", [for key, application in var.applications : key if !(application == null || try(length(application.access_scopes) <= 25 && alltrue([for scope, targets in application.access_scopes : can(regex("^[A-Za-z0-9_]{1,50}(:[A-Za-z0-9_]{1,50}){0,2}$", scope)) && length(targets) <= 10 && alltrue([for target in targets : can(regex("^arn:aws[a-z-]*:sso::", target))])]), false))])}."
  }
}

variable "access_control_attributes" {
  description = "User attributes that become session tags, so that policies can use aws:PrincipalTag. Tag name to attribute path, for example Department to enterprise.department, or Email to emails[primary eq true].value."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.access_control_attributes) <= 50 && alltrue([for key, path in var.access_control_attributes : can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[A-Za-z][A-Za-z0-9_.:= \"\\[\\]-]{0,248}$", path))])
    error_message = "access_control_attributes allow at most 50 entries of a tag name to an attribute path such as enterprise.department or emails[primary eq true].value, without $ and braces. Invalid keys: ${join(", ", [for key, path in var.access_control_attributes : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[A-Za-z][A-Za-z0-9_.:= \"\\[\\]-]{0,248}$", path)))])}."
  }
}

variable "trusted_token_issuers" {
  description = "Outside identity providers whose tokens your applications may exchange for Identity Center tokens. Per label: issuer_url, claim in the token, and the identity_store_attribute it must equal."
  type = map(object({
    issuer_url               = string
    claim                    = optional(string, "email")
    identity_store_attribute = optional(string, "emails.value")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.trusted_token_issuers) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "trusted_token_issuers keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.trusted_token_issuers) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for issuer in values(var.trusted_token_issuers) : issuer != null])
    error_message = "trusted_token_issuers entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, issuer in var.trusted_token_issuers : key if issuer == null])}."
  }

  validation {
    condition     = length(var.trusted_token_issuers) <= 10
    error_message = "trusted_token_issuers allow at most 10 entries (a quota). Got ${length(var.trusted_token_issuers)}."
  }

  validation {
    condition     = alltrue([for key, issuer in var.trusted_token_issuers : issuer == null || try(can(regex("^https://[-a-zA-Z0-9+&@/%=~_|!:,.;]*[-a-zA-Z0-9+&@/%=~_|]$", issuer.issuer_url)) && length(issuer.issuer_url) <= 512, false)])
    error_message = "trusted_token_issuers[*].issuer_url must be an https URL of at most 512 characters. Invalid keys: ${join(", ", [for key, issuer in var.trusted_token_issuers : key if !(issuer == null || try(can(regex("^https://[-a-zA-Z0-9+&@/%=~_|!:,.;]*[-a-zA-Z0-9+&@/%=~_|]$", issuer.issuer_url)) && length(issuer.issuer_url) <= 512, false))])}."
  }

  validation {
    condition     = alltrue([for key, issuer in var.trusted_token_issuers : issuer == null || try(can(regex("^\\p{L}+([._]\\p{L}+){0,2}$", issuer.claim)) && can(regex("^\\p{L}+([.]\\p{L}+){0,2}$", issuer.identity_store_attribute)) && length(issuer.claim) <= 255 && length(issuer.identity_store_attribute) <= 255, false)])
    error_message = "trusted_token_issuers[*].claim and identity_store_attribute must be paths such as email or emails.value. Invalid keys: ${join(", ", [for key, issuer in var.trusted_token_issuers : key if !(issuer == null || try(can(regex("^\\p{L}+([._]\\p{L}+){0,2}$", issuer.claim)) && can(regex("^\\p{L}+([.]\\p{L}+){0,2}$", issuer.identity_store_attribute)) && length(issuer.claim) <= 255 && length(issuer.identity_store_attribute) <= 255, false))])}."
  }
}

variable "additional_regions" {
  description = "More Regions for Identity Center, besides its own. AWS allows 5 until you raise the quota. Needs an organization instance encrypted with a multi-Region KMS key. AWS adds one at a time: with two or more new ones, apply with -parallelism=1."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for region in var.additional_regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))])
    error_message = "additional_regions takes Region names such as eu-west-1. Got: ${join(", ", [for region in var.additional_regions : coalesce(region, "null")])}."
  }
}

variable "sync_error_logs" {
  description = "Copies the errors of the synchronization with Active Directory to a CloudWatch log group. Off by default, and of no use without Active Directory. sync_profile_arn is the ARN of the sync profile, which Terraform cannot look up; see the README. AWS charges for each GB."
  type = object({
    create            = optional(bool, false)
    sync_profile_arn  = optional(string, null)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.sync_error_logs.retention_in_days)
    error_message = "sync_error_logs.retention_in_days must be a number of days that CloudWatch Logs allows, such as 7, 30, 90 or 365. Got ${var.sync_error_logs.retention_in_days}."
  }

  validation {
    condition     = !var.sync_error_logs.create || try(can(regex("^arn:aws[a-z-]*:identity-sync:[a-z0-9-]+:[0-9]{12}:profile/.+$", var.sync_error_logs.sync_profile_arn)), false)
    error_message = "sync_error_logs needs sync_profile_arn: arn:aws:identity-sync:<Region>:<account>:profile/<name>."
  }

  validation {
    condition     = !var.sync_error_logs.create || can(regex("^[A-Za-z0-9_-]{1,48}$", "${var.application}-${var.environment}-${var.name}"))
    error_message = "With sync_error_logs the name <application>-<environment>-<name> takes only letters, digits, _ and -, at most 48. Got \"${var.application}-${var.environment}-${var.name}\"."
  }
}

variable "encryption" {
  description = "Encryption of the log group of sync_error_logs: customer_key uses kms_key_arn, aws_key uses a key that AWS owns."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your key for the log group. Needed only when sync_error_logs.create is true and encryption is customer_key. Its policy must allow CloudWatch Logs. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.sync_error_logs.create && var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when sync_error_logs.create is true and encryption is customer_key."
  }
}
