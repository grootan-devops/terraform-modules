variable "application" {
  description = "Application name. First part of the workgroup name <application>-<environment>-<name> and the Application tag. Letters, digits, hyphens and underscores."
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
  description = "Name part. The workgroup is named <application>-<environment>-<name>, at most 128 characters, letters, digits, periods, underscores and hyphens."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: letters, digits, periods, underscores and hyphens."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 128
    error_message = "The rendered workgroup name has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 128. Shorten name or application."
  }
}

variable "description" {
  description = "Workgroup description."
  type        = string
  default     = null
}

variable "state" {
  description = "ENABLED lets clients run queries; DISABLED stops new queries in the workgroup."
  type        = string
  default     = "ENABLED"
  nullable    = false

  validation {
    condition     = contains(["ENABLED", "DISABLED"], var.state)
    error_message = "state is \"${var.state}\". Allowed: ENABLED or DISABLED."
  }
}

variable "force_destroy" {
  description = "When true, destroying the workgroup also deletes its query history. Default false keeps history if the workgroup is removed."
  type        = bool
  default     = false
  nullable    = false
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the workgroup and data catalogs. At most 46. Provider default_tags count against the same 50-tag AWS limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed KMS key. It encrypts query results (SSE_KMS) and customer content such as query history. Required. Create the key with security/kms at the root of your stack and pass its arn. Aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "output_location" {
  description = "S3 URI for query results, for example s3://shop-dev-athena-results/. The caller owns the bucket and must encrypt it with kms_key_arn. Required."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^s3://[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/(.*/)?$", var.output_location))
    error_message = "output_location is \"${var.output_location}\". Allowed: an s3:// URI for a prefix, ending in /."
  }
}

variable "expected_bucket_owner" {
  description = "12-digit account ID that must own the results bucket. Null skips the check."
  type        = string
  default     = null

  validation {
    condition     = var.expected_bucket_owner == null || can(regex("^[0-9]{12}$", coalesce(var.expected_bucket_owner, "000000000000")))
    error_message = "expected_bucket_owner must be a 12-digit account ID or null."
  }
}

variable "enforce_workgroup_configuration" {
  description = "When true, clients cannot override the output location, encryption or the other workgroup settings. Default true."
  type        = bool
  default     = true
  nullable    = false
}

variable "publish_cloudwatch_metrics" {
  description = "Publish query metrics to CloudWatch. Default true. Alarms are the caller's, see the README."
  type        = bool
  default     = true
  nullable    = false
}

variable "bytes_scanned_cutoff_per_query" {
  description = "Maximum bytes a single query may scan before it is cancelled. Default 10 GiB. Allowed: 10 MB to 1 TB."
  type        = number
  default     = 10737418240
  nullable    = false

  validation {
    condition     = var.bytes_scanned_cutoff_per_query >= 10485760 && var.bytes_scanned_cutoff_per_query <= 1099511627776 && floor(var.bytes_scanned_cutoff_per_query) == var.bytes_scanned_cutoff_per_query
    error_message = "bytes_scanned_cutoff_per_query is ${var.bytes_scanned_cutoff_per_query}. Allowed: a whole number of bytes from 10485760 (10 MB) to 1099511627776 (1 TB)."
  }
}

variable "requester_pays_enabled" {
  description = "Allow requesters to pay for S3 data transfer on buckets they read. Default false."
  type        = bool
  default     = false
  nullable    = false
}

variable "engine_version" {
  description = "Selected Athena engine version."
  type        = string
  default     = "Athena engine version 3"
  nullable    = false
}

variable "data_catalogs" {
  description = "Data catalogs keyed by catalog name (lowercase letters, digits, underscores, @ and hyphens; Athena rule). type GLUE registers a Glue Data Catalog, optionally with catalog_id (another account). type LAMBDA registers a federated connector and needs lambda_arn. HIVE is not supported in v1."
  type = map(object({
    type        = string
    description = optional(string)
    catalog_id  = optional(string)
    lambda_arn  = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.data_catalogs) : can(regex("^[a-z0-9_@-]{1,127}$", key))])
    error_message = "data_catalogs keys ${jsonencode([for key in keys(var.data_catalogs) : key if !can(regex("^[a-z0-9_@-]{1,127}$", key))])} are invalid. Allowed: lowercase letters, digits, underscores, @ and hyphens, 1 to 127 characters."
  }

  validation {
    condition     = alltrue([for catalog in values(var.data_catalogs) : contains(["GLUE", "LAMBDA"], catalog.type)])
    error_message = "A data_catalogs type is invalid. Allowed: GLUE or LAMBDA."
  }

  validation {
    condition     = alltrue([for catalog in values(var.data_catalogs) : catalog.type != "LAMBDA" || can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_-]+)?$", coalesce(catalog.lambda_arn, "none")))])
    error_message = "A LAMBDA data catalog needs lambda_arn, a Lambda function ARN. Allowed: arn:<partition>:lambda:<region>:<account>:function:<name>[:<qualifier>]."
  }

  validation {
    condition     = alltrue([for catalog in values(var.data_catalogs) : catalog.type == "LAMBDA" || catalog.lambda_arn == null])
    error_message = "lambda_arn is set on a non-LAMBDA data catalog. Allowed: lambda_arn only with type LAMBDA."
  }

  validation {
    condition     = alltrue([for catalog in values(var.data_catalogs) : catalog.type == "GLUE" || catalog.catalog_id == null])
    error_message = "catalog_id is set on a non-GLUE data catalog. Allowed: catalog_id only with type GLUE."
  }
}
