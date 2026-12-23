variable "application" {
  description = "Application name. First part of the recorder, channel and rule names <application>-<environment>-<name> and the Application tag. Letters, digits, hyphens and underscores."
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
  description = "Name part for the recorder, delivery channel and rules. Letters, digits, hyphens and underscores. The rendered name must be at most 87 characters so that every rule name (<rendered name>-<rule key>, key up to 40 characters) fits AWS Config's 128-character limit."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 87
    error_message = "The rendered name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 87. Shorten name."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the recorder role and the Config rules. At most 46."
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
  description = "ARN or key ID of the customer managed KMS key that encrypts the delivered snapshots and history files (delivery channel s3_kms_key_arn). Required. Create the key with security/kms at the root of your stack and pass its arn. Aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "delivery_bucket_name" {
  description = "Name of the S3 bucket that receives configuration snapshots and history. Create it with storage/s3/standard and pass this module's bucket_policy_statements into that module's policy_statements. Required."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.delivery_bucket_name))
    error_message = "delivery_bucket_name is \"${var.delivery_bucket_name}\". Allowed: a bucket name of 3 to 63 lowercase letters, digits, hyphens or periods."
  }
}

variable "delivery_key_prefix" {
  description = "Optional key prefix inside the delivery bucket. Null writes to the bucket root. No leading or trailing slash."
  type        = string
  default     = null

  validation {
    condition     = var.delivery_key_prefix == null ? true : can(regex("^[A-Za-z0-9!_.*'()-][A-Za-z0-9!_.*'()/-]*[A-Za-z0-9!_.*'()-]$|^[A-Za-z0-9!_.*'()-]$", var.delivery_key_prefix))
    error_message = "delivery_key_prefix is invalid. Allowed: null, or letters, digits and !_.*'() with inner slashes, and no leading or trailing slash."
  }
}

variable "sns_topic_arn" {
  description = "Optional SNS topic ARN that receives configuration change notifications. Null sends none. The recorder role gets sns:Publish on this topic only."
  type        = string
  default     = null

  validation {
    condition     = var.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.sns_topic_arn))
    error_message = "sns_topic_arn must be null or an SNS topic ARN arn:<partition>:sns:<region>:<account>:<name>."
  }
}

variable "recording" {
  description = "What the recorder records. all_supported (default true) records every supported resource type; include_global_resource_types (default true) also records global types such as IAM and requires all_supported. Set all_supported false and list resource_types (AWS::<Service>::<Type>) for a limited set, and set include_global_resource_types false in that case."
  type = object({
    all_supported                 = optional(bool, true)
    include_global_resource_types = optional(bool, true)
    resource_types                = optional(list(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.recording.all_supported || length(var.recording.resource_types) > 0
    error_message = "recording: all_supported is false, so resource_types must list at least one AWS::<Service>::<Type>. Allowed: set all_supported to true, or list resource types."
  }

  validation {
    condition     = !var.recording.all_supported || length(var.recording.resource_types) == 0
    error_message = "recording: all_supported is true, so resource_types must be empty (found ${length(var.recording.resource_types)}). Allowed: set all_supported to false to list types."
  }

  validation {
    condition     = !var.recording.include_global_resource_types || var.recording.all_supported
    error_message = "recording: include_global_resource_types requires all_supported. Allowed: set include_global_resource_types to false when all_supported is false."
  }

  validation {
    condition     = alltrue([for type in var.recording.resource_types : can(regex("^AWS::[A-Za-z0-9]+::[A-Za-z0-9]+$", type))])
    error_message = "recording.resource_types ${jsonencode([for type in var.recording.resource_types : type if !can(regex("^AWS::[A-Za-z0-9]+::[A-Za-z0-9]+$", type))])} are invalid. Allowed: AWS::<Service>::<Type>, for example AWS::S3::Bucket."
  }
}

variable "delivery_frequency" {
  description = "How often configuration snapshots are delivered to the bucket. Default TwentyFour_Hours."
  type        = string
  default     = "TwentyFour_Hours"
  nullable    = false

  validation {
    condition     = contains(["One_Hour", "Three_Hours", "Six_Hours", "Twelve_Hours", "TwentyFour_Hours"], var.delivery_frequency)
    error_message = "delivery_frequency is \"${var.delivery_frequency}\". Allowed values: One_Hour, Three_Hours, Six_Hours, Twelve_Hours, TwentyFour_Hours."
  }
}

variable "rules" {
  description = "AWS managed Config rules keyed by a short name. identifier is the managed rule identifier (for example S3_BUCKET_PUBLIC_READ_PROHIBITED). parameters are passed as input parameters (string values). resource_types limits the scope; empty means all recorded types. The rule is named <application>-<environment>-<name>-<key>."
  type = map(object({
    identifier     = string
    description    = optional(string)
    parameters     = optional(map(string), {})
    resource_types = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.rules) : can(regex("^[a-z0-9-]{1,40}$", key))])
    error_message = "rules keys ${jsonencode([for key in keys(var.rules) : key if !can(regex("^[a-z0-9-]{1,40}$", key))])} are invalid. Allowed: 1 to 40 lowercase letters, digits or hyphens."
  }

  validation {
    condition     = alltrue([for rule in values(var.rules) : can(regex("^[A-Z0-9_]+$", rule.identifier))])
    error_message = "rules identifiers ${jsonencode([for rule in values(var.rules) : rule.identifier if !can(regex("^[A-Z0-9_]+$", rule.identifier))])} are invalid. Allowed: AWS managed rule identifiers, uppercase letters, digits and underscores."
  }

  validation {
    condition     = alltrue([for rule in values(var.rules) : alltrue([for type in rule.resource_types : can(regex("^AWS::[A-Za-z0-9]+::[A-Za-z0-9]+$", type))])])
    error_message = "rules resource_types must match AWS::<Service>::<Type>. Allowed: for example AWS::S3::Bucket."
  }
}
