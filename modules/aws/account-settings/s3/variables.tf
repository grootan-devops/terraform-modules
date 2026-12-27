variable "application" {
  description = "First part of <application>-<environment>-<name>, which starts the names of the dashboards, the Lake Formation role and the alerts. Changing it replaces them."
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
  description = "Last part of <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Additional tags for the dashboards, the Glue catalog, the Lake Formation role and the alerts. The public access block takes no tags. The tags Application, Environment, Name and ManagedBy always win."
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

variable "block_public_access" {
  description = "Block Public Access of S3 for the whole account, all Regions. All four settings are true by default. false turns a setting off. Null leaves the account setting alone. It also closes buckets that are public on purpose. Removing the value after it was set, or destroy, removes the block. Set it in one call for each account only."
  type = object({
    block_public_acls       = optional(bool, true)
    block_public_policy     = optional(bool, true)
    ignore_public_acls      = optional(bool, true)
    restrict_public_buckets = optional(bool, true)
  })
  default = {}
}

variable "storage_lens" {
  description = "S3 Storage Lens dashboards by your own label, none by default. The dashboard is named <application>-<environment>-<name>-<label> and lives in the Region of the provider. tier is free (default) or advanced, which costs money. advanced_metrics chooses activity, cost_optimization, data_protection, performance and status_code; prefix_metrics adds numbers for large prefixes. organization covers every account of the organization. include or exclude limits buckets and Regions. export writes a daily file to your bucket, to the S3 Tables bucket aws-s3 (table) and daily metrics to CloudWatch (advanced only). all_prefixes_export (advanced only) writes a second report with the numbers of every prefix, also to bucket or table; delimiter is the character between folders, / by default or the one of prefix_metrics. Changing a label replaces the dashboard and loses its history."
  type = map(object({
    enabled          = optional(bool, true)
    tier             = optional(string, "free")
    advanced_metrics = optional(set(string), [])
    prefix_metrics = optional(object({
      min_storage_bytes_percentage = optional(number, 1)
      max_depth                    = optional(number, 5)
      delimiter                    = optional(string, "/")
    }))
    organization = optional(object({ arn = string }))
    include = optional(object({
      bucket_arns = optional(set(string), [])
      regions     = optional(set(string), [])
    }))
    exclude = optional(object({
      bucket_arns = optional(set(string), [])
      regions     = optional(set(string), [])
    }))
    export = optional(object({
      bucket = optional(object({
        arn        = string
        account_id = optional(string)
        prefix     = optional(string)
        format     = optional(string, "Parquet")
      }))
      table      = optional(bool, false)
      cloudwatch = optional(bool, false)
    }))
    all_prefixes_export = optional(object({
      bucket = optional(object({
        arn        = string
        account_id = optional(string)
        prefix     = optional(string)
        format     = optional(string, "Parquet")
      }))
      table     = optional(bool, false)
      delimiter = optional(string)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, dashboard in var.storage_lens : dashboard != null && can(regex("^[A-Za-z0-9_-]{1,64}$", "${var.application}-${var.environment}-${var.name}-${key}"))])
    error_message = "storage_lens entries must not be null, and <application>-<environment>-<name>-<label> must be at most 64 letters, digits, _ and -, without dots. Invalid labels: ${join(", ", [for key, dashboard in var.storage_lens : key if dashboard == null || !can(regex("^[A-Za-z0-9_-]{1,64}$", "${var.application}-${var.environment}-${var.name}-${key}"))])}."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.storage_lens) : dashboard == null ? true : contains(["free", "advanced"], dashboard.tier)])
    error_message = "storage_lens[*].tier must be free or advanced. Invalid labels: ${join(", ", [for key, dashboard in var.storage_lens : key if dashboard == null ? false : !contains(["free", "advanced"], dashboard.tier)])}."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.storage_lens) : dashboard == null ? true : length(setsubtract(dashboard.advanced_metrics, ["activity", "cost_optimization", "data_protection", "performance", "status_code"])) == 0])
    error_message = "storage_lens[*].advanced_metrics takes activity, cost_optimization, data_protection, performance and status_code. Invalid labels: ${join(", ", [for key, dashboard in var.storage_lens : key if dashboard == null ? false : length(setsubtract(dashboard.advanced_metrics, ["activity", "cost_optimization", "data_protection", "performance", "status_code"])) > 0])}."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.storage_lens) : dashboard == null ? true : dashboard.tier != "free" ? true : length(dashboard.advanced_metrics) == 0 && dashboard.prefix_metrics == null && !try(dashboard.export.cloudwatch, false)])
    error_message = "storage_lens: advanced_metrics, prefix_metrics and export.cloudwatch need tier = \"advanced\", which costs money. Invalid labels: ${join(", ", [for key, dashboard in var.storage_lens : key if dashboard == null ? false : dashboard.tier != "free" ? false : !(length(dashboard.advanced_metrics) == 0 && dashboard.prefix_metrics == null && !try(dashboard.export.cloudwatch, false))])}."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.storage_lens) : dashboard == null ? true : dashboard.tier != "advanced" ? true : length(dashboard.advanced_metrics) > 0])
    error_message = "storage_lens: tier = \"advanced\" needs at least one entry in advanced_metrics, because the chosen metrics are what AWS bills. Invalid labels: ${join(", ", [for key, dashboard in var.storage_lens : key if dashboard == null ? false : dashboard.tier == "advanced" && length(dashboard.advanced_metrics) == 0])}."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.storage_lens) : try(dashboard.prefix_metrics, null) == null ? true : dashboard.prefix_metrics.min_storage_bytes_percentage >= 1 && dashboard.prefix_metrics.min_storage_bytes_percentage <= 100 && dashboard.prefix_metrics.max_depth >= 1 && dashboard.prefix_metrics.max_depth <= 10 && floor(dashboard.prefix_metrics.max_depth) == dashboard.prefix_metrics.max_depth && length(dashboard.prefix_metrics.delimiter) == 1])
    error_message = "storage_lens[*].prefix_metrics: min_storage_bytes_percentage is 1 to 100, max_depth a whole number from 1 to 10, delimiter one character."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.storage_lens) : dashboard == null ? true : dashboard.organization == null ? true : can(regex("^arn:aws[a-z-]*:organizations::[0-9]{12}:organization/o-[a-z0-9]{10,32}$", dashboard.organization.arn))])
    error_message = "storage_lens[*].organization.arn must be the ARN of the organization, arn:<partition>:organizations::<management account>:organization/o-<id>."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.storage_lens) : dashboard == null ? true : dashboard.include == null || dashboard.exclude == null])
    error_message = "storage_lens[*] takes include or exclude, not both. Invalid labels: ${join(", ", [for key, dashboard in var.storage_lens : key if dashboard == null ? false : dashboard.include != null && dashboard.exclude != null])}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.storage_lens) : [for filter in dashboard == null ? [] : [dashboard.include, dashboard.exclude] : filter == null ? true : length(filter.bucket_arns) + length(filter.regions) > 0 && alltrue([for arn in filter.bucket_arns : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", arn))]) && alltrue([for region in filter.regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", region))])]]))
    error_message = "storage_lens[*].include and exclude need at least one entry: bucket_arns as arn:<partition>:s3:::<bucket>, regions as names such as us-east-1."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.storage_lens) : dashboard == null ? true : dashboard.organization == null ? true : length(try(dashboard.include.bucket_arns, [])) + length(try(dashboard.exclude.bucket_arns, [])) == 0])
    error_message = "storage_lens: AWS limits a dashboard of the organization only by Region. Remove bucket_arns."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.storage_lens) : try(dashboard.export, null) == null ? true : dashboard.export.bucket != null || dashboard.export.table || dashboard.export.cloudwatch])
    error_message = "storage_lens[*].export needs bucket, table = true or cloudwatch = true. Leave export out for no export."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.storage_lens) : try(dashboard.export.bucket, null) == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", dashboard.export.bucket.arn)) && contains(["CSV", "Parquet"], dashboard.export.bucket.format) && (dashboard.export.bucket.account_id == null ? true : can(regex("^[0-9]{12}$", dashboard.export.bucket.account_id))) && (dashboard.export.bucket.prefix == null ? true : can(regex("^[^/].*$", dashboard.export.bucket.prefix)))])
    error_message = "storage_lens[*].export.bucket: arn is arn:<partition>:s3:::<bucket>, format is CSV or Parquet, account_id has 12 digits, and prefix is not empty and does not start with /."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.storage_lens) : try(dashboard.all_prefixes_export, null) == null ? true : dashboard.tier == "advanced"])
    error_message = "storage_lens[*].all_prefixes_export needs tier = \"advanced\", which costs money. Invalid labels: ${join(", ", [for key, dashboard in var.storage_lens : key if try(dashboard.all_prefixes_export, null) == null ? false : !(dashboard.tier == "advanced")])}."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.storage_lens) : try(dashboard.all_prefixes_export, null) == null ? true : dashboard.all_prefixes_export.bucket != null || dashboard.all_prefixes_export.table])
    error_message = "storage_lens[*].all_prefixes_export needs bucket or table = true. Invalid labels: ${join(", ", [for key, dashboard in var.storage_lens : key if try(dashboard.all_prefixes_export, null) == null ? false : !(dashboard.all_prefixes_export.bucket != null || dashboard.all_prefixes_export.table)])}."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.storage_lens) : try(dashboard.all_prefixes_export, null) == null ? true : dashboard.all_prefixes_export.delimiter == null ? true : length(dashboard.all_prefixes_export.delimiter) == 1 && (dashboard.prefix_metrics == null ? true : dashboard.prefix_metrics.delimiter == dashboard.all_prefixes_export.delimiter)])
    error_message = "storage_lens[*].all_prefixes_export.delimiter must be one character, and the same as prefix_metrics.delimiter, because AWS refuses two different ones. Invalid labels: ${join(", ", [for key, dashboard in var.storage_lens : key if try(dashboard.all_prefixes_export, null) == null ? false : !(dashboard.all_prefixes_export.delimiter == null ? true : length(dashboard.all_prefixes_export.delimiter) == 1 && (dashboard.prefix_metrics == null ? true : dashboard.prefix_metrics.delimiter == dashboard.all_prefixes_export.delimiter))])}."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.storage_lens) : try(dashboard.all_prefixes_export, null) == null ? true : dashboard.all_prefixes_export.bucket == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", dashboard.all_prefixes_export.bucket.arn)) && contains(["CSV", "Parquet"], dashboard.all_prefixes_export.bucket.format) && (dashboard.all_prefixes_export.bucket.account_id == null ? true : can(regex("^[0-9]{12}$", dashboard.all_prefixes_export.bucket.account_id))) && (dashboard.all_prefixes_export.bucket.prefix == null ? true : can(regex("^[^/].*$", dashboard.all_prefixes_export.bucket.prefix)))])
    error_message = "storage_lens[*].all_prefixes_export.bucket: arn is arn:<partition>:s3:::<bucket>, format is CSV or Parquet, account_id has 12 digits, and prefix is not empty and does not start with /. Invalid labels: ${join(", ", [for key, dashboard in var.storage_lens : key if try(dashboard.all_prefixes_export, null) == null ? false : !(dashboard.all_prefixes_export.bucket == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", dashboard.all_prefixes_export.bucket.arn)) && contains(["CSV", "Parquet"], dashboard.all_prefixes_export.bucket.format) && (dashboard.all_prefixes_export.bucket.account_id == null ? true : can(regex("^[0-9]{12}$", dashboard.all_prefixes_export.bucket.account_id))) && (dashboard.all_prefixes_export.bucket.prefix == null ? true : can(regex("^[^/].*$", dashboard.all_prefixes_export.bucket.prefix))))])}."
  }
}

variable "encryption" {
  description = "Encryption of the Storage Lens exports to a bucket or a table: customer_key uses kms_key_arn, aws_key uses SSE-S3."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key for the exports, in the Region of the provider. Required while a dashboard exports to a bucket or a table and encryption is customer_key, and not allowed otherwise. Its key policy must allow Storage Lens."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not a key ID or an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key" && anytrue([for dashboard in values(var.storage_lens) : try(dashboard.export.bucket, null) != null || try(dashboard.export.table, false) || try(dashboard.all_prefixes_export.bucket, null) != null || try(dashboard.all_prefixes_export.table, false)])) == (var.kms_key_arn != null)
    error_message = "kms_key_arn is \"${coalesce(var.kms_key_arn, "null")}\". Set it when a dashboard exports to a bucket or a table and encryption is customer_key, and leave it out in every other case."
  }
}

variable "s3_tables_catalog" {
  description = "The Glue catalog s3tablescatalog, which shows the S3 Tables buckets to Athena, Redshift and EMR. Once per account and Region, off by default. external_engine_access lets other query engines get full table access. lake_formation.create registers the table buckets with Lake Formation, so that Lake Formation grants control access instead of IAM alone; the module then creates a role, which managed_policy_arns, permissions_boundary_arn and kms_key_arns (keys of your table buckets) extend, or role = { arn } replaces. Changing external_engine_access or lake_formation.create replaces the catalog."
  type = object({
    create                 = optional(bool, false)
    external_engine_access = optional(bool, false)
    lake_formation = optional(object({
      create                   = optional(bool, false)
      role                     = optional(object({ arn = string }))
      kms_key_arns             = optional(map(string), {})
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string)
    }), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.s3_tables_catalog.create || !var.s3_tables_catalog.external_engine_access && !var.s3_tables_catalog.lake_formation.create
    error_message = "s3_tables_catalog.external_engine_access and lake_formation.create need s3_tables_catalog.create = true."
  }

  validation {
    condition     = var.s3_tables_catalog.lake_formation.create || var.s3_tables_catalog.lake_formation.role == null && length(var.s3_tables_catalog.lake_formation.kms_key_arns) == 0 && length(var.s3_tables_catalog.lake_formation.managed_policy_arns) == 0 && var.s3_tables_catalog.lake_formation.permissions_boundary_arn == null
    error_message = "s3_tables_catalog.lake_formation: role, kms_key_arns, managed_policy_arns and permissions_boundary_arn need lake_formation.create = true."
  }

  validation {
    condition     = var.s3_tables_catalog.lake_formation.role == null || length(var.s3_tables_catalog.lake_formation.kms_key_arns) == 0 && length(var.s3_tables_catalog.lake_formation.managed_policy_arns) == 0 && var.s3_tables_catalog.lake_formation.permissions_boundary_arn == null
    error_message = "s3_tables_catalog.lake_formation: with your own role the module changes no role. Leave out kms_key_arns, managed_policy_arns and permissions_boundary_arn."
  }

  validation {
    condition     = var.s3_tables_catalog.lake_formation.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.s3_tables_catalog.lake_formation.role.arn))
    error_message = "s3_tables_catalog.lake_formation.role.arn must be the ARN of an IAM role."
  }

  validation {
    condition     = alltrue([for arn in values(var.s3_tables_catalog.lake_formation.kms_key_arns) : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", arn))])
    error_message = "s3_tables_catalog.lake_formation.kms_key_arns must be KMS key ARNs, not key IDs or aliases."
  }
}

variable "access_grants" {
  description = "S3 Access Grants of this Region, off by default: create makes the instance, which exists only once per account and Region. The grants themselves are access_grants of storage/s3/standard. identity_center_arn is needed only for an IAM Identity Center that uses the legacy experience. account_ids are other accounts that may ask for access; each one still needs a grant."
  type = object({
    create              = optional(bool, false)
    identity_center_arn = optional(string, null)
    account_ids         = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.access_grants.create || (var.access_grants.identity_center_arn == null && length(var.access_grants.account_ids) == 0)
    error_message = "access_grants.identity_center_arn and account_ids need create = true."
  }

  validation {
    condition     = var.access_grants.identity_center_arn == null ? true : can(regex("^arn:aws[a-z-]*:sso:::instance/(sso)?ins-[A-Za-z0-9.-]{16}$", var.access_grants.identity_center_arn))
    error_message = "access_grants.identity_center_arn must be the ARN of an instance, arn:aws:sso:::instance/ssoins-... Got \"${coalesce(var.access_grants.identity_center_arn, "null")}\"."
  }

  validation {
    condition     = alltrue([for id in var.access_grants.account_ids : can(regex("^[0-9]{12}$", id))])
    error_message = "access_grants.account_ids must be account IDs with 12 digits. Got ${join(", ", var.access_grants.account_ids)}."
  }
}

variable "alerts" {
  description = "Messages to an SNS topic when somebody changes or removes the Block Public Access of the account, by your own label, off by default. events chooses changed, removed or both (default). The rule sees only calls that AWS records in the Region of the provider. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["changed", "removed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-s3-account-settings-${key}") <= 64])
    error_message = "alerts entries must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-s3-account-settings-<label> is at most 64 characters. Invalid labels: ${join(", ", [for key, alert in var.alerts : key if alert == null || !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-s3-account-settings-${key}") > 64])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : alert == null ? true : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["changed", "removed"])) == 0, false)])
    error_message = "alerts[*].events must have changed, removed or both."
  }
}
