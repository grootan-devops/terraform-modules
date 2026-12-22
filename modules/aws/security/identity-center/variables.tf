variable "application" {
  description = "Application label. Rendered into the governance name application-environment-name and the Application tag."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.application))
    error_message = "application \"${var.application}\" must be lowercase letters, digits and single hyphens, for example \"payments\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or behaviour depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment \"${var.environment}\" is not allowed. Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Name of this module instance. Rendered into application-environment-name, used in the Name tag of each permission set. Permission set names themselves are the permission_sets keys."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name))
    error_message = "name \"${var.name}\" must be lowercase letters, digits and single hyphens, for example \"workforce\"."
  }
}

variable "tags" {
  description = "Additional tags for every permission set. Governance tags (Application, Environment, Name, ManagedBy) are merged last and cannot be overridden. Keys 1 to 128 characters, values at most 256, both from ASCII letters, digits, space and _ . : / = + - @; keys must not start with aws:."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(merge(var.tags, { Application = "", Environment = "", Name = "", ManagedBy = "" })) <= 46
    error_message = "tags has ${length(var.tags)} keys. With the 4 governance tags a permission set may carry at most 46 tags; remove keys."
  }

  # Identity Center TagResource limits. AWS allows Unicode letters, numbers and separators
  # ([\p{L}\p{Z}\p{N}_.:/=+\-@]); this module accepts the ASCII subset only.
  validation {
    condition     = alltrue([for key, value in var.tags : length(key) >= 1 && length(key) <= 128 && length(value) <= 256])
    error_message = "tags keys must be 1 to 128 characters and values at most 256 characters (Identity Center tag limits). Invalid keys: [${join(", ", [for key, value in var.tags : key if !(length(key) >= 1 && length(key) <= 128 && length(value) <= 256)])}]."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[-a-zA-Z0-9 _.:/=+@]*$", key)) && can(regex("^[-a-zA-Z0-9 _.:/=+@]*$", value))])
    error_message = "tags keys and values may contain only ASCII letters, digits, space and _ . : / = + - @ (Identity Center tag character set, ASCII form). Commas and # are not allowed. Invalid keys: [${join(", ", [for key, value in var.tags : key if !(can(regex("^[-a-zA-Z0-9 _.:/=+@]*$", key)) && can(regex("^[-a-zA-Z0-9 _.:/=+@]*$", value)))])}]."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: (reserved by AWS). Invalid keys: [${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}]."
  }
}

variable "instance_arn" {
  description = "ARN of the IAM Identity Center instance. When null, the module looks up the single instance in the provider's Region (the instance's home Region) and fails if it does not find exactly one."
  type        = string
  default     = null
  nullable    = true

  validation {
    condition     = var.instance_arn == null ? true : can(regex("^arn:aws(-[a-z]{1,5}){0,3}:sso:::instance/(sso)?ins-[a-zA-Z0-9-.]{16}$", var.instance_arn))
    error_message = "instance_arn \"${coalesce(var.instance_arn, "null")}\" is not an IAM Identity Center instance ARN. Expected arn:<partition>:sso:::instance/ssoins-<16 characters>."
  }
}

variable "permission_sets" {
  description = "Permission sets to create, keyed by permission set name (1 to 32 characters, ForceNew). description is 1 to 700 characters and relay_state 1 to 240 characters when set. session_duration is ISO-8601 in hours or minutes, between PT1H and PT12H, default PT1H. Policy attachments are non-exclusive. permissions_boundary takes exactly one of managed_policy_arn or customer_managed_policy. tags follow the same rules as the tags input."
  type = map(object({
    description         = optional(string, null)
    session_duration    = optional(string, "PT1H")
    relay_state         = optional(string, null)
    managed_policy_arns = optional(set(string), [])
    customer_managed_policies = optional(list(object({
      name = string
      path = optional(string, "/")
    })), [])
    inline_policy = optional(string, null)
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
    condition     = alltrue([for set_key in keys(var.permission_sets) : can(regex("^[A-Za-z0-9+=,.@_-]{1,32}$", set_key))])
    error_message = "permission_sets keys [${join(", ", [for set_key in keys(var.permission_sets) : set_key if !can(regex("^[A-Za-z0-9+=,.@_-]{1,32}$", set_key))])}] are not valid permission set names. Allowed: 1 to 32 characters from A-Z a-z 0-9 + = , . @ _ -."
  }

  validation {
    condition = alltrue([
      for set in values(var.permission_sets) : can(regex("^PT[1-9][0-9]*[HM]$", set.session_duration)) ? (
        endswith(set.session_duration, "H")
        ? tonumber(trimsuffix(trimprefix(set.session_duration, "PT"), "H")) <= 12
        : tonumber(trimsuffix(trimprefix(set.session_duration, "PT"), "M")) >= 60 && tonumber(trimsuffix(trimprefix(set.session_duration, "PT"), "M")) <= 720
      ) : false
    ])
    error_message = "permission_sets session_duration values [${join(", ", distinct([for set in values(var.permission_sets) : set.session_duration]))}] include an invalid value. Allowed: PT<n>H or PT<n>M between 1 hour and 12 hours (PT1H to PT12H, PT60M to PT720M)."
  }

  validation {
    condition     = alltrue([for set in values(var.permission_sets) : set.description == null ? true : length(set.description) >= 1 && length(set.description) <= 700])
    error_message = "permission_sets description must be 1 to 700 characters when set. Invalid in sets: [${join(", ", [for set_key, set in var.permission_sets : "${set_key} (${length(set.description)} characters)" if set.description == null ? false : length(set.description) < 1 || length(set.description) > 700])}]."
  }

  validation {
    condition     = alltrue([for set in values(var.permission_sets) : set.relay_state == null ? true : length(set.relay_state) >= 1 && length(set.relay_state) <= 240])
    error_message = "permission_sets relay_state must be 1 to 240 characters when set. Invalid in sets: [${join(", ", [for set_key, set in var.permission_sets : "${set_key} (${length(set.relay_state)} characters)" if set.relay_state == null ? false : length(set.relay_state) < 1 || length(set.relay_state) > 240])}]."
  }

  validation {
    condition = alltrue(flatten([
      for set in values(var.permission_sets) : concat(
        [for policy_arn in set.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", policy_arn))],
        [set.permissions_boundary == null ? true : (set.permissions_boundary.managed_policy_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", set.permissions_boundary.managed_policy_arn)))],
      )
    ]))
    error_message = "permission_sets managed_policy_arns and permissions_boundary.managed_policy_arn must be IAM managed policy ARNs (arn:<partition>:iam::aws:policy/<name> or arn:<partition>:iam::<12-digit account>:policy/<path><name>). Given: [${join(", ", flatten([for set in values(var.permission_sets) : concat(tolist(set.managed_policy_arns), set.permissions_boundary == null ? [] : compact([set.permissions_boundary.managed_policy_arn]))]))}]."
  }

  validation {
    condition = alltrue(flatten([
      for set in values(var.permission_sets) : concat(
        [for policy in set.customer_managed_policies : can(regex("^[\\w+=,.@-]{1,128}$", policy.name)) && can(regex("^/([!-~]*/)?$", policy.path))],
        [length(distinct([for policy in set.customer_managed_policies : policy.name])) == length(set.customer_managed_policies)],
        [set.permissions_boundary == null ? true : (set.permissions_boundary.customer_managed_policy == null ? true : can(regex("^[\\w+=,.@-]{1,128}$", set.permissions_boundary.customer_managed_policy.name)) && can(regex("^/([!-~]*/)?$", set.permissions_boundary.customer_managed_policy.path)))],
      )
    ]))
    error_message = "permission_sets customer managed policy references are invalid. Each name must match ^[\\w+=,.@-]{1,128}$ and be unique within its set; each path must start and end with \"/\" (default \"/\"). Given: [${join(", ", flatten([for set in values(var.permission_sets) : concat([for policy in set.customer_managed_policies : "${policy.path}${policy.name}"], set.permissions_boundary == null ? [] : (set.permissions_boundary.customer_managed_policy == null ? [] : ["${set.permissions_boundary.customer_managed_policy.path}${set.permissions_boundary.customer_managed_policy.name}"]))]))}]."
  }

  validation {
    condition     = alltrue([for set in values(var.permission_sets) : set.inline_policy == null ? true : can(jsondecode(set.inline_policy))])
    error_message = "permission_sets inline_policy must be valid JSON. Invalid in sets: [${join(", ", [for set_key, set in var.permission_sets : set_key if set.inline_policy != null && !can(jsondecode(set.inline_policy == null ? "{}" : set.inline_policy))])}]."
  }

  validation {
    condition = alltrue([
      for set in values(var.permission_sets) : set.permissions_boundary == null ? true : (
        (set.permissions_boundary.managed_policy_arn != null) != (set.permissions_boundary.customer_managed_policy != null)
      )
    ])
    error_message = "permission_sets permissions_boundary must set exactly one of managed_policy_arn or customer_managed_policy. Invalid in sets: [${join(", ", [for set_key, set in var.permission_sets : set_key if set.permissions_boundary != null && ((try(set.permissions_boundary.managed_policy_arn, null) != null) == (try(set.permissions_boundary.customer_managed_policy, null) != null))])}]."
  }

  validation {
    condition     = alltrue([for set in values(var.permission_sets) : length(merge(var.tags, set.tags, { Application = "", Environment = "", Name = "", ManagedBy = "" })) <= 46])
    error_message = "permission_sets [${join(", ", [for set_key, set in var.permission_sets : set_key if length(merge(var.tags, set.tags, { Application = "", Environment = "", Name = "", ManagedBy = "" })) > 46])}] would carry more than 46 tags (tags, the set's tags and the 4 governance tags). Remove keys."
  }

  # Same Identity Center tag rules as var.tags, applied to each set's tags (ASCII subset of
  # [\p{L}\p{Z}\p{N}_.:/=+\-@]).
  validation {
    condition     = alltrue(flatten([for set in values(var.permission_sets) : [for key, value in set.tags : length(key) >= 1 && length(key) <= 128 && length(value) <= 256]]))
    error_message = "permission_sets tags keys must be 1 to 128 characters and values at most 256 characters (Identity Center tag limits). Invalid: [${join(", ", flatten([for set_key, set in var.permission_sets : [for key, value in set.tags : "${set_key}: ${key}" if !(length(key) >= 1 && length(key) <= 128 && length(value) <= 256)]]))}]."
  }

  validation {
    condition     = alltrue(flatten([for set in values(var.permission_sets) : [for key, value in set.tags : can(regex("^[-a-zA-Z0-9 _.:/=+@]*$", key)) && can(regex("^[-a-zA-Z0-9 _.:/=+@]*$", value))]]))
    error_message = "permission_sets tags keys and values may contain only ASCII letters, digits, space and _ . : / = + - @ (Identity Center tag character set, ASCII form). Commas and # are not allowed. Invalid: [${join(", ", flatten([for set_key, set in var.permission_sets : [for key, value in set.tags : "${set_key}: ${key}" if !(can(regex("^[-a-zA-Z0-9 _.:/=+@]*$", key)) && can(regex("^[-a-zA-Z0-9 _.:/=+@]*$", value)))]]))}]."
  }

  validation {
    condition     = alltrue(flatten([for set in values(var.permission_sets) : [for key in keys(set.tags) : !startswith(lower(key), "aws:")]]))
    error_message = "permission_sets tags keys must not start with aws: (reserved by AWS). Invalid: [${join(", ", flatten([for set_key, set in var.permission_sets : [for key in keys(set.tags) : "${set_key}: ${key}" if startswith(lower(key), "aws:")]]))}]."
  }

  # Each set's Name tag is <application>-<environment>-<name>-<key>. Identity Center tag values allow
  # at most 256 characters and no comma (TagResource API), but permission set names may contain one.
  validation {
    condition     = alltrue([for set_key in keys(var.permission_sets) : length("${var.application}-${var.environment}-${var.name}-${set_key}") <= 256 && !strcontains(set_key, ",")])
    error_message = "permission_sets keys [${join(", ", [for set_key in keys(var.permission_sets) : set_key if length("${var.application}-${var.environment}-${var.name}-${set_key}") > 256 || strcontains(set_key, ",")])}] render a Name tag ${var.application}-${var.environment}-${var.name}-<key> that is longer than 256 characters or contains a comma. Identity Center tag values allow neither; shorten application or name, or remove the comma from the key."
  }
}

variable "existing_permission_set_arns" {
  description = "Permission sets that this module does not create (another stack or AWS), keyed by the name account_assignments uses in permission_set_key. A key must not also be a permission_sets key."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for permission_set_arn in values(var.existing_permission_set_arns) : can(regex("^arn:aws(-[a-z]{1,5}){0,3}:sso:::permissionSet/(sso)?ins-[a-zA-Z0-9-.]{16}/ps-[a-zA-Z0-9-./]{16}$", permission_set_arn))])
    error_message = "existing_permission_set_arns values [${join(", ", [for permission_set_arn in values(var.existing_permission_set_arns) : permission_set_arn if !can(regex("^arn:aws(-[a-z]{1,5}){0,3}:sso:::permissionSet/(sso)?ins-[a-zA-Z0-9-.]{16}/ps-[a-zA-Z0-9-./]{16}$", permission_set_arn))])}] are not permission set ARNs. Expected arn:<partition>:sso:::permissionSet/ssoins-<16 characters>/ps-<16 characters>."
  }

  validation {
    condition     = length(setintersection(keys(var.existing_permission_set_arns), keys(var.permission_sets))) == 0
    error_message = "existing_permission_set_arns keys [${join(", ", setintersection(keys(var.existing_permission_set_arns), keys(var.permission_sets)))}] are also permission_sets keys. Each permission_set_key must name one set only."
  }
}

variable "account_assignments" {
  description = "Assignments of a permission set to a principal for one AWS account, keyed by a stable assignment key. permission_set_key names a permission_sets or existing_permission_set_arns key. principal_type is GROUP (recommended) or USER; principal_id is the Identity Store ID of the group or user; account_id is the 12-digit target account."
  type = map(object({
    permission_set_key = string
    principal_type     = string
    principal_id       = string
    account_id         = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for assignment in values(var.account_assignments) : contains(["USER", "GROUP"], assignment.principal_type)])
    error_message = "account_assignments principal_type values [${join(", ", distinct([for assignment in values(var.account_assignments) : assignment.principal_type]))}] include an invalid value. Allowed values: USER, GROUP."
  }

  validation {
    condition     = alltrue([for assignment in values(var.account_assignments) : can(regex("^([0-9a-f]{10}-)?[A-Fa-f0-9]{8}-[A-Fa-f0-9]{4}-[A-Fa-f0-9]{4}-[A-Fa-f0-9]{4}-[A-Fa-f0-9]{12}$", assignment.principal_id))])
    error_message = "account_assignments principal_id values [${join(", ", [for assignment in values(var.account_assignments) : assignment.principal_id if !can(regex("^([0-9a-f]{10}-)?[A-Fa-f0-9]{8}-[A-Fa-f0-9]{4}-[A-Fa-f0-9]{4}-[A-Fa-f0-9]{4}-[A-Fa-f0-9]{12}$", assignment.principal_id))])}] are not Identity Store IDs. Expected a GUID, optionally prefixed by 10 hex characters and a hyphen."
  }

  validation {
    condition     = alltrue([for assignment in values(var.account_assignments) : can(regex("^[0-9]{12}$", assignment.account_id))])
    error_message = "account_assignments account_id values [${join(", ", [for assignment in values(var.account_assignments) : assignment.account_id if !can(regex("^[0-9]{12}$", assignment.account_id))])}] are not 12-digit AWS account IDs."
  }

  validation {
    condition     = alltrue([for assignment in values(var.account_assignments) : contains(concat(keys(var.permission_sets), keys(var.existing_permission_set_arns)), assignment.permission_set_key)])
    error_message = "account_assignments permission_set_key values [${join(", ", distinct([for assignment in values(var.account_assignments) : assignment.permission_set_key if !contains(concat(keys(var.permission_sets), keys(var.existing_permission_set_arns)), assignment.permission_set_key)]))}] are not keys of permission_sets or existing_permission_set_arns. Known keys: [${join(", ", concat(keys(var.permission_sets), keys(var.existing_permission_set_arns)))}]."
  }

  validation {
    condition = length(distinct([
      for assignment in values(var.account_assignments) : join(",", [
        assignment.principal_type,
        lower(assignment.principal_id),
        assignment.account_id,
        lookup(var.existing_permission_set_arns, assignment.permission_set_key, "set:${assignment.permission_set_key}"),
      ])
    ])) == length(var.account_assignments)
    error_message = "account_assignments has keys that describe the same principal, account and permission set. AWS identifies an assignment by that tuple, so each tuple must appear under one key only."
  }
}
