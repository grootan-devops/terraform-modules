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
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. Only a tag here; an organization holds every environment."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Name tag of the resource policy, and last part of the default account alias in management_account_settings."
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
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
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

variable "create_organization" {
  description = "Create the organization, or manage one that you imported into this state. With false, the module works in the organization that exists already and leaves its policy types alone."
  type        = bool
  default     = true
  nullable    = false
}

variable "trusted_services" {
  description = "AWS services that may work across the organization, for example sso.amazonaws.com. The module adds the ones it needs itself. With create_organization = true, a service that is not listed is switched off."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for service in var.trusted_services : can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.amazonaws\\.com$", service))])
    error_message = "trusted_services must be service principals such as sso.amazonaws.com. Invalid: ${join(", ", [for service in var.trusted_services : coalesce(service, "null") if !can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.amazonaws\\.com$", service))])}."
  }
}

variable "organizational_units" {
  description = "OUs, written as paths: workloads, workloads/prod. List every parent too. At most five levels."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for path in var.organizational_units : can(regex("^[A-Za-z0-9_+=,.@-][A-Za-z0-9 _+=,.@-]{0,127}(/[A-Za-z0-9_+=,.@-][A-Za-z0-9 _+=,.@-]{0,127}){0,4}$", path))])
    error_message = "organizational_units must be paths of one to five names, separated by /. Each name has 1 to 128 letters, digits, spaces and _ + = , . @ -. Invalid: ${join(", ", [for path in var.organizational_units : coalesce(path, "null") if !can(regex("^[A-Za-z0-9_+=,.@-][A-Za-z0-9 _+=,.@-]{0,127}(/[A-Za-z0-9_+=,.@-][A-Za-z0-9 _+=,.@-]{0,127}){0,4}$", path))])}."
  }

  validation {
    condition     = alltrue([for path in var.organizational_units : try(!strcontains(path, "/") || contains(var.organizational_units, dirname(path)), true)])
    error_message = "organizational_units must list the parent of each OU too. Missing: ${join(", ", distinct([for path in var.organizational_units : dirname(path) if try(strcontains(path, "/") && !contains(var.organizational_units, dirname(path)), false)]))}."
  }
}

variable "accounts" {
  description = "Member accounts to create. Per label: email of the root user, unique across AWS; name, the label by default; ou, a path from organizational_units, or null for the root; role_name, billing_access; close_on_deletion, tags. Changing email creates another account."
  type = map(object({
    email             = string
    name              = optional(string, null)
    ou                = optional(string, null)
    role_name         = optional(string, "OrganizationAccountAccessRole")
    billing_access    = optional(bool, true)
    close_on_deletion = optional(bool, false)
    tags              = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.accounts) : can(regex("^[a-z][a-z0-9_-]{0,49}$", key))])
    error_message = "accounts keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 50. Invalid keys: ${join(", ", [for key in keys(var.accounts) : key if !can(regex("^[a-z][a-z0-9_-]{0,49}$", key))])}."
  }

  validation {
    condition     = alltrue([for account in values(var.accounts) : account != null])
    error_message = "accounts entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, account in var.accounts : key if account == null])}."
  }

  validation {
    condition     = alltrue([for key, account in var.accounts : account == null || try(can(regex("^[!-?A-~]+@[!-?A-~]+[.][!-?A-~]+$", account.email)) && length(account.email) >= 6 && length(account.email) <= 64, false)])
    error_message = "accounts[*].email must be an email address of 6 to 64 characters. Invalid keys: ${join(", ", [for key, account in var.accounts : key if !(account == null || try(can(regex("^[!-?A-~]+@[!-?A-~]+[.][!-?A-~]+$", account.email)) && length(account.email) >= 6 && length(account.email) <= 64, false))])}."
  }

  validation {
    condition     = length(distinct([for account in values(var.accounts) : try(lower(account.email), "null")])) == length(var.accounts)
    error_message = "Each account needs its own email. Got: ${join(", ", [for account in values(var.accounts) : try(coalesce(account.email, "null"), "null")])}."
  }

  validation {
    condition     = alltrue([for key, account in var.accounts : account == null || try(account.name == null || can(regex("^[ -~]{1,50}$", account.name)), false)])
    error_message = "accounts[*].name must be 1 to 50 printable ASCII characters. Invalid keys: ${join(", ", [for key, account in var.accounts : key if !(account == null || try(account.name == null || can(regex("^[ -~]{1,50}$", account.name)), false))])}."
  }

  validation {
    condition     = alltrue([for key, account in var.accounts : account == null || try(account.ou == null || contains(var.organizational_units, account.ou), false)])
    error_message = "accounts[*].ou must be a path from organizational_units, or null for the root. Invalid keys: ${join(", ", [for key, account in var.accounts : key if !(account == null || try(account.ou == null || contains(var.organizational_units, account.ou), false))])}."
  }

  validation {
    condition     = alltrue([for key, account in var.accounts : account == null || try(can(regex("^[A-Za-z0-9_+=,.@-]{1,64}$", account.role_name)), false)])
    error_message = "accounts[*].role_name must be an IAM role name of 1 to 64 characters. Invalid keys: ${join(", ", [for key, account in var.accounts : key if !(account == null || try(can(regex("^[A-Za-z0-9_+=,.@-]{1,64}$", account.role_name)), false))])}."
  }

  validation {
    condition     = alltrue([for key, account in var.accounts : account == null || try(length(merge(var.tags, account.tags)) <= 46 && alltrue([for key in keys(account.tags) : !startswith(lower(key), "aws:")]), false)])
    error_message = "accounts[*].tags with tags allow at most 46 entries, and no key may start with aws:. Invalid keys: ${join(", ", [for key, account in var.accounts : key if !(account == null || try(length(merge(var.tags, account.tags)) <= 46 && alltrue([for key in keys(account.tags) : !startswith(lower(key), "aws:")]), false))])}."
  }
}

variable "policies" {
  description = "Organization policies and where they apply. Per policy name: type, SERVICE_CONTROL_POLICY by default; statements (Sid to effect, actions or not_actions, resources, conditions) for an SCP or RCP, or json for any type; and the targets: root, ous (paths) and accounts (labels from accounts, or account IDs). Without a target the policy has no effect."
  type = map(object({
    type        = optional(string, "SERVICE_CONTROL_POLICY")
    description = optional(string, "")
    json        = optional(string, null)
    statements = optional(map(object({
      effect      = optional(string, "Deny")
      actions     = optional(list(string), [])
      not_actions = optional(list(string), [])
      resources   = optional(list(string), ["*"])
      conditions = optional(list(object({
        test     = string
        variable = string
        values   = list(string)
      })), [])
    })), {})
    root     = optional(bool, false)
    ous      = optional(set(string), [])
    accounts = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.policies) : can(regex("^[A-Za-z0-9_-]{1,128}$", key))])
    error_message = "policies keys must be 1 to 128 letters, digits, _ and -. Invalid keys: ${join(", ", [for key in keys(var.policies) : key if !can(regex("^[A-Za-z0-9_-]{1,128}$", key))])}."
  }

  validation {
    condition     = alltrue([for policy in values(var.policies) : policy != null])
    error_message = "policies entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, policy in var.policies : key if policy == null])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(contains(["AISERVICES_OPT_OUT_POLICY", "BACKUP_POLICY", "BEDROCK_POLICY", "CHATBOT_POLICY", "DECLARATIVE_POLICY_EC2", "GUARDDUTY_POLICY", "INSPECTOR_POLICY", "NETWORK_SECURITY_DIRECTOR_POLICY", "RESOURCE_CONTROL_POLICY", "S3_POLICY", "SECURITYHUB_POLICY", "SERVICE_CONTROL_POLICY", "TAG_POLICY", "UPGRADE_ROLLOUT_POLICY"], policy.type), false)])
    error_message = "policies[*].type must be AISERVICES_OPT_OUT_POLICY, BACKUP_POLICY, BEDROCK_POLICY, CHATBOT_POLICY, DECLARATIVE_POLICY_EC2, GUARDDUTY_POLICY, INSPECTOR_POLICY, NETWORK_SECURITY_DIRECTOR_POLICY, RESOURCE_CONTROL_POLICY, S3_POLICY, SECURITYHUB_POLICY, SERVICE_CONTROL_POLICY, TAG_POLICY or UPGRADE_ROLLOUT_POLICY. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(contains(["AISERVICES_OPT_OUT_POLICY", "BACKUP_POLICY", "BEDROCK_POLICY", "CHATBOT_POLICY", "DECLARATIVE_POLICY_EC2", "GUARDDUTY_POLICY", "INSPECTOR_POLICY", "NETWORK_SECURITY_DIRECTOR_POLICY", "RESOURCE_CONTROL_POLICY", "S3_POLICY", "SECURITYHUB_POLICY", "SERVICE_CONTROL_POLICY", "TAG_POLICY", "UPGRADE_ROLLOUT_POLICY"], policy.type), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(length(policy.description) <= 512, false)])
    error_message = "policies[*].description must be at most 512 characters. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(length(policy.description) <= 512, false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try((policy.json != null) != (length(policy.statements) > 0), false)])
    error_message = "policies entries need exactly one of json and statements. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try((policy.json != null) != (length(policy.statements) > 0), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(policy.json == null || can(keys(jsondecode(policy.json))), false)])
    error_message = "policies[*].json must be a JSON object. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(policy.json == null || can(keys(jsondecode(policy.json))), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(length(policy.statements) == 0 || contains(["SERVICE_CONTROL_POLICY", "RESOURCE_CONTROL_POLICY"], policy.type), false)])
    error_message = "policies[*].statements are only for SERVICE_CONTROL_POLICY and RESOURCE_CONTROL_POLICY. Use json for the other types. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(length(policy.statements) == 0 || contains(["SERVICE_CONTROL_POLICY", "RESOURCE_CONTROL_POLICY"], policy.type), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(alltrue([for sid in keys(policy.statements) : can(regex("^[A-Za-z0-9]+$", sid))]), false)])
    error_message = "policies[*].statements keys become the Sid: letters and digits only. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(alltrue([for sid in keys(policy.statements) : can(regex("^[A-Za-z0-9]+$", sid))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(alltrue([for statement in values(policy.statements) : contains(["Allow", "Deny"], statement.effect)]), false)])
    error_message = "policies[*].statements[*].effect must be Allow or Deny. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : contains(["Allow", "Deny"], statement.effect)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(alltrue([for statement in values(policy.statements) : (length(statement.actions) > 0) != (length(statement.not_actions) > 0) && alltrue([for action in concat(statement.actions, statement.not_actions) : can(regex("^([*]|[a-z0-9-]+:[A-Za-z0-9*?]+)$", action))])]), false)])
    error_message = "policies[*].statements need exactly one of actions and not_actions, each written as service:Action. Wildcards are allowed. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : (length(statement.actions) > 0) != (length(statement.not_actions) > 0) && alltrue([for action in concat(statement.actions, statement.not_actions) : can(regex("^([*]|[a-z0-9-]+:[A-Za-z0-9*?]+)$", action))])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.resources) > 0 && alltrue([for resource in statement.resources : resource == "*" || can(regex("^arn:", resource))])]), false)])
    error_message = "policies[*].statements[*].resources need at least one ARN or *. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.resources) > 0 && alltrue([for resource in statement.resources : resource == "*" || can(regex("^arn:", resource))])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(alltrue([for statement in values(policy.statements) : alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : format("%s %s", condition.test, lower(condition.variable))])) == length(statement.conditions)]), false)])
    error_message = "policies[*].statements[*].conditions need at least one value each, and each test and variable pair may appear once. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : format("%s %s", condition.test, lower(condition.variable))])) == length(statement.conditions)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(policy.type != "RESOURCE_CONTROL_POLICY" || alltrue([for statement in values(policy.statements) : statement.effect == "Deny" && length(statement.not_actions) == 0 && !contains(statement.actions, "*")]), false)])
    error_message = "A RESOURCE_CONTROL_POLICY takes only Deny statements with actions that name a service, such as s3:*. AWS refuses Allow, NotAction and a bare *. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(policy.type != "RESOURCE_CONTROL_POLICY" || alltrue([for statement in values(policy.statements) : statement.effect == "Deny" && length(statement.not_actions) == 0 && !contains(statement.actions, "*")]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(length(setsubtract(policy.ous, var.organizational_units)) == 0, false)])
    error_message = "policies[*].ous must be paths from organizational_units. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(length(setsubtract(policy.ous, var.organizational_units)) == 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.policies : policy == null || try(alltrue([for account in policy.accounts : contains(keys(var.accounts), account) || can(regex("^[0-9]{12}$", account))]), false)])
    error_message = "policies[*].accounts must be labels from accounts or 12-digit account IDs. Invalid keys: ${join(", ", [for key, policy in var.policies : key if !(policy == null || try(alltrue([for account in policy.accounts : contains(keys(var.accounts), account) || can(regex("^[0-9]{12}$", account))]), false))])}."
  }
}

variable "additional_policy_types" {
  description = "Policy types to switch on besides the ones in policies, for policies that another stack or tool attaches. With create_organization = true, any other type is switched off, which detaches all of its policies."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(setsubtract(var.additional_policy_types, ["AISERVICES_OPT_OUT_POLICY", "BACKUP_POLICY", "BEDROCK_POLICY", "CHATBOT_POLICY", "DECLARATIVE_POLICY_EC2", "GUARDDUTY_POLICY", "INSPECTOR_POLICY", "NETWORK_SECURITY_DIRECTOR_POLICY", "RESOURCE_CONTROL_POLICY", "S3_POLICY", "SECURITYHUB_POLICY", "SERVICE_CONTROL_POLICY", "TAG_POLICY", "UPGRADE_ROLLOUT_POLICY"])) == 0
    error_message = "additional_policy_types has an unknown type. Got: ${join(", ", [for type in var.additional_policy_types : coalesce(type, "null")])}."
  }
}

variable "delegated_administrators" {
  description = "Member accounts that manage a service for the whole organization: label from accounts, or account ID, to service principals such as config.amazonaws.com. The module switches on trusted access for them. Not for GuardDuty, Security Hub, Macie, Inspector and Detective: use delegated_admin_account_id of their module."
  type        = map(set(string))
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for account in keys(var.delegated_administrators) : contains(keys(var.accounts), account) || can(regex("^[0-9]{12}$", account))])
    error_message = "delegated_administrators keys must be labels from accounts or 12-digit account IDs. Invalid: ${join(", ", [for account in keys(var.delegated_administrators) : account if !(contains(keys(var.accounts), account) || can(regex("^[0-9]{12}$", account)))])}."
  }

  validation {
    condition     = alltrue([for services in values(var.delegated_administrators) : try(length(services) > 0 && alltrue([for service in services : can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.amazonaws\\.com$", service))]), false)])
    error_message = "delegated_administrators values must be service principals such as config.amazonaws.com. Invalid keys: ${join(", ", [for account, services in var.delegated_administrators : account if !try(length(services) > 0 && alltrue([for service in services : can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.amazonaws\\.com$", service))]), false)])}."
  }
}

variable "root_access_features" {
  description = "Central control of the root users of all member accounts: RootCredentialsManagement deletes and recovers their credentials, RootSessions runs root-only tasks in them. Empty leaves it off."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(setsubtract(var.root_access_features, ["RootCredentialsManagement", "RootSessions"])) == 0
    error_message = "root_access_features takes RootCredentialsManagement and RootSessions. Got: ${join(", ", [for feature in var.root_access_features : coalesce(feature, "null")])}."
  }
}

variable "resource_policy_json" {
  description = "Policy that lets member accounts manage parts of the organization, such as its policies. Null creates none."
  type        = string
  default     = null

  validation {
    condition     = var.resource_policy_json == null || (can(keys(jsondecode(var.resource_policy_json))) && length(coalesce(var.resource_policy_json, "x")) <= 40000)
    error_message = "resource_policy_json must be a JSON object of at most 40,000 characters. Got ${try(length(var.resource_policy_json), 0)} characters."
  }
}

variable "root_tags" {
  description = "Tags on the root of the organization, which no other resource can tag."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.root_tags) <= 50 && alltrue([for key, value in var.root_tags : length(key) >= 1 && length(key) <= 128 && !startswith(lower(key), "aws:") && try(length(value) <= 256, false)])
    error_message = "root_tags allow at most 50 entries with keys of 1 to 128 characters that do not start with aws:, and values of at most 256. Got ${length(var.root_tags)} entries."
  }
}

variable "management_account_settings" {
  description = "IAM settings of the management account: account_alias, password_policy, sts_token_version and outbound_federation_enabled, as in account-settings/iam. Null leaves the account alone. Member accounts call that module themselves."
  type = object({
    account_alias = optional(object({
      enabled = optional(bool)
      name    = optional(string)
    }))
    password_policy = optional(object({
      enabled                  = optional(bool)
      minimum_length           = optional(number)
      require_lowercase        = optional(bool)
      require_uppercase        = optional(bool)
      require_numbers          = optional(bool)
      require_symbols          = optional(bool)
      reuse_prevention         = optional(number)
      max_age_days             = optional(number)
      admin_reset_when_expired = optional(bool)
      users_can_change         = optional(bool)
    }))
    sts_token_version           = optional(string)
    outbound_federation_enabled = optional(bool)
  })
  default = null
}
