variable "application" {
  description = "First part of <application>-<environment>-<name>, which starts the names of the role and the alerts. Changing it replaces them."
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
  description = "Last part of <application>-<environment>-<name>. Letters, digits and _ . -. Changing it replaces the role and the alerts."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Additional tags for the encryption role and the alerts: the settings themselves take none. The tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws:, which AWS reserves."
  }
}

variable "encryption" {
  description = "Encryption of the names, columns and other details in the Data Catalog, not of the data: customer_key uses kms_key_arn, aws_key uses the key of AWS for Glue, off stores them without KMS. A change counts only for new objects, so old keys must stay."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key", "off"], var.encryption)
    error_message = "encryption must be customer_key, aws_key or off. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the catalog, in the same account and Region. Needed with encryption customer_key. It also encrypts the passwords of connections, unless password_key names another key. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed with encryption customer_key, and must be left out with aws_key and off."
  }
}

variable "encryption_role" {
  description = "Role with which Glue uses kms_key_arn, so that users of the catalog need no rights on the key. On by default with customer_key, and the module makes the role. create = false asks each user for rights on the key instead. role = { arn } uses your own. managed_policy_arns and permissions_boundary_arn are for the created role."
  type = object({
    create                   = optional(bool, true)
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.encryption_role.role == null || (can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.encryption_role.role.arn)) && length(var.encryption_role.managed_policy_arns) == 0 && var.encryption_role.permissions_boundary_arn == null)
    error_message = "encryption_role.role.arn must be the ARN of an IAM role, without managed_policy_arns and permissions_boundary_arn, which are for the role of the module."
  }

  validation {
    condition     = alltrue([for arn in concat(var.encryption_role.managed_policy_arns, compact([var.encryption_role.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "encryption_role.managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies."
  }

  validation {
    condition     = (var.encryption_role.role == null && length(var.encryption_role.managed_policy_arns) == 0 && var.encryption_role.permissions_boundary_arn == null) || (var.encryption_role.create && var.encryption == "customer_key")
    error_message = "encryption_role works only with create = true and encryption customer_key. The key of AWS cannot be used through a role."
  }
}

variable "password_key" {
  description = "Another KMS key, as { arn }, for the passwords of Glue connections. Null (default) uses kms_key_arn. Set it also to encrypt passwords with encryption aws_key or off. Who makes a connection needs kms:Encrypt on it, and jobs and crawlers need kms:Decrypt."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.password_key == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.password_key.arn))
    error_message = "password_key.arn must be the ARN of a KMS key, not an alias."
  }
}

variable "lake_formation" {
  description = "Settings of Lake Formation for this account and Region. Null (default) leaves them alone. **They overwrite what is there, also the list of admins.** admins may grant everything: add the role that runs Terraform. default_access decides who guards new databases and tables: iam (default) or lake_formation. cross_account_version is 3, 4 (default) or 5, and 5 cannot go back. full_table_access_engines lets jobs of analytics/glue with access.lake_formation, and other query engines, use whole tables. data_filtering = { account_ids, session_tag_values } lets EMR and other engines filter rows and columns themselves. log_query_roles writes the role of a query into the CloudTrail log of S3. trusted_account_ids may see the ARNs of your users in their logs."
  type = object({
    admins                    = set(string)
    read_only_admins          = optional(set(string), [])
    default_access            = optional(string, "iam")
    cross_account_version     = optional(number, 4)
    full_table_access_engines = optional(bool, false)
    data_filtering = optional(object({
      account_ids        = set(string)
      session_tag_values = optional(list(string), [])
    }), null)
    log_query_roles     = optional(bool, false)
    trusted_account_ids = optional(set(string), [])
  })
  default = null

  validation {
    condition     = var.lake_formation == null ? true : length(var.lake_formation.admins) >= 1 && length(var.lake_formation.admins) <= 30 && length(var.lake_formation.read_only_admins) <= 30
    error_message = "lake_formation needs 1 to 30 admins, and at most 30 read_only_admins."
  }

  validation {
    condition     = var.lake_formation == null ? true : alltrue([for arn in setunion(var.lake_formation.admins, var.lake_formation.read_only_admins) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/.+$", arn))])
    error_message = "lake_formation.admins and read_only_admins must be ARNs of IAM roles or users. People and groups of IAM Identity Center cannot be admins."
  }

  validation {
    condition     = var.lake_formation == null ? true : length(setintersection(var.lake_formation.admins, var.lake_formation.read_only_admins)) == 0
    error_message = "lake_formation: a role or user cannot be in admins and in read_only_admins."
  }

  validation {
    condition     = var.lake_formation == null ? true : contains(["iam", "lake_formation"], var.lake_formation.default_access)
    error_message = "lake_formation.default_access must be iam or lake_formation."
  }

  validation {
    condition     = var.lake_formation == null ? true : contains([3, 4, 5], var.lake_formation.cross_account_version)
    error_message = "lake_formation.cross_account_version must be 3, 4 or 5."
  }

  validation {
    condition     = try(var.lake_formation.data_filtering, null) == null ? true : length(var.lake_formation.data_filtering.account_ids) >= 1 && length(var.lake_formation.data_filtering.account_ids) <= 30 && alltrue([for value in var.lake_formation.data_filtering.session_tag_values : length(value) >= 1 && length(value) <= 255])
    error_message = "lake_formation.data_filtering needs 1 to 30 account_ids, and session_tag_values with 1 to 255 characters."
  }

  validation {
    condition     = var.lake_formation == null ? true : alltrue([for id in setunion(var.lake_formation.trusted_account_ids, try(var.lake_formation.data_filtering.account_ids, [])) : can(regex("^[0-9]{12}$", id))])
    error_message = "lake_formation.trusted_account_ids and data_filtering.account_ids must be account IDs with 12 digits."
  }
}

variable "identity_center" {
  description = "Connects Lake Formation with IAM Identity Center, as { instance_arn }, so that you can grant tables to people and groups. Null (default) is off. Another instance replaces the connection."
  type        = object({ instance_arn = string })
  default     = null

  validation {
    condition     = var.identity_center == null ? true : can(regex("^arn:aws[a-z-]*:sso:::instance/(sso)?ins-[A-Za-z0-9.-]{16}$", var.identity_center.instance_arn))
    error_message = "identity_center.instance_arn must be the ARN of an instance, arn:aws:sso:::instance/ssoins-..."
  }
}

variable "catalog_access" {
  description = "Roles and accounts that may use databases of this catalog with IAM rights, by a label, mostly from other accounts. Empty (default) shares nothing and makes no policy. principal_arns are roles, users or arn:aws:iam::<account>:root, databases are names, or * at the end of a name, and write adds changing tables. It opens only the catalog: the files need their own policy. For rights by column or row use grants of analytics/lake-formation."
  type = map(object({
    principal_arns = set(string)
    databases      = set(string)
    write          = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, access in var.catalog_access : can(regex("^[a-z][a-z0-9-]*$", label)) && length(access.principal_arns) > 0 && length(access.databases) > 0])
    error_message = "catalog_access entries need principal_arns and databases, and labels with lowercase letters, digits and -. Got ${join(", ", keys(var.catalog_access))}."
  }

  validation {
    condition     = alltrue(flatten([for access in values(var.catalog_access) : [for arn in access.principal_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[^*]+)$", arn))]]))
    error_message = "catalog_access[*].principal_arns must be ARNs of IAM roles, users or accounts (:root), without *."
  }

  validation {
    condition     = alltrue(flatten([for access in values(var.catalog_access) : [for database in access.databases : can(regex("^([a-z0-9_-]{1,254}\\*?|\\*)$", database))]]))
    error_message = "catalog_access[*].databases must be names with lowercase letters, digits, _ and -, with * only at the end."
  }
}

variable "zero_etl" {
  description = "Which sources zero-ETL integrations of AWS Glue may copy into this catalog, by a label. source_arns are DynamoDB tables or Glue connections, databases are names of databases with files in S3, and table_buckets names of table buckets of S3 Tables. Needed by zero_etl of analytics/glue. Empty (default) allows none."
  type = map(object({
    source_arns   = set(string)
    databases     = optional(set(string), [])
    table_buckets = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, entry in var.zero_etl : can(regex("^[a-z][a-z0-9-]*$", label)) && length(entry.source_arns) > 0 && length(entry.databases) + length(entry.table_buckets) > 0])
    error_message = "zero_etl entries need source_arns, and databases or table_buckets, and labels with lowercase letters, digits and -. Got ${join(", ", keys(var.zero_etl))}."
  }

  validation {
    condition     = alltrue(flatten([for entry in values(var.zero_etl) : [for arn in entry.source_arns : can(regex("^arn:aws[a-z-]*:(dynamodb:[a-z0-9-]+:[0-9]{12}:table|glue:[a-z0-9-]+:[0-9]{12}:connection)/[^*/]+$", arn))]]))
    error_message = "zero_etl[*].source_arns must be ARNs of DynamoDB tables or Glue connections, without *."
  }

  validation {
    condition     = alltrue(flatten([for entry in values(var.zero_etl) : concat([for database in entry.databases : can(regex("^[a-z0-9_-]{1,255}$", database))], [for bucket in entry.table_buckets : can(regex("^[a-z0-9-]{3,63}$", bucket))])]))
    error_message = "zero_etl[*].databases and table_buckets must be names with lowercase letters, digits and -, for databases also _, without *."
  }
}

variable "alerts" {
  description = "Messages to an SNS topic when somebody changes these settings, by your own label, off by default. events chooses encryption, lake_formation and sharing (all by default). It needs a CloudTrail trail. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["encryption", "lake_formation", "sharing"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.alerts) : can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-data-catalog-${label}") <= 64])
    error_message = "alerts labels need lowercase letters, digits and -, and <application>-<environment>-<name>-data-catalog-<label> at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn))])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : length(alert.events) > 0 && length(setsubtract(alert.events, ["encryption", "lake_formation", "sharing"])) == 0])
    error_message = "alerts[*].events must be some of encryption, lake_formation and sharing."
  }
}
