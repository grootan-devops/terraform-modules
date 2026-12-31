variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes jobs, crawlers and connections again, and is refused when databases exist."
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
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes jobs, crawlers and connections again, and is refused when databases exist."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 120
    error_message = "<application>-<environment>-<name> must be at most 120 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "encryption" {
  description = "Encryption of what jobs and crawlers write to S3, of job bookmarks and of the logs: customer_key uses kms_key_arn. aws_key leaves files to the setting of their bucket, and AWS encrypts the rest. The Data Catalog has its own setting in account-settings/data-catalog."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key. Jobs write their S3 files with it, also into buckets that have another key by default, so readers need this key. Needed with encryption customer_key. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed with encryption customer_key, and must be left out with aws_key."
  }
}

variable "databases" {
  description = "Databases of the Glue Data Catalog, by label: name (default <application>_<environment>_<name>_<label>), description and location, an S3 folder for tables without an own one. Namespaces of storage/s3/table are not made here. A new name is refused, because AWS would delete the list of tables."
  type = map(object({
    name        = optional(string, null)
    description = optional(string, null)
    location    = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.databases : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)]) == 0
    error_message = "databases labels start with a lowercase letter and have only lowercase letters, digits and -, at most 40. Wrong: ${join(", ", [for label, item in var.databases : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.databases : label if !try(item.name == null ? true : can(regex("^[a-z0-9_]{1,255}$", item.name)), false)]) == 0
    error_message = "databases[*].name has only lowercase letters, digits and _, at most 255. Wrong: ${join(", ", [for label, item in var.databases : label if !try(item.name == null ? true : can(regex("^[a-z0-9_]{1,255}$", item.name)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.databases : label if !try(item.location == null ? true : can(regex("^s3://[a-z0-9.-]+/(.*/)?$", item.location)), false)]) == 0
    error_message = "databases[*].location must be an S3 folder, s3://<bucket>/<folder>/. Wrong: ${join(", ", [for label, item in var.databases : label if !try(item.location == null ? true : can(regex("^s3://[a-z0-9.-]+/(.*/)?$", item.location)), false)])}."
  }
}

variable "linked_databases" {
  description = "Databases of another account or Region that shall look like your own, by label (AWS calls this a resource link). account_id is the owner and database the name there, region only for another Region. name is the name here (default <application>_<environment>_<name>_<label>). The owner must share it first. The label works in access of jobs."
  type = map(object({
    name       = optional(string, null)
    account_id = string
    database   = string
    region     = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.linked_databases : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)) && !contains(keys(var.databases), label), false)]) == 0
    error_message = "linked_databases labels start with a lowercase letter, have only lowercase letters, digits and -, at most 40, and are not in databases too. Wrong: ${join(", ", [for label, item in var.linked_databases : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)) && !contains(keys(var.databases), label), false)])}."
  }

  validation {
    condition     = length([for label, item in var.linked_databases : label if !try(alltrue([for name in compact([item.name, item.database]) : can(regex("^[a-z0-9_-]{1,255}$", name))]) && length(item.database) > 0, false)]) == 0
    error_message = "linked_databases[*].name and database have only lowercase letters, digits, _ and -, at most 255. Wrong: ${join(", ", [for label, item in var.linked_databases : label if !try(alltrue([for name in compact([item.name, item.database]) : can(regex("^[a-z0-9_-]{1,255}$", name))]) && length(item.database) > 0, false)])}."
  }

  validation {
    condition     = length([for label, item in var.linked_databases : label if !try(can(regex("^[0-9]{12}$", item.account_id)) && (item.region == null ? true : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", item.region))), false)]) == 0
    error_message = "linked_databases[*].account_id must be an account ID of 12 digits, and region a Region such as eu-west-1. Wrong: ${join(", ", [for label, item in var.linked_databases : label if !try(can(regex("^[0-9]{12}$", item.account_id)) && (item.region == null ? true : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", item.region))), false)])}."
  }
}

variable "tables" {
  description = "Tables that Terraform defines, by label. Tables that a job or crawler makes do not belong here. database is a label of databases or the name of another one, name is the label by default. format is iceberg (default, a real table that jobs change) or parquet, json, csv, orc or avro for files that lie in location. columns are name, type (Iceberg or Hive type), comment and required (only iceberg). partition_by is for iceberg: column and transform (identity, day, bucket[16] ...). sort_by is for iceberg too: column, direction (asc or desc), nulls (first or last) and transform. key_columns name the columns, all required, that make a row unique, for engines that update rows; AWS does not check it. partition_keys is for the others. properties and serde_parameters are passed on. optimize is only for iceberg and on by default: AWS joins small files, deletes snapshots older than snapshot_days (5) except keep_snapshots (1), and files in location that the table does not know after orphan_days (3), so nothing else may write there. every_hours (24, from 3 to 168) says how often it cleans up. compaction = { strategy, min_files, min_deletes } is for how files are joined: binpack (default), or sort or z-order for a table with sort_by, from 100 files in a partition or files with 1 deleted row. enabled = false switches it off, and is needed in Regions without it. kms_key = { arn } is the key of the bucket, for optimize. Location, columns, partition_by, sort_by and key_columns of an Iceberg table are only for the first time: later use ALTER TABLE in a job."
  type = map(object({
    database    = string
    name        = optional(string, null)
    location    = string
    format      = optional(string, "iceberg")
    description = optional(string, null)
    columns = list(object({
      name     = string
      type     = string
      comment  = optional(string, null)
      required = optional(bool, false)
    }))
    partition_by = optional(list(object({
      column    = string
      transform = optional(string, "identity")
    })), [])
    sort_by = optional(list(object({
      column    = string
      direction = optional(string, "asc")
      nulls     = optional(string, "first")
      transform = optional(string, "identity")
    })), [])
    key_columns = optional(list(string), [])
    partition_keys = optional(list(object({
      name = string
      type = string
    })), [])
    properties       = optional(map(string), {})
    serde_parameters = optional(map(string), {})
    optimize = optional(object({
      enabled       = optional(bool, true)
      snapshot_days = optional(number, 5)
      every_hours   = optional(number, 24)
      compaction = optional(object({
        strategy    = optional(string, "binpack")
        min_files   = optional(number, 100)
        min_deletes = optional(number, 1)
      }), null)
      keep_snapshots = optional(number, 1)
      orphan_days    = optional(number, 3)
    }), {})
    kms_key = optional(object({ arn = string }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.tables : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)]) == 0
    error_message = "tables labels start with a lowercase letter and have only lowercase letters, digits and -, at most 40. Wrong: ${join(", ", [for label, item in var.tables : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.tables : label if !try(can(regex("^[a-z0-9_]{1,255}$", coalesce(item.name, replace(label, "-", "_")))) && length(item.database) > 0, false)]) == 0
    error_message = "tables[*].name has only lowercase letters, digits and _, and database must not be empty. Wrong: ${join(", ", [for label, item in var.tables : label if !try(can(regex("^[a-z0-9_]{1,255}$", coalesce(item.name, replace(label, "-", "_")))) && length(item.database) > 0, false)])}."
  }

  validation {
    condition     = length([for label, item in var.tables : label if !try(contains(["iceberg", "parquet", "json", "csv", "orc", "avro"], item.format) && can(regex("^s3://[a-z0-9.-]+/.+/$", item.location)), false)]) == 0
    error_message = "tables[*].format must be iceberg, parquet, json, csv, orc or avro, and location an S3 folder with / at the end. Wrong: ${join(", ", [for label, item in var.tables : label if !try(contains(["iceberg", "parquet", "json", "csv", "orc", "avro"], item.format) && can(regex("^s3://[a-z0-9.-]+/.+/$", item.location)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.tables : label if !try(length(item.columns) > 0 && length(distinct([for column in item.columns : column.name])) == length(item.columns) && alltrue([for column in item.columns : column.name == lower(column.name) && length(column.type) > 0]), false)]) == 0
    error_message = "tables[*].columns needs at least one column, with lowercase names that are there once. Wrong: ${join(", ", [for label, item in var.tables : label if !try(length(item.columns) > 0 && length(distinct([for column in item.columns : column.name])) == length(item.columns) && alltrue([for column in item.columns : column.name == lower(column.name) && length(column.type) > 0]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.tables : label if !try(item.format == "iceberg" ? length(item.partition_keys) + length(item.serde_parameters) == 0 && alltrue([for part in item.partition_by : contains([for column in item.columns : column.name], part.column) && can(regex("^(identity|year|month|day|hour|void|bucket\\[[0-9]+\\]|truncate\\[[0-9]+\\])$", part.transform))]) : length(item.partition_by) == 0 && alltrue([for column in item.columns : !column.required]), false)]) == 0
    error_message = "tables: iceberg takes partition_by with a name of columns and a known transform. The other formats take partition_keys and serde_parameters, and no required columns. Wrong: ${join(", ", [for label, item in var.tables : label if !try(item.format == "iceberg" ? length(item.partition_keys) + length(item.serde_parameters) == 0 && alltrue([for part in item.partition_by : contains([for column in item.columns : column.name], part.column) && can(regex("^(identity|year|month|day|hour|void|bucket\\[[0-9]+\\]|truncate\\[[0-9]+\\])$", part.transform))]) : length(item.partition_by) == 0 && alltrue([for column in item.columns : !column.required]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.tables : label if !try(item.optimize.snapshot_days >= 1 && item.optimize.keep_snapshots >= 1 && item.optimize.orphan_days >= 1, false)]) == 0
    error_message = "tables[*].optimize needs numbers from 1. Wrong: ${join(", ", [for label, item in var.tables : label if !try(item.optimize.snapshot_days >= 1 && item.optimize.keep_snapshots >= 1 && item.optimize.orphan_days >= 1, false)])}."
  }

  validation {
    condition     = length([for label, item in var.tables : label if try(item.format == "iceberg" && item.optimize.enabled && anytrue([for other, table in var.tables : other != label && (startswith(item.location, table.location) || startswith(table.location, item.location))]), false)]) == 0
    error_message = "tables: an iceberg table with optimize needs its own location, not the folder of another table, and not inside or above it, because AWS would delete the files of the other table. Use another location or optimize = { enabled = false }. Wrong: ${join(", ", [for label, item in var.tables : label if try(item.format == "iceberg" && item.optimize.enabled && anytrue([for other, table in var.tables : other != label && (startswith(item.location, table.location) || startswith(table.location, item.location))]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.tables : label if !try(item.optimize.every_hours >= 3 && item.optimize.every_hours <= 168 && floor(item.optimize.every_hours) == item.optimize.every_hours && (item.optimize.compaction == null ? true : contains(["binpack", "sort", "z-order"], item.optimize.compaction.strategy) && alltrue([for count in [item.optimize.compaction.min_files, item.optimize.compaction.min_deletes] : count >= 1 && floor(count) == count])), false)]) == 0
    error_message = "tables[*].optimize.every_hours must be a whole number from 3 to 168. compaction takes strategy binpack, sort or z-order, and min_files and min_deletes from 1. Wrong: ${join(", ", [for label, item in var.tables : label if !try(item.optimize.every_hours >= 3 && item.optimize.every_hours <= 168 && floor(item.optimize.every_hours) == item.optimize.every_hours && (item.optimize.compaction == null ? true : contains(["binpack", "sort", "z-order"], item.optimize.compaction.strategy) && alltrue([for count in [item.optimize.compaction.min_files, item.optimize.compaction.min_deletes] : count >= 1 && floor(count) == count])), false)])}."
  }

  validation {
    condition     = length([for label, item in var.tables : label if !try((item.format == "iceberg" || length(item.sort_by) + length(item.key_columns) == 0) && alltrue([for sort in item.sort_by : contains([for column in item.columns : column.name], sort.column) && contains(["asc", "desc"], sort.direction) && contains(["first", "last"], sort.nulls) && can(regex("^(identity|year|month|day|hour|bucket\\[[0-9]+\\]|truncate\\[[0-9]+\\])$", sort.transform))]) && length(setsubtract(item.key_columns, [for column in item.columns : column.name if column.required])) == 0 && length(distinct(item.key_columns)) == length(item.key_columns), false)]) == 0
    error_message = "tables: sort_by and key_columns are only for iceberg. sort_by takes a name of columns, direction asc or desc, nulls first or last, and a known transform. key_columns are names of columns with required = true. Wrong: ${join(", ", [for label, item in var.tables : label if !try((item.format == "iceberg" || length(item.sort_by) + length(item.key_columns) == 0) && alltrue([for sort in item.sort_by : contains([for column in item.columns : column.name], sort.column) && contains(["asc", "desc"], sort.direction) && contains(["first", "last"], sort.nulls) && can(regex("^(identity|year|month|day|hour|bucket\\[[0-9]+\\]|truncate\\[[0-9]+\\])$", sort.transform))]) && length(setsubtract(item.key_columns, [for column in item.columns : column.name if column.required])) == 0 && length(distinct(item.key_columns)) == length(item.key_columns), false)])}."
  }
}

variable "optimizer_role" {
  description = "More for the role with which AWS cleans up the Iceberg tables of tables: managed_policy_arns and permissions_boundary_arn."
  type = object({
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for arn in concat(var.optimizer_role.managed_policy_arns, compact([var.optimizer_role.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "optimizer_role.managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies."
  }
}

variable "connections" {
  description = "Connections to databases, Kafka and other systems, by label. type is JDBC (default, for PostgreSQL, MySQL, Oracle, SQL Server and Redshift), KAFKA, MONGODB, NETWORK, SNOWFLAKE, BIGQUERY, OPENSEARCH or another type of AWS. url is the JDBC or MongoDB address or the Kafka servers, without password, and without user except for a crawler of Snowflake. secret = { arn } has the login, needed for JDBC and MONGODB: the module never takes a password. network puts jobs into your VPC: subnet_id, its availability_zone and security_group_ids, of which one must allow all TCP from itself. properties are more settings of AWS; for SNOWFLAKE, BIGQUERY, OPENSEARCH and similar types they are the Spark options. oauth2 is for systems with client credentials: token_url, client_id and parameters; the client secret is in secret. TLS is on for JDBC and KAFKA."
  type = map(object({
    type        = optional(string, "JDBC")
    description = optional(string, null)
    url         = optional(string, null)
    secret      = optional(object({ arn = string }), null)
    properties  = optional(map(string), {})
    network = optional(object({
      subnet_id          = string
      availability_zone  = string
      security_group_ids = list(string)
    }), null)
    oauth2 = optional(object({
      token_url  = string
      client_id  = string
      parameters = optional(map(string), {})
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.connections : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)]) == 0
    error_message = "connections labels start with a lowercase letter and have only lowercase letters, digits and -, at most 40. Wrong: ${join(", ", [for label, item in var.connections : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.connections : label if !try(contains(["JDBC", "KAFKA", "MONGODB"], item.type) == (item.url != null) && can(regex("^[A-Z0-9_]+$", item.type)), false)]) == 0
    error_message = "connections: url is needed for JDBC, KAFKA and MONGODB, and only for them. type has capital letters. Wrong: ${join(", ", [for label, item in var.connections : label if !try(contains(["JDBC", "KAFKA", "MONGODB"], item.type) == (item.url != null) && can(regex("^[A-Z0-9_]+$", item.type)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.connections : label if !try(item.type != "NETWORK" || (item.network != null && item.secret == null), false)]) == 0
    error_message = "connections with type NETWORK need network, and no secret. Wrong: ${join(", ", [for label, item in var.connections : label if !try(item.type != "NETWORK" || (item.network != null && item.secret == null), false)])}."
  }

  validation {
    condition     = length([for label, item in var.connections : label if !try(!contains(["JDBC", "MONGODB"], item.type) || item.secret != null, false)]) == 0
    error_message = "connections with type JDBC or MONGODB need secret = { arn }, with the login. Wrong: ${join(", ", [for label, item in var.connections : label if !try(!contains(["JDBC", "MONGODB"], item.type) || item.secret != null, false)])}."
  }

  validation {
    condition     = length([for label, item in var.connections : label if !try(!contains(["MYSQL", "ORACLE", "POSTGRESQL", "SQLSERVER"], item.type) || item.oauth2 != null, false)]) == 0
    error_message = "connections to PostgreSQL, MySQL, Oracle and SQL Server use type JDBC, with url and secret. Wrong: ${join(", ", [for label, item in var.connections : label if !try(!contains(["MYSQL", "ORACLE", "POSTGRESQL", "SQLSERVER"], item.type) || item.oauth2 != null, false)])}."
  }

  validation {
    condition     = length([for label, item in var.connections : label if !try(item.secret == null ? true : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", item.secret.arn)), false)]) == 0
    error_message = "connections[*].secret.arn must be the ARN of a secret in Secrets Manager. Wrong: ${join(", ", [for label, item in var.connections : label if !try(item.secret == null ? true : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", item.secret.arn)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.connections : label if !try(alltrue([for key in keys(item.properties) : !can(regex("(?i)(password|username|secret|token|sfuser|\\.user|\\.pass)", key))]) && (item.url == null ? true : !can(regex("(?i)(password=|://[^/@]+:[^/@]+@)", item.url)) && (startswith(item.url, "jdbc:snowflake:") || !can(regex("(?i)user=", item.url)))), false)]) == 0
    error_message = "connections must not have a user, password or secret in url or properties. Put them into the secret. Only the url of Snowflake takes user=. Wrong: ${join(", ", [for label, item in var.connections : label if !try(alltrue([for key in keys(item.properties) : !can(regex("(?i)(password|username|secret|token|sfuser|\\.user|\\.pass)", key))]) && (item.url == null ? true : !can(regex("(?i)(password=|://[^/@]+:[^/@]+@)", item.url)) && (startswith(item.url, "jdbc:snowflake:") || !can(regex("(?i)user=", item.url)))), false)])}."
  }

  validation {
    condition     = length([for label, item in var.connections : label if !try(item.network == null ? true : can(regex("^subnet-[0-9a-f]{8,17}$", item.network.subnet_id)) && length(item.network.security_group_ids) > 0 && alltrue([for id in item.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))]), false)]) == 0
    error_message = "connections[*].network needs subnet_id, subnet-..., and security_group_ids, sg-... Wrong: ${join(", ", [for label, item in var.connections : label if !try(item.network == null ? true : can(regex("^subnet-[0-9a-f]{8,17}$", item.network.subnet_id)) && length(item.network.security_group_ids) > 0 && alltrue([for id in item.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.connections : label if !try(item.oauth2 == null ? true : item.secret != null && startswith(item.oauth2.token_url, "https://"), false)]) == 0
    error_message = "connections[*].oauth2 needs secret, and token_url with https. Wrong: ${join(", ", [for label, item in var.connections : label if !try(item.oauth2 == null ? true : item.secret != null && startswith(item.oauth2.token_url, "https://"), false)])}."
  }
}

variable "jobs" {
  description = "Spark jobs, by label. script is the file in S3, which your pipeline uploads. type is etl (default) or streaming. glue_version is 6.1 (default), 6.0 or 5.1. workers is the most that a run may use (2, the smallest that AWS takes, at least 4 with --enable-lakeformation-fine-grained-access): with auto_scaling (true) AWS takes only as many as it needs. worker_type is null (default) for the smallest: G.1X.GRAVITON with Arm, G.1X with x86 for flex and 5.1, and G.025X with x86 for streaming; or G.1X, G.2X, R.1X and bigger, for streaming only G.025X, G.1X and G.2X. timeout_minutes ends a run (60; for streaming null lets AWS restart it after 7 days). late_after_minutes says when a run is late, for the event job_late of alerts. retries (0), concurrent_runs (1; AWS allows 4,000 until you ask for more), flex for cheaper runs that may start late, queue to wait for free capacity. bookmarks remembers which files were read. arguments are for your script and start with --. fixed_arguments are the same, but nobody can change them when a run starts. spark_conf are Spark settings. python_modules, python_files and jars add libraries. temp_folder and spark_ui_folder are S3 folders. scala_class is for a Scala script. table_format is iceberg (default), hudi, delta or none. connections are labels of connections. maintenance_window, such as Sun:10, is for streaming. access is what the role of the job may use, see the README. role = { arn } takes your own role, without access."
  type = map(object({
    script             = string
    description        = optional(string, null)
    type               = optional(string, "etl")
    glue_version       = optional(string, "6.1")
    workers            = optional(number, 2)
    worker_type        = optional(string, null)
    auto_scaling       = optional(bool, true)
    timeout_minutes    = optional(number, null)
    late_after_minutes = optional(number, null)
    retries            = optional(number, 0)
    concurrent_runs    = optional(number, 1)
    flex               = optional(bool, false)
    queue              = optional(bool, false)
    bookmarks          = optional(bool, false)
    maintenance_window = optional(string, null)
    arguments          = optional(map(string), {})
    fixed_arguments    = optional(map(string), {})
    spark_conf         = optional(map(string), {})
    python_modules     = optional(list(string), [])
    python_files       = optional(list(string), [])
    jars               = optional(list(string), [])
    scala_class        = optional(string, null)
    table_format       = optional(string, "iceberg")
    temp_folder        = optional(string, null)
    spark_ui_folder    = optional(string, null)
    connections        = optional(list(string), [])

    access = optional(object({
      read_s3  = optional(list(string), [])
      write_s3 = optional(list(string), [])
      table_buckets = optional(map(object({
        arn   = string
        read  = optional(list(string), [])
        write = optional(list(string), [])
      })), {})
      read_databases  = optional(list(string), [])
      write_databases = optional(list(string), [])
      stream_arns     = optional(list(string), [])
      secret_arns     = optional(list(string), [])
      kms_key_arns    = optional(list(string), [])
      lake_formation  = optional(bool, false)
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
    }), {})

    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.jobs : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)]) == 0
    error_message = "jobs labels start with a lowercase letter and have only lowercase letters, digits and -, at most 40. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(can(regex("^s3://[a-z0-9.-]+/.+$", item.script)) && contains(["etl", "streaming"], item.type), false)]) == 0
    error_message = "jobs[*].script must be a file in S3, s3://<bucket>/<file>, and type etl or streaming. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(can(regex("^s3://[a-z0-9.-]+/.+$", item.script)) && contains(["etl", "streaming"], item.type), false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(contains(["5.1", "6.0", "6.1"], item.glue_version), false)]) == 0
    error_message = "jobs[*].glue_version must be 6.1, 6.0 or 5.1. S3 Tables and Iceberg need a new version. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(contains(["5.1", "6.0", "6.1"], item.glue_version), false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(item.worker_type == null ? true : contains(["G.025X", "G.1X", "G.2X", "G.4X", "G.8X", "G.12X", "G.16X", "R.1X", "R.2X", "R.4X", "R.8X"], item.worker_type) && (item.worker_type != "G.025X" || item.type == "streaming") && (item.type != "streaming" || contains(["G.025X", "G.1X", "G.2X"], item.worker_type)), false)]) == 0
    error_message = "jobs[*].worker_type must be null, G.1X, G.2X, G.4X, G.8X, G.12X, G.16X, R.1X, R.2X, R.4X or R.8X, and for streaming null, G.025X, G.1X or G.2X. The provider does not know the .GRAVITON names yet: null gives G.1X.GRAVITON. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(item.worker_type == null ? true : contains(["G.025X", "G.1X", "G.2X", "G.4X", "G.8X", "G.12X", "G.16X", "R.1X", "R.2X", "R.4X", "R.8X"], item.worker_type) && (item.worker_type != "G.025X" || item.type == "streaming") && (item.type != "streaming" || contains(["G.025X", "G.1X", "G.2X"], item.worker_type)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(item.workers >= 2 && item.workers <= 299 && floor(item.workers) == item.workers && item.retries >= 0 && item.retries <= 10 && item.concurrent_runs >= 1 && floor(item.concurrent_runs) == item.concurrent_runs, false)]) == 0
    error_message = "jobs: workers must be 2 to 299, retries 0 to 10 and concurrent_runs a whole number from 1. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(item.workers >= 2 && item.workers <= 299 && floor(item.workers) == item.workers && item.retries >= 0 && item.retries <= 10 && item.concurrent_runs >= 1 && floor(item.concurrent_runs) == item.concurrent_runs, false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(lookup(merge(item.arguments, item.fixed_arguments), "--enable-lakeformation-fine-grained-access", "false") != "true" || item.workers >= 4, false)]) == 0
    error_message = "jobs with --enable-lakeformation-fine-grained-access need workers = 4 or more, because AWS needs 4 for it, and left out workers is 2. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(lookup(merge(item.arguments, item.fixed_arguments), "--enable-lakeformation-fine-grained-access", "false") != "true" || item.workers >= 4, false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(item.timeout_minutes == null ? true : item.timeout_minutes >= 1 && item.timeout_minutes <= 10080, false)]) == 0
    error_message = "jobs[*].timeout_minutes must be 1 to 10080, which is 7 days. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(item.timeout_minutes == null ? true : item.timeout_minutes >= 1 && item.timeout_minutes <= 10080, false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(!item.flex || (item.type == "etl" && (item.worker_type == null || contains(["G.1X", "G.2X"], coalesce(item.worker_type, "G.1X")))), false)]) == 0
    error_message = "jobs[*].flex works only with type etl and worker_type G.1X or G.2X. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(!item.flex || (item.type == "etl" && (item.worker_type == null || contains(["G.1X", "G.2X"], coalesce(item.worker_type, "G.1X")))), false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(item.maintenance_window == null ? true : item.type == "streaming" && can(regex("^(Sun|Mon|Tue|Wed|Thu|Fri|Sat):([01]?[0-9]|2[0-3])$", item.maintenance_window)), false)]) == 0
    error_message = "jobs[*].maintenance_window is for streaming, such as Sun:10. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(item.maintenance_window == null ? true : item.type == "streaming" && can(regex("^(Sun|Mon|Tue|Wed|Thu|Fri|Sat):([01]?[0-9]|2[0-3])$", item.maintenance_window)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(item.type != "streaming" || !item.bookmarks, false)]) == 0
    error_message = "jobs[*].bookmarks are for type etl. A streaming job remembers its place in its checkpoint folder. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(item.type != "streaming" || !item.bookmarks, false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(length([for key in keys(item.arguments) : key if !startswith(key, "--") || contains(local.reserved_arguments, key)]) == 0, false)]) == 0
    error_message = "jobs[*].arguments start with --, and must not have one that the module sets: ${join(", ", local.reserved_arguments)}. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(length([for key in keys(item.arguments) : key if !startswith(key, "--") || contains(local.reserved_arguments, key)]) == 0, false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(contains(["iceberg", "hudi", "delta", "none"], item.table_format), false)]) == 0
    error_message = "jobs[*].table_format must be iceberg, hudi, delta or none. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(contains(["iceberg", "hudi", "delta", "none"], item.table_format), false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(alltrue([for folder in compact([item.temp_folder, item.spark_ui_folder]) : can(regex("^s3://[a-z0-9.-]+/.+/$", folder))]), false)]) == 0
    error_message = "jobs[*].temp_folder and spark_ui_folder must be S3 folders with / at the end. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(alltrue([for folder in compact([item.temp_folder, item.spark_ui_folder]) : can(regex("^s3://[a-z0-9.-]+/.+/$", folder))]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(length(setsubtract(item.connections, keys(var.connections))) == 0, false)]) == 0
    error_message = "jobs[*].connections must be labels of connections. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(length(setsubtract(item.connections, keys(var.connections))) == 0, false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(alltrue([for arn in concat(item.access.read_s3, item.access.write_s3) : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]+(/[^*]*)?$", arn))]), false)]) == 0
    error_message = "jobs[*].access.read_s3 and write_s3 must be ARNs of buckets, or of folders in them such as arn:aws:s3:::bucket/landing/, without *. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(alltrue([for arn in concat(item.access.read_s3, item.access.write_s3) : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]+(/[^*]*)?$", arn))]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(alltrue([for name, bucket in item.access.table_buckets : can(regex("^[a-z][a-z0-9_]*$", name)) && name != "glue_catalog" && can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9-]+$", bucket.arn)) && length(bucket.read) + length(bucket.write) > 0 && alltrue([for namespace in concat(bucket.read, bucket.write) : can(regex("^[a-z0-9_]{1,255}$", namespace))])]), false)]) == 0
    error_message = "jobs[*].access.table_buckets: the key is the name of the catalog in Spark, with lowercase letters, digits and _, arn is a table bucket, and read or write has at least one namespace. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(alltrue([for name, bucket in item.access.table_buckets : can(regex("^[a-z][a-z0-9_]*$", name)) && name != "glue_catalog" && can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9-]+$", bucket.arn)) && length(bucket.read) + length(bucket.write) > 0 && alltrue([for namespace in concat(bucket.read, bucket.write) : can(regex("^[a-z0-9_]{1,255}$", namespace))])]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(length(item.access.table_buckets) == 0 || item.table_format == "iceberg", false)]) == 0
    error_message = "jobs[*].access.table_buckets need table_format iceberg. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(length(item.access.table_buckets) == 0 || item.table_format == "iceberg", false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(alltrue([for arn in item.access.stream_arns : can(regex("^arn:aws[a-z-]*:kinesis:[a-z0-9-]+:[0-9]{12}:stream/.+$", arn))]) && alltrue([for arn in item.access.secret_arns : can(regex("^arn:aws[a-z-]*:secretsmanager:.+:secret:.+$", arn))]) && alltrue([for arn in item.access.kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", arn))]), false)]) == 0
    error_message = "jobs[*].access: stream_arns must be Kinesis streams, secret_arns secrets of Secrets Manager and kms_key_arns KMS keys. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(alltrue([for arn in item.access.stream_arns : can(regex("^arn:aws[a-z-]*:kinesis:[a-z0-9-]+:[0-9]{12}:stream/.+$", arn))]) && alltrue([for arn in item.access.secret_arns : can(regex("^arn:aws[a-z-]*:secretsmanager:.+:secret:.+$", arn))]) && alltrue([for arn in item.access.kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", arn))]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(item.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.role.arn)) && length(item.managed_policy_arns) == 0 && item.permissions_boundary_arn == null && jsonencode([for key, value in item.access : key if key != "table_buckets" && !contains(["[]", "{}", "false"], jsonencode(value))]) == "[]", false)]) == 0
    error_message = "jobs[*].role.arn must be the ARN of an IAM role, without access (only table_buckets, for the Spark settings), managed_policy_arns and permissions_boundary_arn, which are for the role of the module. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(item.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.role.arn)) && length(item.managed_policy_arns) == 0 && item.permissions_boundary_arn == null && jsonencode([for key, value in item.access : key if key != "table_buckets" && !contains(["[]", "{}", "false"], jsonencode(value))]) == "[]", false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(alltrue([for arn in concat(item.managed_policy_arns, compact([item.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]), false)]) == 0
    error_message = "jobs[*].managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(alltrue([for arn in concat(item.managed_policy_arns, compact([item.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(item.late_after_minutes == null ? true : item.late_after_minutes >= 1 && floor(item.late_after_minutes) == item.late_after_minutes, false)]) == 0
    error_message = "jobs[*].late_after_minutes must be a whole number from 1. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(item.late_after_minutes == null ? true : item.late_after_minutes >= 1 && floor(item.late_after_minutes) == item.late_after_minutes, false)])}."
  }

  validation {
    condition     = length([for label, item in var.jobs : label if !try(length([for key in keys(item.fixed_arguments) : key if !startswith(key, "--") || contains(local.reserved_arguments, key) || contains(keys(item.arguments), key)]) == 0, false)]) == 0
    error_message = "jobs[*].fixed_arguments start with --, are not in arguments too, and must not have one that the module sets: ${join(", ", local.reserved_arguments)}. Wrong: ${join(", ", [for label, item in var.jobs : label if !try(length([for key in keys(item.fixed_arguments) : key if !startswith(key, "--") || contains(local.reserved_arguments, key) || contains(keys(item.arguments), key)]) == 0, false)])}."
  }
}

variable "crawlers" {
  description = "Crawlers that look at data and write its tables into the catalog, by label. database is a label of databases or a name. One or more kinds of source: s3 (path, exclude, sample_size, queue = { arn } for only what S3 reports, then as the only source and without sample_size, connection), iceberg, hudi and delta (paths in S3), jdbc and mongodb (connection, path, such as shop/public/%; for jdbc also metadata: COMMENTS and RAWTYPES, the comments and types of the database), dynamodb (table, scan_all, and scan_rate, the share of the read capacity that it may take, 0.1 to 1.5) and catalog (database, tables), which goes with no other. schedule is a cron expression in UTC; without it something else starts the crawler. on_change is update (default) or log, on_delete is log (default), deprecate or delete. new_folders_only looks only at folders that are new, and then changes no table. table_prefix, configuration (JSON of AWS). kms_key_arns are the keys of the data. role, managed_policy_arns and permissions_boundary_arn as for jobs."
  type = map(object({
    database         = string
    description      = optional(string, null)
    schedule         = optional(string, null)
    table_prefix     = optional(string, null)
    on_change        = optional(string, "update")
    on_delete        = optional(string, "log")
    new_folders_only = optional(bool, false)
    configuration    = optional(string, null)

    s3 = optional(list(object({
      path        = string
      exclude     = optional(list(string), [])
      sample_size = optional(number, null)
      queue       = optional(object({ arn = string }), null)
      connection  = optional(string, null)
    })), [])
    iceberg = optional(list(string), [])
    hudi    = optional(list(string), [])
    delta   = optional(list(string), [])
    jdbc = optional(list(object({
      connection = string
      path       = string
      exclude    = optional(list(string), [])
      metadata   = optional(list(string), [])
    })), [])
    mongodb = optional(list(object({
      connection = string
      path       = string
      scan_all   = optional(bool, false)
    })), [])
    dynamodb = optional(list(object({
      table     = string
      scan_all  = optional(bool, false)
      scan_rate = optional(number, null)
    })), [])
    catalog = optional(list(object({
      database = string
      tables   = list(string)
    })), [])

    lake_formation           = optional(bool, false)
    kms_key_arns             = optional(list(string), [])
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)]) == 0
    error_message = "crawlers labels start with a lowercase letter and have only lowercase letters, digits and -, at most 40. Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(length(item.s3) + length(item.iceberg) + length(item.hudi) + length(item.delta) + length(item.jdbc) + length(item.mongodb) + length(item.dynamodb) + length(item.catalog) > 0, false)]) == 0
    error_message = "crawlers need at least one source: s3, iceberg, hudi, delta, jdbc, mongodb, dynamodb or catalog. Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(length(item.s3) + length(item.iceberg) + length(item.hudi) + length(item.delta) + length(item.jdbc) + length(item.mongodb) + length(item.dynamodb) + length(item.catalog) > 0, false)])}."
  }

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(alltrue([for path in concat([for source in item.s3 : source.path], item.iceberg, item.hudi, item.delta) : can(regex("^s3://[a-z0-9.-]+(/.*)?$", path))]), false)]) == 0
    error_message = "crawlers: paths of s3, iceberg, hudi and delta start with s3://. Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(alltrue([for path in concat([for source in item.s3 : source.path], item.iceberg, item.hudi, item.delta) : can(regex("^s3://[a-z0-9.-]+(/.*)?$", path))]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(contains(["update", "log"], item.on_change) && contains(["log", "deprecate", "delete"], item.on_delete), false)]) == 0
    error_message = "crawlers[*].on_change must be update or log, and on_delete log, deprecate or delete. Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(contains(["update", "log"], item.on_change) && contains(["log", "deprecate", "delete"], item.on_delete), false)])}."
  }

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(item.schedule == null ? true : can(regex("^cron\\(.+\\)$", item.schedule)), false)]) == 0
    error_message = "crawlers[*].schedule must be a cron expression such as cron(15 2 * * ? *). Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(item.schedule == null ? true : can(regex("^cron\\(.+\\)$", item.schedule)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(length(setsubtract(concat([for source in item.jdbc : source.connection], [for source in item.mongodb : source.connection], compact([for source in item.s3 : source.connection])), keys(var.connections))) == 0, false)]) == 0
    error_message = "crawlers: connection must be a label of connections. Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(length(setsubtract(concat([for source in item.jdbc : source.connection], [for source in item.mongodb : source.connection], compact([for source in item.s3 : source.connection])), keys(var.connections))) == 0, false)])}."
  }

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(alltrue([for source in item.s3 : source.sample_size == null ? true : source.sample_size >= 1 && source.sample_size <= 249]) && (length([for source in item.s3 : source if source.queue != null]) == 0 || !item.new_folders_only), false)]) == 0
    error_message = "crawlers[*].s3 sample_size must be 1 to 249, and queue does not go with new_folders_only. Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(alltrue([for source in item.s3 : source.sample_size == null ? true : source.sample_size >= 1 && source.sample_size <= 249]) && (length([for source in item.s3 : source if source.queue != null]) == 0 || !item.new_folders_only), false)])}."
  }

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(length([for source in item.s3 : source if source.queue != null]) == 0 || length(item.s3) + length(item.iceberg) + length(item.hudi) + length(item.delta) + length(item.jdbc) + length(item.mongodb) + length(item.dynamodb) + length(item.catalog) == 1 && item.s3[0].sample_size == null, false)]) == 0
    error_message = "crawlers with s3[*].queue take only this one source, without sample_size. Make one crawler for each queue. Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(length([for source in item.s3 : source if source.queue != null]) == 0 || length(item.s3) + length(item.iceberg) + length(item.hudi) + length(item.delta) + length(item.jdbc) + length(item.mongodb) + length(item.dynamodb) + length(item.catalog) == 1 && item.s3[0].sample_size == null, false)])}."
  }

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(length(item.catalog) == 0 || length(item.s3) + length(item.iceberg) + length(item.hudi) + length(item.delta) + length(item.jdbc) + length(item.mongodb) + length(item.dynamodb) == 0, false)]) == 0
    error_message = "crawlers with catalog cannot have another source. Make a second crawler. Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(length(item.catalog) == 0 || length(item.s3) + length(item.iceberg) + length(item.hudi) + length(item.delta) + length(item.jdbc) + length(item.mongodb) + length(item.dynamodb) == 0, false)])}."
  }

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(item.configuration == null ? true : can(keys(jsondecode(item.configuration))), false)]) == 0
    error_message = "crawlers[*].configuration must be a JSON object. Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(item.configuration == null ? true : can(keys(jsondecode(item.configuration))), false)])}."
  }

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(item.on_delete != "deprecate" || length(item.catalog) == 0, false)]) == 0
    error_message = "crawlers with catalog cannot use on_delete deprecate. Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(item.on_delete != "deprecate" || length(item.catalog) == 0, false)])}."
  }

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(alltrue([for arn in item.kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", arn))]) && alltrue([for source in item.s3 : source.queue == null ? true : can(regex("^arn:aws[a-z-]*:sqs:.+$", source.queue.arn))]), false)]) == 0
    error_message = "crawlers[*].kms_key_arns must be ARNs of KMS keys, and s3[*].queue.arn of an SQS queue. Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(alltrue([for arn in item.kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", arn))]) && alltrue([for source in item.s3 : source.queue == null ? true : can(regex("^arn:aws[a-z-]*:sqs:.+$", source.queue.arn))]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(item.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.role.arn)) && length(item.managed_policy_arns) + length(item.kms_key_arns) == 0 && item.permissions_boundary_arn == null, false)]) == 0
    error_message = "crawlers[*].role.arn must be the ARN of an IAM role, without kms_key_arns, managed_policy_arns and permissions_boundary_arn, which are for the role of the module. Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(item.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.role.arn)) && length(item.managed_policy_arns) + length(item.kms_key_arns) == 0 && item.permissions_boundary_arn == null, false)])}."
  }

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(alltrue([for arn in concat(item.managed_policy_arns, compact([item.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]), false)]) == 0
    error_message = "crawlers[*].managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies. Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(alltrue([for arn in concat(item.managed_policy_arns, compact([item.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.crawlers : label if !try(alltrue([for source in item.jdbc : length(setsubtract(source.metadata, ["COMMENTS", "RAWTYPES"])) == 0]) && alltrue([for source in item.dynamodb : source.scan_rate == null ? true : source.scan_rate >= 0.1 && source.scan_rate <= 1.5]), false)]) == 0
    error_message = "crawlers: jdbc metadata takes COMMENTS and RAWTYPES, and dynamodb scan_rate must be 0.1 to 1.5. Wrong: ${join(", ", [for label, item in var.crawlers : label if !try(alltrue([for source in item.jdbc : length(setsubtract(source.metadata, ["COMMENTS", "RAWTYPES"])) == 0]) && alltrue([for source in item.dynamodb : source.scan_rate == null ? true : source.scan_rate >= 0.1 && source.scan_rate <= 1.5]), false)])}."
  }
}

variable "quality_rules" {
  description = "Data quality rules, by label: rules in the language DQDL, such as Rules = [ IsComplete \"id\" ]. table = { database, name } binds them to a table of the catalog. A job reads them by the name in quality_rule_names."
  type = map(object({
    rules       = string
    description = optional(string, null)
    table = optional(object({
      database = string
      name     = string
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.quality_rules : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)]) == 0
    error_message = "quality_rules labels start with a lowercase letter and have only lowercase letters, digits and -, at most 40. Wrong: ${join(", ", [for label, item in var.quality_rules : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.quality_rules : label if !try(can(regex("(?s)Rules\\s*=\\s*\\[.+\\]", item.rules)) && length(item.rules) <= 65536, false)]) == 0
    error_message = "quality_rules[*].rules must be DQDL, Rules = [ ... ], with at most 65536 characters. Wrong: ${join(", ", [for label, item in var.quality_rules : label if !try(can(regex("(?s)Rules\\s*=\\s*\\[.+\\]", item.rules)) && length(item.rules) <= 65536, false)])}."
  }
}

variable "workflows" {
  description = "Glue workflows, by label, which show a chain of triggers as one run: concurrent_runs (1) and properties for all its jobs. For chains with other AWS services use Step Functions."
  type = map(object({
    description     = optional(string, null)
    concurrent_runs = optional(number, 1)
    properties      = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.workflows : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)]) == 0
    error_message = "workflows labels start with a lowercase letter and have only lowercase letters, digits and -, at most 40. Wrong: ${join(", ", [for label, item in var.workflows : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.workflows : label if !try(item.concurrent_runs >= 1, false)]) == 0
    error_message = "workflows[*].concurrent_runs must be 1 or more. Wrong: ${join(", ", [for label, item in var.workflows : label if !try(item.concurrent_runs >= 1, false)])}."
  }
}

variable "triggers" {
  description = "What starts jobs and crawlers of this call, by label: jobs and at most 2 crawlers, as labels. Set one of schedule (cron in UTC), event = { batch_size, batch_window_seconds } for EventBridge (needs workflow), and after = { jobs, crawlers, any, state }, which waits for others to end with SUCCEEDED (default), FAILED, TIMEOUT or STOPPED, and counts only runs that a trigger started. Without all three you start it by hand. enabled = false pauses schedule and after; to pause event, disable its EventBridge rule."
  type = map(object({
    workflow = optional(string, null)
    schedule = optional(string, null)
    event = optional(object({
      batch_size           = optional(number, 1)
      batch_window_seconds = optional(number, 900)
    }), null)
    after = optional(object({
      jobs     = optional(list(string), [])
      crawlers = optional(list(string), [])
      any      = optional(bool, false)
      state    = optional(string, "SUCCEEDED")
    }), null)
    jobs      = optional(list(string), [])
    crawlers  = optional(list(string), [])
    arguments = optional(map(string), {})
    enabled   = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.triggers : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)]) == 0
    error_message = "triggers labels start with a lowercase letter and have only lowercase letters, digits and -, at most 40. Wrong: ${join(", ", [for label, item in var.triggers : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.triggers : label if !try(length([for kind in [item.schedule != null, item.event != null, item.after != null] : kind if kind]) <= 1 && (item.event == null || item.workflow != null), false)]) == 0
    error_message = "triggers take only one of schedule, event and after, and event needs workflow. Wrong: ${join(", ", [for label, item in var.triggers : label if !try(length([for kind in [item.schedule != null, item.event != null, item.after != null] : kind if kind]) <= 1 && (item.event == null || item.workflow != null), false)])}."
  }

  validation {
    condition     = length([for label, item in var.triggers : label if !try(length(item.jobs) + length(item.crawlers) > 0 && length(setsubtract(item.jobs, keys(var.jobs))) + length(setsubtract(item.crawlers, keys(var.crawlers))) == 0 && (item.workflow == null ? true : contains(keys(var.workflows), item.workflow)), false)]) == 0
    error_message = "triggers need at least one entry in jobs or crawlers, and only labels that exist in jobs, crawlers and workflows. Wrong: ${join(", ", [for label, item in var.triggers : label if !try(length(item.jobs) + length(item.crawlers) > 0 && length(setsubtract(item.jobs, keys(var.jobs))) + length(setsubtract(item.crawlers, keys(var.crawlers))) == 0 && (item.workflow == null ? true : contains(keys(var.workflows), item.workflow)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.triggers : label if !try(length(item.crawlers) <= 2, false)]) == 0
    error_message = "triggers[*].crawlers takes at most 2. Give one crawler more sources, or make a second trigger. Wrong: ${join(", ", [for label, item in var.triggers : label if !try(length(item.crawlers) <= 2, false)])}."
  }

  validation {
    condition     = length([for label, item in var.triggers : label if !try(item.event == null || item.enabled, false)]) == 0
    error_message = "triggers with event cannot have enabled = false, because it would start all the same. Disable the EventBridge rule. Wrong: ${join(", ", [for label, item in var.triggers : label if !try(item.event == null || item.enabled, false)])}."
  }

  validation {
    condition     = length([for label, item in var.triggers : label if !try(item.after == null ? true : length(item.after.jobs) + length(item.after.crawlers) > 0 && length(setsubtract(item.after.jobs, keys(var.jobs))) + length(setsubtract(item.after.crawlers, keys(var.crawlers))) == 0 && contains(["SUCCEEDED", "FAILED", "TIMEOUT", "STOPPED"], item.after.state) && (length(item.after.crawlers) == 0 || contains(["SUCCEEDED", "FAILED"], item.after.state)), false)]) == 0
    error_message = "triggers[*].after needs labels of jobs or crawlers, and state SUCCEEDED, FAILED, TIMEOUT or STOPPED, for crawlers only SUCCEEDED or FAILED. Wrong: ${join(", ", [for label, item in var.triggers : label if !try(item.after == null ? true : length(item.after.jobs) + length(item.after.crawlers) > 0 && length(setsubtract(item.after.jobs, keys(var.jobs))) + length(setsubtract(item.after.crawlers, keys(var.crawlers))) == 0 && contains(["SUCCEEDED", "FAILED", "TIMEOUT", "STOPPED"], item.after.state) && (length(item.after.crawlers) == 0 || contains(["SUCCEEDED", "FAILED"], item.after.state)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.triggers : label if !try(item.schedule == null ? true : can(regex("^cron\\(.+\\)$", item.schedule)), false)]) == 0
    error_message = "triggers[*].schedule must be a cron expression such as cron(15 2 * * ? *). Wrong: ${join(", ", [for label, item in var.triggers : label if !try(item.schedule == null ? true : can(regex("^cron\\(.+\\)$", item.schedule)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.triggers : label if !try(item.event == null ? true : item.event.batch_size >= 1 && item.event.batch_size <= 100 && item.event.batch_window_seconds >= 1 && item.event.batch_window_seconds <= 900, false)]) == 0
    error_message = "triggers[*].event: batch_size must be 1 to 100 and batch_window_seconds 1 to 900. Wrong: ${join(", ", [for label, item in var.triggers : label if !try(item.event == null ? true : item.event.batch_size >= 1 && item.event.batch_size <= 100 && item.event.batch_window_seconds >= 1 && item.event.batch_window_seconds <= 900, false)])}."
  }
}

variable "schemas" {
  description = "Schemas of messages in a registry of this call, by label, for producers and consumers of streams: format AVRO (default), JSON or PROTOBUF, definition, and compatibility (BACKWARD). A changed definition adds a version."
  type = map(object({
    definition    = string
    format        = optional(string, "AVRO")
    compatibility = optional(string, "BACKWARD")
    description   = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.schemas : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)]) == 0
    error_message = "schemas labels start with a lowercase letter and have only lowercase letters, digits and -, at most 40. Wrong: ${join(", ", [for label, item in var.schemas : label if !try(can(regex("^[a-z][a-z0-9-]{0,39}$", label)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.schemas : label if !try(contains(["AVRO", "JSON", "PROTOBUF"], item.format) && contains(["NONE", "DISABLED", "BACKWARD", "BACKWARD_ALL", "FORWARD", "FORWARD_ALL", "FULL", "FULL_ALL"], item.compatibility) && length(item.definition) > 0, false)]) == 0
    error_message = "schemas[*].format must be AVRO, JSON or PROTOBUF, and compatibility NONE, DISABLED, BACKWARD, BACKWARD_ALL, FORWARD, FORWARD_ALL, FULL or FULL_ALL. Wrong: ${join(", ", [for label, item in var.schemas : label if !try(contains(["AVRO", "JSON", "PROTOBUF"], item.format) && contains(["NONE", "DISABLED", "BACKWARD", "BACKWARD_ALL", "FORWARD", "FORWARD_ALL", "FULL", "FULL_ALL"], item.compatibility) && length(item.definition) > 0, false)])}."
  }
}

variable "log_retention_in_days" {
  description = "Days that the logs of jobs stay (3). AWS always writes them. The logs of crawlers and of optimize go to log groups of AWS for the whole account."
  type        = number
  default     = 3
  nullable    = false

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.log_retention_in_days)
    error_message = "log_retention_in_days must be a number of days that CloudWatch Logs allows, such as 3, 7, 30 or 365. Got ${var.log_retention_in_days}."
  }
}

variable "zero_etl" {
  description = "Zero-ETL: AWS copies tables of DynamoDB and objects of other systems, such as Salesforce, into the lake and keeps the copy up to date. By a label for each target: database, a label of databases with location, or table_bucket = { arn } of storage/s3/table. sources, by label: dynamodb_table = { arn }, or connection, a label of connections or the name of a connection that exists. every_minutes: 15 to 8640, default of AWS 15 for DynamoDB and 60 for a connection. Only for a connection: data_filter, which objects, and once = true for one copy without updates. network_connection is a label of connections with network, for a bucket that only a VPC reaches. kms_key_arns are other keys of the target. role = { arn } uses your own role; managed_policy_arns and permissions_boundary_arn are for the role of the module. The policy of the catalog must allow it, see the README. PAID by the copied data. Most changes make the integration again, which copies everything again."
  type = map(object({
    database                 = optional(string, null)
    table_bucket             = optional(object({ arn = string }), null)
    network_connection       = optional(string, null)
    kms_key_arns             = optional(list(string), [])
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
    sources = map(object({
      dynamodb_table = optional(object({ arn = string }), null)
      connection     = optional(string, null)
      description    = optional(string, null)
      data_filter    = optional(string, null)
      every_minutes  = optional(number, null)
      once           = optional(bool, false)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.zero_etl : label if !try(can(regex("^[a-z][a-z0-9-]{0,19}$", label)) && length(item.sources) > 0 && alltrue([for name in keys(item.sources) : can(regex("^[a-z][a-z0-9-]{0,19}$", name))]), false)]) == 0
    error_message = "zero_etl needs sources, and labels of targets and sources start with a lowercase letter and have at most 20 lowercase letters, digits and -. Wrong: ${join(", ", [for label, item in var.zero_etl : label if !try(can(regex("^[a-z][a-z0-9-]{0,19}$", label)) && length(item.sources) > 0 && alltrue([for name in keys(item.sources) : can(regex("^[a-z][a-z0-9-]{0,19}$", name))]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.zero_etl : label if !try((item.database == null) != (item.table_bucket == null), false)]) == 0
    error_message = "zero_etl needs exactly one of database and table_bucket. Wrong: ${join(", ", [for label, item in var.zero_etl : label if !try((item.database == null) != (item.table_bucket == null), false)])}."
  }

  validation {
    condition     = length([for label, item in var.zero_etl : label if !try(item.database == null ? true : var.databases[item.database].location != null, false)]) == 0
    error_message = "zero_etl[*].database must be a label of databases that has a location, because AWS writes the files there. Wrong: ${join(", ", [for label, item in var.zero_etl : label if !try(item.database == null ? true : var.databases[item.database].location != null, false)])}."
  }

  validation {
    condition     = length([for label, item in var.zero_etl : label if !try(item.table_bucket == null ? true : can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9-]{3,63}$", item.table_bucket.arn)), false)]) == 0
    error_message = "zero_etl[*].table_bucket.arn must be the ARN of a table bucket. Wrong: ${join(", ", [for label, item in var.zero_etl : label if !try(item.table_bucket == null ? true : can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9-]{3,63}$", item.table_bucket.arn)), false)])}."
  }

  validation {
    condition     = length(distinct([for item in values(var.zero_etl) : item.database if item.database != null])) == length([for item in values(var.zero_etl) : item.database if item.database != null]) && length(distinct([for item in values(var.zero_etl) : item.table_bucket.arn if item.table_bucket != null])) == length([for item in values(var.zero_etl) : item.table_bucket if item.table_bucket != null])
    error_message = "zero_etl can name each database and table bucket only once, because AWS keeps one role for each target. Put all sources into one entry."
  }

  validation {
    condition     = length([for label, item in var.zero_etl : label if !try(alltrue([for source in values(item.sources) : (source.dynamodb_table == null) != (source.connection == null)]), false)]) == 0
    error_message = "zero_etl[*].sources need exactly one of dynamodb_table and connection. Wrong: ${join(", ", [for label, item in var.zero_etl : label if !try(alltrue([for source in values(item.sources) : (source.dynamodb_table == null) != (source.connection == null)]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.zero_etl : label if !try(alltrue([for source in values(item.sources) : source.dynamodb_table == null ? true : can(regex("^arn:aws[a-z-]*:dynamodb:[a-z0-9-]+:[0-9]{12}:table/[A-Za-z0-9_.-]{3,255}$", source.dynamodb_table.arn))]) && alltrue([for source in values(item.sources) : source.connection == null ? true : can(regex("^[A-Za-z0-9_.-]{1,255}$", source.connection))]), false)]) == 0
    error_message = "zero_etl[*].sources: dynamodb_table.arn must be the ARN of a table, and connection a name with letters, digits, _, . and -. Wrong: ${join(", ", [for label, item in var.zero_etl : label if !try(alltrue([for source in values(item.sources) : source.dynamodb_table == null ? true : can(regex("^arn:aws[a-z-]*:dynamodb:[a-z0-9-]+:[0-9]{12}:table/[A-Za-z0-9_.-]{3,255}$", source.dynamodb_table.arn))]) && alltrue([for source in values(item.sources) : source.connection == null ? true : can(regex("^[A-Za-z0-9_.-]{1,255}$", source.connection))]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.zero_etl : label if !try(length(distinct([for source in values(item.sources) : source.dynamodb_table.arn if source.dynamodb_table != null])) == length([for source in values(item.sources) : source.dynamodb_table if source.dynamodb_table != null]), false)]) == 0
    error_message = "zero_etl[*].sources can name a table only once for a target: AWS refuses a second copy. Wrong: ${join(", ", [for label, item in var.zero_etl : label if !try(length(distinct([for source in values(item.sources) : source.dynamodb_table.arn if source.dynamodb_table != null])) == length([for source in values(item.sources) : source.dynamodb_table if source.dynamodb_table != null]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.zero_etl : label if !try(alltrue([for source in values(item.sources) : source.every_minutes == null ? true : source.every_minutes >= 15 && source.every_minutes <= 8640 && floor(source.every_minutes) == source.every_minutes]), false)]) == 0
    error_message = "zero_etl[*].sources[*].every_minutes must be a whole number from 15 to 8640, which is 6 days. Wrong: ${join(", ", [for label, item in var.zero_etl : label if !try(alltrue([for source in values(item.sources) : source.every_minutes == null ? true : source.every_minutes >= 15 && source.every_minutes <= 8640 && floor(source.every_minutes) == source.every_minutes]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.zero_etl : label if !try(alltrue([for source in values(item.sources) : source.connection != null || (source.data_filter == null && !source.once)]) && alltrue([for source in values(item.sources) : !source.once || source.every_minutes == null]), false)]) == 0
    error_message = "zero_etl[*].sources: data_filter and once work only with connection, and once not with every_minutes. Wrong: ${join(", ", [for label, item in var.zero_etl : label if !try(alltrue([for source in values(item.sources) : source.connection != null || (source.data_filter == null && !source.once)]) && alltrue([for source in values(item.sources) : !source.once || source.every_minutes == null]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.zero_etl : label if !try(alltrue([for source in values(item.sources) : (source.data_filter == null ? true : length(source.data_filter) >= 1 && length(source.data_filter) <= 2048) && (source.description == null ? true : length(source.description) >= 1 && length(source.description) <= 1000)]), false)]) == 0
    error_message = "zero_etl[*].sources: data_filter has 1 to 2048 characters, and description 1 to 1000. Wrong: ${join(", ", [for label, item in var.zero_etl : label if !try(alltrue([for source in values(item.sources) : (source.data_filter == null ? true : length(source.data_filter) >= 1 && length(source.data_filter) <= 2048) && (source.description == null ? true : length(source.description) >= 1 && length(source.description) <= 1000)]), false)])}."
  }

  validation {
    condition     = length([for label, item in var.zero_etl : label if !try(item.network_connection == null ? true : var.connections[item.network_connection].network != null, false)]) == 0
    error_message = "zero_etl[*].network_connection must be a label of connections that has network. Wrong: ${join(", ", [for label, item in var.zero_etl : label if !try(item.network_connection == null ? true : var.connections[item.network_connection].network != null, false)])}."
  }

  validation {
    condition     = length([for label, item in var.zero_etl : label if !try(item.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.role.arn)) && length(item.role.arn) <= 128 && length(item.managed_policy_arns) + length(item.kms_key_arns) == 0 && item.permissions_boundary_arn == null, false)]) == 0
    error_message = "zero_etl[*].role.arn must be the ARN of an IAM role with at most 128 characters, without managed_policy_arns, kms_key_arns and permissions_boundary_arn, which are for the role of the module. Wrong: ${join(", ", [for label, item in var.zero_etl : label if !try(item.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.role.arn)) && length(item.role.arn) <= 128 && length(item.managed_policy_arns) + length(item.kms_key_arns) == 0 && item.permissions_boundary_arn == null, false)])}."
  }

  validation {
    condition     = length([for label, item in var.zero_etl : label if !try(alltrue([for arn in concat(item.managed_policy_arns, compact([item.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && alltrue([for arn in item.kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", arn))]), false)]) == 0
    error_message = "zero_etl[*]: managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies, and kms_key_arns ARNs of keys. Wrong: ${join(", ", [for label, item in var.zero_etl : label if !try(alltrue([for arn in concat(item.managed_policy_arns, compact([item.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && alltrue([for arn in item.kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", arn))]), false)])}."
  }
}

variable "zero_etl_source_role" {
  description = "The role with which zero_etl reads through connections. The module makes one with rights on these connections and the secrets of connections. For a connection that you made elsewhere, give the right to read its secret with managed_policy_arns. permissions_boundary_arn limits the role. role = { arn } uses your own."
  type = object({
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.zero_etl_source_role.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.zero_etl_source_role.role.arn)) && length(var.zero_etl_source_role.role.arn) <= 128 && length(var.zero_etl_source_role.managed_policy_arns) == 0 && var.zero_etl_source_role.permissions_boundary_arn == null
    error_message = "zero_etl_source_role.role.arn must be the ARN of an IAM role with at most 128 characters, without managed_policy_arns and permissions_boundary_arn, which are for the role of the module."
  }

  validation {
    condition     = alltrue([for arn in concat(var.zero_etl_source_role.managed_policy_arns, compact([var.zero_etl_source_role.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "zero_etl_source_role.managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies."
  }
}

variable "alarms" {
  description = "CloudWatch alarms for each job and each source of zero_etl, off by default: set create = true, which also turns on the paid metrics of the jobs. Keys: <job>_failed (1 failed run), and only with an entry in thresholds <job>_memory (percent of the memory of the executors) and <job>_batch_time (milliseconds for one batch of a streaming job). Also <target>_<source>_failed for each source of zero_etl (1 failed copy)."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds have unknown keys: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys))}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = length([for key, value in var.alarms.thresholds : key if try(value <= 0, true)]) == 0
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if try(value <= 0, true)])}."
  }
}

variable "alerts" {
  description = "Messages to an SNS topic, by label, off by default. events: job_failed, job_timeout, job_stopped, job_succeeded, job_late, crawler_failed and quality_failed; the default is all but job_stopped, job_succeeded and job_late. Only for jobs, crawlers and rules of this call. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["job_failed", "job_timeout", "crawler_failed", "quality_failed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.alerts : label if !try(can(regex("^[a-z][a-z0-9-]{0,19}$", label)) && can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", item.sns_topic_arn)), false)]) == 0
    error_message = "alerts need a label with at most 20 lowercase letters, digits and -, and the ARN of a standard SNS topic. Wrong: ${join(", ", [for label, item in var.alerts : label if !try(can(regex("^[a-z][a-z0-9-]{0,19}$", label)) && can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", item.sns_topic_arn)), false)])}."
  }

  validation {
    condition     = length([for label, item in var.alerts : label if !try(length(item.events) > 0 && length(setsubtract(item.events, ["job_failed", "job_timeout", "job_stopped", "job_succeeded", "job_late", "crawler_failed", "quality_failed"])) == 0, false)]) == 0
    error_message = "alerts[*].events must be job_failed, job_timeout, job_stopped, job_succeeded, job_late, crawler_failed or quality_failed. Wrong: ${join(", ", [for label, item in var.alerts : label if !try(length(item.events) > 0 && length(setsubtract(item.events, ["job_failed", "job_timeout", "job_stopped", "job_succeeded", "job_late", "crawler_failed", "quality_failed"])) == 0, false)])}."
  }

  validation {
    condition     = length([for label, item in var.alerts : label if !try(!contains(item.events, "job_late") || length([for job in values(var.jobs) : job if job.late_after_minutes != null]) > 0, false)]) == 0
    error_message = "alerts with job_late need late_after_minutes in at least one job. Wrong: ${join(", ", [for label, item in var.alerts : label if !try(!contains(item.events, "job_late") || length([for job in values(var.jobs) : job if job.late_after_minutes != null]) > 0, false)])}."
  }
}
