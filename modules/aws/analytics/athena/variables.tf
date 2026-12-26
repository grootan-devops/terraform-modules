variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new workgroup. AWS refuses to delete the old one while it has queries, unless force_destroy is true."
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
  description = "Last part of the name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new workgroup. AWS refuses to delete the old one while it has queries, unless force_destroy is true."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 128
    error_message = "<application>-<environment>-<name> must be at most 128 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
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

variable "enabled" {
  description = "Let the workgroup run queries. false stops new queries, such as when costs run away, and keeps everything else."
  type        = bool
  default     = true
  nullable    = false
}

variable "force_destroy" {
  description = "Delete the workgroup also when it has saved queries or a history of queries. false (default) lets AWS refuse it. The data and the tables are never deleted."
  type        = bool
  default     = false
  nullable    = false
}

variable "encryption" {
  description = "Encryption of the query results: customer_key uses kms_key_arn, aws_key uses a key of AWS. With customer_key and an own results bucket Athena cannot write to S3 Tables: use aws_key for a workgroup that writes there."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the query results, in the same Region. Needed with encryption customer_key. Its key policy must allow encryption.athena.amazonaws.com, see the README. Create it with security/kms."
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

variable "max_scan_gb" {
  description = "Most data that one query may read, in GB (1 GB = 1073741824 bytes). Athena stops the query there, and you pay for what it read. 100 by default. Null sets no limit."
  type        = number
  default     = 100

  validation {
    condition     = var.max_scan_gb == null ? true : var.max_scan_gb >= 0.01 && var.max_scan_gb <= 1000000
    error_message = "max_scan_gb must be from 0.01 (AWS needs at least 10 MB) to 1000000, or null for no limit. Got ${coalesce(var.max_scan_gb, 0)}."
  }
}

variable "engine_version" {
  description = "AUTO (default) lets AWS move the workgroup to a newer engine when its queries fit, or \"Athena engine version 3\", the newest one, to stay on it."
  type        = string
  default     = "AUTO"
  nullable    = false

  validation {
    condition     = contains(["AUTO", "Athena engine version 3"], var.engine_version)
    error_message = "engine_version must be AUTO or \"Athena engine version 3\". Got \"${var.engine_version}\"."
  }
}

variable "requester_pays" {
  description = "Let queries read buckets whose owner lets the reader pay (Requester Pays). Athena then cannot write to S3 Tables."
  type        = bool
  default     = false
  nullable    = false
}

variable "results" {
  description = "Own bucket for the query results: bucket_arn, prefix (<name of the workgroup>/ by default) with / at the end, and account_id of its owner (this account). Null (default): AWS keeps the results for 24 hours at no cost, without a bucket. Take an own bucket to keep results longer, to use old results again, or with identity_center."
  type = object({
    bucket_arn = string
    prefix     = optional(string, null)
    account_id = optional(string, null)
  })
  default = null

  validation {
    condition     = var.results == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", var.results.bucket_arn))
    error_message = "results.bucket_arn must be the ARN of a bucket, arn:aws:s3:::<name>. Got ${jsonencode(try(var.results.bucket_arn, null))}."
  }

  validation {
    condition     = try(var.results.prefix, null) == null ? true : can(regex("^[^/].*/$", var.results.prefix)) && !strcontains(var.results.prefix, "//")
    error_message = "results.prefix must be a folder such as queries/, with / at the end and not at the start. Got ${jsonencode(try(var.results.prefix, null))}."
  }

  validation {
    condition     = try(var.results.account_id, null) == null ? true : can(regex("^[0-9]{12}$", var.results.account_id))
    error_message = "results.account_id must be an account ID with 12 digits. Got ${jsonencode(try(var.results.account_id, null))}."
  }
}

variable "identity_center" {
  description = "Let people of IAM Identity Center query with their own identity, from EMR Studio or SageMaker Unified Studio, not from the Athena console. instance_arn of Identity Center, role = { arn } that Athena uses for them, and access_grants = true to write each result with S3 Access Grants into a folder of the user. Needs results. A change makes a new workgroup."
  type = object({
    instance_arn  = string
    role          = object({ arn = string })
    access_grants = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.identity_center == null ? true : can(regex("^arn:aws[a-z-]*:sso:::instance/(sso)?ins-[A-Za-z0-9.-]{16}$", var.identity_center.instance_arn)) && can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.identity_center.role.arn))
    error_message = "identity_center.instance_arn must be arn:aws:sso:::instance/ssoins-..., and role.arn the ARN of an IAM role."
  }

  validation {
    condition     = var.identity_center == null || var.results != null
    error_message = "identity_center needs an own bucket for the results: set results."
  }
}

variable "saved_queries" {
  description = "Queries that everybody in the workgroup finds in the console, by name: database, query (SQL, such as file(\"daily_sales.sql\")) and description. A change makes the saved query again with a new ID."
  type = map(object({
    database    = string
    query       = string
    description = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, saved in var.saved_queries : can(regex("^[A-Za-z0-9][A-Za-z0-9 _.-]{0,127}$", name)) && length(saved.database) > 0 && length(saved.query) >= 1 && length(saved.query) <= 262144 && length(coalesce(saved.description, "-")) <= 1024])
    error_message = "saved_queries need a name of 1 to 128 letters, digits, spaces, _ . or -, a database, a query of 1 to 262144 characters, and a description of at most 1024. Invalid: ${join(", ", [for name, saved in var.saved_queries : name if !(can(regex("^[A-Za-z0-9][A-Za-z0-9 _.-]{0,127}$", name)) && length(saved.database) > 0 && length(saved.query) >= 1 && length(saved.query) <= 262144 && length(coalesce(saved.description, "-")) <= 1024)])}."
  }
}

variable "prepared_statements" {
  description = "Queries with ? for values that the caller gives, by name: query and description. An app or person runs them with EXECUTE <name> USING <values>, so that values cannot change the SQL."
  type = map(object({
    query       = string
    description = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, statement in var.prepared_statements : can(regex("^[A-Za-z_][A-Za-z0-9_@:]{1,255}$", name)) && length(statement.query) >= 1 && length(statement.query) <= 262144 && length(coalesce(statement.description, "-")) <= 1024])
    error_message = "prepared_statements need a name of 2 to 256 letters, digits, _ @ or :, not starting with a digit, a query of 1 to 262144 characters, and a description of at most 1024. Invalid: ${join(", ", [for name, statement in var.prepared_statements : name if !(can(regex("^[A-Za-z_][A-Za-z0-9_@:]{1,255}$", name)) && length(statement.query) >= 1 && length(statement.query) <= 262144 && length(coalesce(statement.description, "-")) <= 1024)])}."
  }
}

variable "data_catalogs" {
  description = "More places to query, by the name that you write in SQL. The name must be new in the whole account and Region. Exactly one of glue_catalog_id, the account ID of a Glue catalog of another account, or <account ID>:s3tablescatalog/<bucket> for a short name of a table bucket, and function_arn, the Lambda function of a connector for another database. description is optional."
  type = map(object({
    glue_catalog_id = optional(string, null)
    function_arn    = optional(string, null)
    description     = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, catalog in var.data_catalogs : can(regex("^[A-Za-z0-9_@-]{1,128}$", name)) && lower(name) != "awsdatacatalog" && (catalog.glue_catalog_id == null) != (catalog.function_arn == null)])
    error_message = "data_catalogs need exactly one of glue_catalog_id and function_arn, and a name of 1 to 128 letters, digits, _ @ or -, not AwsDataCatalog. Got ${jsonencode(var.data_catalogs)}."
  }

  validation {
    condition     = alltrue([for catalog in values(var.data_catalogs) : (catalog.glue_catalog_id == null ? true : can(regex("^[0-9]{12}(:[a-z0-9_-]+(/[A-Za-z0-9_-]+)*)?$", catalog.glue_catalog_id))) && (catalog.function_arn == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9$_-]+)?$", catalog.function_arn)))])
    error_message = "data_catalogs[*].glue_catalog_id must be an account ID, or <account ID>:s3tablescatalog/<bucket>, and function_arn the ARN of a Lambda function. Got ${jsonencode(var.data_catalogs)}."
  }
}

variable "access" {
  description = "What user_policy_json and writer_policy_json allow, by your own labels. databases of the Glue catalog: name, tables (all) and account_id (this account). table_buckets of S3 Tables: arn, namespaces (all) and kms_key_arn. buckets with the files of the databases: arn, prefix (all) and kms_key_arn. lake_formation = true when Lake Formation decides about the table buckets: the policies then ask it for access in place of the rights on S3 Tables. This input only writes the policies. It gives nobody access by itself."
  type = object({
    databases = optional(map(object({
      name       = string
      tables     = optional(list(string), ["*"])
      account_id = optional(string, null)
    })), {})
    table_buckets = optional(map(object({
      arn         = string
      namespaces  = optional(list(string), ["*"])
      kms_key_arn = optional(string, null)
    })), {})
    buckets = optional(map(object({
      arn         = string
      prefix      = optional(string, "")
      kms_key_arn = optional(string, null)
    })), {})
    lake_formation = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for database in values(var.access.databases) : can(regex("^[a-z0-9_-]{1,255}$", database.name)) && length(database.tables) > 0 && alltrue([for table in database.tables : can(regex("^[a-z0-9_-]*[*]?$", table)) && table != ""]) && (database.account_id == null ? true : can(regex("^[0-9]{12}$", database.account_id)))])
    error_message = "access.databases need the name of one database, tables such as orders, stg_* or *, in lowercase, and an account_id with 12 digits. Got ${jsonencode(var.access.databases)}."
  }

  validation {
    condition     = alltrue([for bucket in values(var.access.table_buckets) : can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9-]{3,63}$", bucket.arn)) && length(bucket.namespaces) > 0 && alltrue([for namespace in bucket.namespaces : namespace == "*" || can(regex("^[a-z0-9_]{1,255}$", namespace))])])
    error_message = "access.table_buckets need arn, arn:aws:s3tables:<region>:<account>:bucket/<name>, and namespaces such as gold, or *."
  }

  validation {
    condition     = alltrue([for bucket in values(var.access.buckets) : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", bucket.arn)) && !startswith(bucket.prefix, "/") && !strcontains(bucket.prefix, "*")])
    error_message = "access.buckets need arn, arn:aws:s3:::<name>, and a prefix such as sales/, without / at the start and without *."
  }

  validation {
    condition     = alltrue([for arn in concat([for bucket in values(var.access.table_buckets) : bucket.kms_key_arn], [for bucket in values(var.access.buckets) : bucket.kms_key_arn]) : arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", arn))])
    error_message = "access: kms_key_arn must be the ARN of a KMS key, not an alias."
  }
}

variable "capacity" {
  description = "Own computers for the queries, for a fixed price per hour, in place of a price for the data that is read: dpus, 4 to 1000, and other_workgroups, up to 19 names of workgroups that share them. Null (default) is off. **You pay from the apply until it is removed, also without queries.**"
  type = object({
    dpus             = number
    other_workgroups = optional(list(string), [])
  })
  default = null

  validation {
    condition     = var.capacity == null ? true : var.capacity.dpus >= 4 && var.capacity.dpus <= 1000 && floor(var.capacity.dpus) == var.capacity.dpus
    error_message = "capacity.dpus must be a whole number from 4 to 1000. Got ${jsonencode(try(var.capacity.dpus, null))}."
  }

  validation {
    condition     = var.capacity == null ? true : length(var.capacity.other_workgroups) <= 19 && alltrue([for name in var.capacity.other_workgroups : can(regex("^[A-Za-z0-9._-]{1,128}$", name))])
    error_message = "capacity.other_workgroups takes at most 19 names of workgroups. Got ${jsonencode(try(var.capacity.other_workgroups, null))}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: failed_queries (10 in 5 minutes), queue_seconds (60, a query waited that long, for 15 minutes), and scanned_gb, all queries together in one hour, which exists only with an entry in thresholds."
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
  description = "A message for each query that ends, by your own label, to an SNS topic, off by default. events: failed and cancelled (default, also when max_scan_gb stopped it) and succeeded. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["cancelled", "failed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.alerts) : can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-athena-${key}") <= 64])
    error_message = "alerts labels must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-athena-<label> must be at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn))])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : length(alert.events) > 0 && length(setsubtract(alert.events, ["cancelled", "failed", "succeeded"])) == 0])
    error_message = "alerts[*].events must have at least one of cancelled, failed and succeeded."
  }
}
