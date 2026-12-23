variable "application" {
  description = "Application name. First part of the trail name <application>-<environment>-<name> and the Application tag. Letters, digits, hyphens and underscores."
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
  description = "Trail name part. The trail is named <application>-<environment>-<name>. Letters, digits, hyphens and underscores. The rendered name must be 3 to 128 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") >= 3 && length("${var.application}-${var.environment}-${var.name}") <= 128
    error_message = "The rendered trail name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: 3 to 128. Shorten or lengthen name."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the trail. At most 46. Provider default_tags count against the same 50-tag AWS limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed KMS key that encrypts the log files (CloudTrail kms_key_id). Required. Create the key with security/kms at the root of your stack and pass its arn. The key policy must grant cloudtrail.amazonaws.com kms:GenerateDataKey* and kms:DescribeKey with an aws:SourceArn condition on the trail (see the module README)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "s3_bucket_name" {
  description = "Name of the S3 bucket that receives the log files. Create it with storage/s3/standard and pass its bucket_policy_statements from this module into that module's policy_statements. Required."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.s3_bucket_name))
    error_message = "s3_bucket_name is \"${var.s3_bucket_name}\". Allowed: a bucket name of 3 to 63 lowercase letters, digits, hyphens or periods."
  }
}

variable "s3_key_prefix" {
  description = "Optional key prefix inside the log bucket. Null writes to the bucket root. No leading or trailing slash."
  type        = string
  default     = null

  validation {
    condition     = var.s3_key_prefix == null ? true : (can(regex("^[A-Za-z0-9!_.*'()-][A-Za-z0-9!_.*'()/-]*[A-Za-z0-9!_.*'()-]$|^[A-Za-z0-9!_.*'()-]$", var.s3_key_prefix)))
    error_message = "s3_key_prefix \"${coalesce(var.s3_key_prefix, "null")}\" is invalid. Allowed: null, or letters, digits and !_.*'() with inner slashes, and no leading or trailing slash."
  }
}

variable "multi_region" {
  description = "Record events from every Region into one trail (is_multi_region_trail). Default true. Set false only for a single-Region trail."
  type        = bool
  default     = true
  nullable    = false
}

variable "include_global_service_events" {
  description = "Record events from global services such as IAM and STS. Default true."
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_log_file_validation" {
  description = "Write digest files so log integrity can be checked. Default true."
  type        = bool
  default     = true
  nullable    = false
}

variable "read_write_type" {
  description = "Management event selector: All, ReadOnly or WriteOnly. Default All."
  type        = string
  default     = "All"
  nullable    = false

  validation {
    condition     = contains(["All", "ReadOnly", "WriteOnly"], var.read_write_type)
    error_message = "read_write_type is \"${var.read_write_type}\". Allowed values: All, ReadOnly, WriteOnly."
  }
}

variable "data_events" {
  description = "Optional data events. s3_object_bucket_arns: object-level S3 selectors, each arn:<partition>:s3:::<bucket>/ or with a prefix after the slash. lambda_function_arns: Lambda invoke selectors, each a function ARN. Data events are billed per event; leave both empty for management events only."
  type = object({
    s3_object_bucket_arns = optional(list(string), [])
    lambda_function_arns  = optional(list(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for arn in var.data_events.s3_object_bucket_arns : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/.*$", arn))])
    error_message = "data_events.s3_object_bucket_arns ${jsonencode([for arn in var.data_events.s3_object_bucket_arns : arn if !can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/.*$", arn))])} are invalid. Allowed: arn:<partition>:s3:::<bucket>/ (object level, trailing slash)."
  }

  validation {
    condition     = alltrue([for arn in var.data_events.lambda_function_arns : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+$", arn))])
    error_message = "data_events.lambda_function_arns ${jsonencode([for arn in var.data_events.lambda_function_arns : arn if !can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+$", arn))])} are invalid. Allowed: Lambda function ARNs arn:<partition>:lambda:<region>:<account>:function:<name>."
  }
}
