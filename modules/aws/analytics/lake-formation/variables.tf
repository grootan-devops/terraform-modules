variable "application" {
  description = "Application name. Used in the rendered label <application>-<environment>-<name>, which is the module's name output. Letters, digits, hyphens and underscores."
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
  description = "Name part of the rendered label <application>-<environment>-<name>. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the Glue Data Catalog. Required. Create the key with security/kms at the root of your stack and pass its arn. Only the key ARN form is accepted; key IDs and aliases are rejected."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Aliases and AWS managed keys are not accepted. Got \"${var.kms_key_arn}\"."
  }
}

variable "data_lake_admins" {
  description = "IAM role or user ARNs that become Lake Formation data lake administrators. Required, at least one. Administrators can grant any permission, so keep the list short."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.data_lake_admins) >= 1 && alltrue([for arn in var.data_lake_admins : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[A-Za-z0-9+=,.@_/-]+$", arn))])
    error_message = "data_lake_admins must hold at least one IAM role or user ARN (arn:<partition>:iam::<12-digit account>:role/<name> or :user/<name>). Got ${jsonencode(var.data_lake_admins)}."
  }
}

variable "locations" {
  description = "S3 locations to register with Lake Formation, keyed by stable string. s3_arn is the bucket or prefix ARN (arn:<partition>:s3:::<bucket>[/<prefix>]). Set exactly one of role_arn (an IAM role that trusts lakeformation.amazonaws.com and reads the location) or use_service_linked_role = true."
  type = map(object({
    s3_arn                  = string
    role_arn                = optional(string, null)
    use_service_linked_role = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.locations) : can(regex("^[A-Za-z][A-Za-z0-9_-]{0,63}$", key))])
    error_message = "locations keys ${jsonencode([for key in keys(var.locations) : key if !can(regex("^[A-Za-z][A-Za-z0-9_-]{0,63}$", key))])} are invalid. Allowed: start with a letter, then letters, digits, hyphens or underscores, at most 64 characters."
  }

  validation {
    condition     = alltrue([for location in values(var.locations) : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9](/.*)?$", location.s3_arn))])
    error_message = "locations s3_arn values ${jsonencode({ for key, location in var.locations : key => location.s3_arn if !can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9](/.*)?$", location.s3_arn)) })} are not S3 ARNs. Allowed: arn:<partition>:s3:::<bucket> or arn:<partition>:s3:::<bucket>/<prefix>."
  }

  validation {
    condition     = alltrue([for location in values(var.locations) : (location.role_arn != null) != location.use_service_linked_role])
    error_message = "Each locations entry must set exactly one of role_arn or use_service_linked_role = true. Entries that break this: ${jsonencode([for key, location in var.locations : key if(location.role_arn != null) == location.use_service_linked_role])}."
  }

  validation {
    condition     = alltrue([for location in values(var.locations) : location.role_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", location.role_arn))])
    error_message = "locations role_arn values must be IAM role ARNs (arn:<partition>:iam::<12-digit account>:role/<name>)."
  }
}

variable "database_grants" {
  description = "Database permissions keyed by stable string. principal_arn is an IAM role or user ARN. permissions and permissions_with_grant_option use the database set: ALL, ALTER, CREATE_TABLE, DESCRIBE, DROP. Grant options must be a subset of permissions."
  type = map(object({
    principal_arn                 = string
    database_name                 = string
    permissions                   = list(string)
    permissions_with_grant_option = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for g in values(var.database_grants) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[A-Za-z0-9+=,.@_/-]+$", g.principal_arn))])
    error_message = "database_grants principal_arn values must be IAM role or user ARNs. Got ${jsonencode({ for key, g in var.database_grants : key => g.principal_arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[A-Za-z0-9+=,.@_/-]+$", g.principal_arn)) })}."
  }

  validation {
    condition     = alltrue([for g in values(var.database_grants) : length(g.permissions) >= 1 && alltrue([for p in g.permissions : contains(["ALL", "ALTER", "CREATE_TABLE", "DESCRIBE", "DROP"], p)])])
    error_message = "database_grants permissions must be non-empty and drawn from ALL, ALTER, CREATE_TABLE, DESCRIBE, DROP. Got ${jsonencode({ for key, g in var.database_grants : key => g.permissions })}."
  }

  validation {
    condition     = alltrue([for g in values(var.database_grants) : length(setsubtract(g.permissions_with_grant_option, g.permissions)) == 0])
    error_message = "database_grants permissions_with_grant_option must be a subset of permissions. Entries that break this: ${jsonencode([for key, g in var.database_grants : key if length(setsubtract(g.permissions_with_grant_option, g.permissions)) > 0])}."
  }
}

variable "table_grants" {
  description = "Table permissions keyed by stable string. table_name = null grants the permissions on every table in database_name (a wildcard grant). permissions use the table set: ALL, ALTER, DELETE, DESCRIBE, DROP, INSERT, SELECT. Grant options must be a subset of permissions."
  type = map(object({
    principal_arn                 = string
    database_name                 = string
    table_name                    = optional(string, null)
    permissions                   = list(string)
    permissions_with_grant_option = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for g in values(var.table_grants) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[A-Za-z0-9+=,.@_/-]+$", g.principal_arn))])
    error_message = "table_grants principal_arn values must be IAM role or user ARNs. Got ${jsonencode({ for key, g in var.table_grants : key => g.principal_arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[A-Za-z0-9+=,.@_/-]+$", g.principal_arn)) })}."
  }

  validation {
    condition     = alltrue([for g in values(var.table_grants) : length(g.permissions) >= 1 && alltrue([for p in g.permissions : contains(["ALL", "ALTER", "DELETE", "DESCRIBE", "DROP", "INSERT", "SELECT"], p)])])
    error_message = "table_grants permissions must be non-empty and drawn from ALL, ALTER, DELETE, DESCRIBE, DROP, INSERT, SELECT. Got ${jsonencode({ for key, g in var.table_grants : key => g.permissions })}."
  }

  validation {
    condition     = alltrue([for g in values(var.table_grants) : length(setsubtract(g.permissions_with_grant_option, g.permissions)) == 0])
    error_message = "table_grants permissions_with_grant_option must be a subset of permissions. Entries that break this: ${jsonencode([for key, g in var.table_grants : key if length(setsubtract(g.permissions_with_grant_option, g.permissions)) > 0])}."
  }
}

variable "location_grants" {
  description = "Data location permissions keyed by stable string. location_arn must be the s3_arn of an entry in locations. permissions default to DATA_LOCATION_ACCESS, the only location permission. Grant options must be a subset of permissions."
  type = map(object({
    principal_arn                 = string
    location_arn                  = string
    permissions                   = optional(list(string), ["DATA_LOCATION_ACCESS"])
    permissions_with_grant_option = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for g in values(var.location_grants) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[A-Za-z0-9+=,.@_/-]+$", g.principal_arn))])
    error_message = "location_grants principal_arn values must be IAM role or user ARNs. Got ${jsonencode({ for key, g in var.location_grants : key => g.principal_arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[A-Za-z0-9+=,.@_/-]+$", g.principal_arn)) })}."
  }

  validation {
    condition     = alltrue([for g in values(var.location_grants) : length(g.permissions) >= 1 && alltrue([for p in g.permissions : p == "DATA_LOCATION_ACCESS"])])
    error_message = "location_grants permissions must be DATA_LOCATION_ACCESS. Got ${jsonencode({ for key, g in var.location_grants : key => g.permissions })}."
  }

  validation {
    condition     = alltrue([for g in values(var.location_grants) : length(setsubtract(g.permissions_with_grant_option, g.permissions)) == 0])
    error_message = "location_grants permissions_with_grant_option must be a subset of permissions. Entries that break this: ${jsonencode([for key, g in var.location_grants : key if length(setsubtract(g.permissions_with_grant_option, g.permissions)) > 0])}."
  }

  validation {
    condition     = alltrue([for g in values(var.location_grants) : contains([for location in values(var.locations) : location.s3_arn], g.location_arn)])
    error_message = "location_grants location_arn values must match an s3_arn in locations, because the grant needs a registered location. Entries that break this: ${jsonencode([for key, g in var.location_grants : g.location_arn if !contains([for location in values(var.locations) : location.s3_arn], g.location_arn)])}."
  }
}
