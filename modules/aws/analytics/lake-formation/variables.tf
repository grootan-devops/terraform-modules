variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new role and new row filters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and have only letters, digits, _ and -. Got \"${var.application}\"."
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
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new role and new row filters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "<application>-<environment>-<name> must be at most 200 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags for the role, at most 46. The governance tags Application, Environment, Name and ManagedBy always win. For tags of data see data_tags."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 and the module adds 4). Got ${length(var.tags)}."
  }

  validation {
    condition     = length([for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)]) == 0
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)])}."
  }
}

variable "locations" {
  description = "Folders in S3 that Lake Formation guards, by label. bucket_arn, prefix (whole bucket) such as gold/, write (true) lets the role of the location also write, kms_key_arns of the files. hybrid = true (default) changes nothing for others: only roles with opt_in in grants are guarded, and everybody else goes on with IAM. **hybrid = false closes the folder for everybody without a grant.** creators, a label to an ARN, may make databases and tables there. A changed bucket_arn, prefix or hybrid registers the folder again. Not for S3 Tables: account-settings/s3 registers those."
  type = map(object({
    bucket_arn   = string
    prefix       = optional(string, "")
    hybrid       = optional(bool, true)
    write        = optional(bool, true)
    kms_key_arns = optional(list(string), [])
    creators     = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, location in var.locations : can(regex("^[a-z][a-z0-9-]*$", label)) && can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", location.bucket_arn))])
    error_message = "locations need bucket_arn, the ARN of a bucket, and labels with lowercase letters, digits and -. Got ${jsonencode({ for label, location in var.locations : label => location.bucket_arn })}."
  }

  validation {
    condition     = alltrue([for location in values(var.locations) : location.prefix == "" || (can(regex("^[^/*].*/$", location.prefix)) && !strcontains(location.prefix, "//") && !strcontains(location.prefix, "*"))])
    error_message = "locations[*].prefix must be a folder such as gold/, with / at the end, not at the start, and without *. Got ${jsonencode({ for label, location in var.locations : label => location.prefix })}."
  }

  validation {
    condition     = alltrue(flatten([for location in values(var.locations) : [for arn in location.kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", arn))]]))
    error_message = "locations[*].kms_key_arns must be ARNs of KMS keys, not aliases."
  }

  validation {
    condition     = alltrue(flatten([for location in values(var.locations) : [for who in values(location.creators) : can(regex("^(arn:aws[a-z-]*:iam::[0-9]{12}:((role|user)/.+|saml-provider/[^:]+:(user|group)/.+)|arn:aws[a-z-]*:identitystore:::group/.+|arn:aws[a-z-]*:quicksight:[a-z0-9-]+:[0-9]{12}:(user|group)/.+|arn:aws[a-z-]*:organizations::[0-9]{12}:(organization|ou)/.+|[0-9]{12}(:IAMPrincipals)?)$", who))]]))
    error_message = "locations[*].creators must be ARNs of roles, users or groups, or account IDs."
  }
}

variable "database_creators" {
  description = "Who may make databases in the catalog of this account, by a label: the ARN of a role, user or group of this account, such as a job that makes its own databases. Who makes a database may do everything with it. For a database in a guarded folder the role must also be in creators of the location."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for label, who in var.database_creators : can(regex("^[a-z][a-z0-9-]*$", label)) && can(regex("^(arn:aws[a-z-]*:iam::[0-9]{12}:((role|user)/.+|saml-provider/[^:]+:(user|group)/.+)|arn:aws[a-z-]*:identitystore:::group/.+)$", who))])
    error_message = "database_creators must be ARNs of IAM roles or users, or of groups of IAM Identity Center, with labels of lowercase letters, digits and -."
  }

  validation {
    condition     = length(distinct(values(var.database_creators))) == length(var.database_creators)
    error_message = "database_creators names the same role, user or group twice."
  }
}

variable "location_role" {
  description = "Role with which Lake Formation reads and writes the locations. The module makes one with only these folders and keys. role = { arn } uses your own. managed_policy_arns and permissions_boundary_arn are for the role of the module. Another role registers the locations again."
  type = object({
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.location_role.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.location_role.role.arn)) && length(var.location_role.managed_policy_arns) == 0 && var.location_role.permissions_boundary_arn == null
    error_message = "location_role.role.arn must be the ARN of an IAM role, without managed_policy_arns and permissions_boundary_arn, which are for the role of the module."
  }

  validation {
    condition     = alltrue([for arn in concat(var.location_role.managed_policy_arns, compact([var.location_role.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "location_role.managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies."
  }
}

variable "data_tags" {
  description = "Tags for data (LF-Tags) and the values that each may have, such as { layer = [\"bronze\", \"silver\", \"gold\"] }. Only lowercase. They exist once per account and Region, so define each one in only one call. They are not the tags of the bill."
  type        = map(set(string))
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key, values in var.data_tags : can(regex("^[a-z0-9_.:/=+@%-]{1,50}$", key)) && length(values) >= 1 && length(values) <= 1000 && alltrue([for value in values : can(regex("^[a-z0-9_.:/=+@%-]{1,50}$", value))])])
    error_message = "data_tags need 1 to 1000 values each. Keys and values have 1 to 50 lowercase letters, digits and _ . : / = + @ % -, because AWS stores them in lowercase. Got ${jsonencode(var.data_tags)}."
  }
}

variable "tagged" {
  description = "Which data has which tags, by label: database, table (null for the whole database), columns (null for the whole table), table_bucket_arn for S3 Tables, and tags with one value each, such as { layer = \"gold\" }. Tables take over the tags of their database, and columns those of their table. The tags must exist: in data_tags, or made elsewhere."
  type = map(object({
    database         = string
    table            = optional(string, null)
    columns          = optional(set(string), null)
    table_bucket_arn = optional(string, null)
    tags             = map(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for entry in values(var.tagged) : length(entry.database) >= 1 && length(entry.tags) >= 1 && length(entry.tags) <= 50 && (entry.columns == null ? true : entry.table != null && length(entry.columns) > 0)])
    error_message = "tagged needs a database and 1 to 50 tags, and columns need a table. Got ${jsonencode(var.tagged)}."
  }

  validation {
    condition     = alltrue(flatten([for entry in values(var.tagged) : [for key, value in entry.tags : contains(keys(var.data_tags), key) ? contains(var.data_tags[key], value) : key == lower(key) && value == lower(value)]]))
    error_message = "tagged[*].tags: the value must be one of data_tags, and all in lowercase. Got ${jsonencode({ for label, entry in var.tagged : label => entry.tags })}."
  }

  validation {
    condition     = alltrue([for entry in values(var.tagged) : entry.table_bucket_arn == null ? true : can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9-]{3,63}$", entry.table_bucket_arn))])
    error_message = "tagged[*].table_bucket_arn must be the ARN of a table bucket of S3 Tables."
  }

  validation {
    condition     = length(distinct([for entry in values(var.tagged) : jsonencode([entry.table_bucket_arn, entry.database, entry.table, entry.columns])])) == length(var.tagged)
    error_message = "tagged has the same data twice. Put all tags of one database, table or list of columns into one entry."
  }
}

variable "grants" {
  description = "Who may do what, by label. to: a label to the ARN of a role, user, group of IAM Identity Center (arn:aws:identitystore:::group/<id>), organization or OU, or an account ID. What: database alone, database with tables or all_tables, or data_tags such as { layer = [\"gold\"] } in place of a database. table_bucket_arn for S3 Tables, where the database is the namespace, and account_id for a database that another account shares. access: see (names and columns), read (default), write, create_tables or manage. columns or without_columns, and rows, such as country = 'DE', limit reading. can_grant (false) lets them pass it on. opt_in = true is needed in hybrid locations. See the README for what fits together."
  type = map(object({
    to               = map(string)
    database         = optional(string, null)
    tables           = optional(set(string), [])
    all_tables       = optional(bool, false)
    data_tags        = optional(map(set(string)), {})
    table_bucket_arn = optional(string, null)
    account_id       = optional(string, null)
    access           = optional(string, "read")
    columns          = optional(set(string), [])
    without_columns  = optional(set(string), [])
    rows             = optional(string, null)
    can_grant        = optional(bool, false)
    opt_in           = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, grant in var.grants : can(regex("^[a-z][a-z0-9-]*$", label)) && length(grant.to) > 0 && alltrue([for key in keys(grant.to) : can(regex("^[a-z][a-z0-9-]*$", key))])])
    error_message = "grants need at least one entry in to, and labels with lowercase letters, digits and -. Got ${jsonencode({ for label, grant in var.grants : label => keys(grant.to) })}."
  }

  validation {
    condition     = alltrue(flatten([for grant in values(var.grants) : [for who in values(grant.to) : can(regex("^(arn:aws[a-z-]*:iam::[0-9]{12}:((role|user)/.+|saml-provider/[^:]+:(user|group)/.+)|arn:aws[a-z-]*:identitystore:::group/.+|arn:aws[a-z-]*:quicksight:[a-z0-9-]+:[0-9]{12}:(user|group)/.+|arn:aws[a-z-]*:organizations::[0-9]{12}:(organization|ou)/.+|[0-9]{12}(:IAMPrincipals)?)$", who))]]))
    error_message = "grants[*].to must be ARNs of IAM roles or users, groups of IAM Identity Center (arn:aws:identitystore:::group/<id>), organizations or OUs, or account IDs with 12 digits. Single users of IAM Identity Center do not work with the provider yet: use a group."
  }

  validation {
    condition     = alltrue([for grant in values(var.grants) : (grant.database != null) != (length(grant.data_tags) > 0) && !(length(grant.tables) > 0 && grant.all_tables) && (grant.database != null || (length(grant.tables) == 0 && !grant.all_tables && grant.table_bucket_arn == null && grant.account_id == null)) && !(grant.table_bucket_arn != null && grant.account_id != null)])
    error_message = "grants need either database or data_tags. tables, all_tables, table_bucket_arn and account_id go with database, tables not with all_tables, and table_bucket_arn not with account_id."
  }

  validation {
    condition     = alltrue([for grant in values(var.grants) : contains(length(grant.data_tags) > 0 ? ["see", "read", "write", "create_tables", "manage"] : length(grant.tables) > 0 || grant.all_tables ? ["see", "read", "write", "manage"] : ["see", "create_tables", "manage"], grant.access)])
    error_message = "grants[*].access must be see, read, write or manage for tables, see, create_tables or manage for a database alone, and any of them for data_tags. Got ${jsonencode({ for label, grant in var.grants : label => grant.access })}."
  }

  validation {
    condition     = alltrue([for grant in values(var.grants) : length(grant.columns) + length(grant.without_columns) == 0 && grant.rows == null ? true : grant.access == "read" && length(grant.tables) > 0 && !(length(grant.columns) > 0 && length(grant.without_columns) > 0)])
    error_message = "grants[*].columns, without_columns and rows need tables and access = read, and only one of columns and without_columns. Who may write a table always sees all of it."
  }

  validation {
    condition     = alltrue([for grant in values(var.grants) : !(grant.can_grant && length(grant.without_columns) > 0)])
    error_message = "grants[*].can_grant does not work with without_columns. AWS wants columns there."
  }

  validation {
    condition     = alltrue([for grant in values(var.grants) : grant.rows == null ? true : length(trimspace(grant.rows)) > 0])
    error_message = "grants[*].rows must be a condition such as country = 'DE'. Leave it out for all rows."
  }

  validation {
    condition     = alltrue([for grant in values(var.grants) : alltrue([for key, values in grant.data_tags : length(values) >= 1 && length(values) <= 50 && key == lower(key) && alltrue([for value in values : contains(keys(var.data_tags), key) ? contains(var.data_tags[key], value) : value == lower(value)])])])
    error_message = "grants[*].data_tags need 1 to 50 values each, which must be in the input data_tags when it has the key, and all in lowercase. Got ${jsonencode({ for label, grant in var.grants : label => grant.data_tags })}."
  }

  validation {
    condition     = alltrue([for grant in values(var.grants) : (grant.table_bucket_arn == null ? true : can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9-]{3,63}$", grant.table_bucket_arn))) && (grant.account_id == null ? true : can(regex("^[0-9]{12}$", grant.account_id)))])
    error_message = "grants[*].table_bucket_arn must be the ARN of a table bucket of S3 Tables, and account_id has 12 digits."
  }

  validation {
    condition     = alltrue([for grant in values(var.grants) : !(grant.access == "manage" && grant.database != null && length(grant.tables) == 0 && !grant.all_tables && anytrue([for who in values(grant.to) : can(regex("^([0-9]{12}$|arn:aws[a-z-]*:organizations::)", who))]))])
    error_message = "AWS does not let another account or organization delete a database, so they cannot get access = manage on it. Use create_tables, or manage on tables."
  }

  validation {
    condition     = alltrue([for grant in values(var.grants) : !grant.opt_in || (length(grant.data_tags) == 0 && alltrue([for who in values(grant.to) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/", who))]))])
    error_message = "grants[*].opt_in works for roles and users of this account, and not with data_tags."
  }
}
