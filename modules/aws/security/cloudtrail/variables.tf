variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new trail."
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
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 100
    error_message = "<application>-<environment>-<name> must be at most 100 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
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

variable "bucket_name" {
  description = "Bucket for the log files. Make it with storage/s3/standard and log_delivery cloudtrail. It can be in another account."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.bucket_name))
    error_message = "bucket_name must be the name of a bucket. Got \"${var.bucket_name}\"."
  }
}

variable "bucket_prefix" {
  description = "Folder in the bucket, without a slash at the end."
  type        = string
  default     = null

  validation {
    condition     = var.bucket_prefix == null ? true : can(regex("^[A-Za-z0-9!_.*'()/-]{1,200}$", var.bucket_prefix)) && !endswith(coalesce(var.bucket_prefix, "x"), "/")
    error_message = "bucket_prefix must not end with a slash."
  }
}

variable "encryption" {
  description = "Encryption of the log files: customer_key uses kms_key_arn, aws_key uses the key of AWS."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the log files. Needed with encryption customer_key. Create it with security/kms."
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

variable "enabled" {
  description = "false stops the recording, but keeps the trail. An attacker would do the same, so use it only for a short time."
  type        = bool
  default     = true
  nullable    = false
}

variable "all_regions" {
  description = "Record every Region, also new ones. IAM and other global services are in it too. false records only this Region."
  type        = bool
  default     = true
  nullable    = false
}

variable "organization" {
  description = "Record every account of the organization. Only in the management account or the delegated administrator, and with all_regions. The bucket needs a policy for it, see the README."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.organization || var.all_regions
    error_message = "organization needs all_regions = true."
  }
}

variable "management_events" {
  description = "Changes and reads of settings, such as a new role: all (default), write, read or none. The first copy in each Region is free. exclude leaves out noisy services: kms and rds_data."
  type = object({
    record  = optional(string, "all")
    exclude = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["all", "write", "read", "none"], var.management_events.record) && length(setsubtract(var.management_events.exclude, ["kms", "rds_data"])) == 0
    error_message = "management_events.record must be all, write, read or none, and exclude kms or rds_data."
  }

  validation {
    condition     = var.management_events.record != "none" || length(var.data_events) + length(var.network_events) > 0
    error_message = "The trail records nothing. Set management_events, data_events or network_events."
  }
}

variable "data_events" {
  description = "Work with data, such as reading a file, by a label. PAID for each event. type is AWS::S3::Object, AWS::Lambda::Function, AWS::DynamoDB::Table or another type of AWS. arns are the start of the ARNs, such as arn:aws:s3:::my-bucket/, all without it. arn_endings are the ends, such as .csv: with arns too, one of both is enough. except_arns and except_arn_endings leave some out, event_names takes only some calls, and only is read or write."
  type = map(object({
    type        = string
    arns        = optional(list(string), [])
    except_arns = optional(list(string), [])
    event_names = optional(list(string), [])
    only        = optional(string, null)

    arn_endings        = optional(list(string), [])
    except_arn_endings = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.data_events : key if !can(regex("^AWS::[A-Za-z0-9]+::[A-Za-z0-9]+$", value.type)) || !try(value.only == null ? true : contains(["read", "write"], value.only), false)]) == 0
    error_message = "data_events need a type such as AWS::S3::Object, and only must be read or write. Invalid keys: ${join(", ", [for key, value in var.data_events : key if !can(regex("^AWS::[A-Za-z0-9]+::[A-Za-z0-9]+$", value.type)) || !try(value.only == null ? true : contains(["read", "write"], value.only), false)])}."
  }

  validation {
    condition     = length([for key, value in var.data_events : key if length([for arn in concat(value.arns, value.except_arns) : arn if !startswith(arn, "arn:aws")]) > 0]) == 0
    error_message = "data_events[*].arns and except_arns must start with arn:aws. Invalid keys: ${join(", ", [for key, value in var.data_events : key if length([for arn in concat(value.arns, value.except_arns) : arn if !startswith(arn, "arn:aws")]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.data_events : key if length([for ending in concat(value.arn_endings, value.except_arn_endings) : ending if !try(length(ending) >= 1 && length(ending) <= 2048, false)]) > 0]) == 0
    error_message = "data_events[*].arn_endings and except_arn_endings must have 1 to 2048 characters. Invalid keys: ${join(", ", [for key, value in var.data_events : key if length([for ending in concat(value.arn_endings, value.except_arn_endings) : ending if !try(length(ending) >= 1 && length(ending) <= 2048, false)]) > 0])}."
  }
}

variable "network_events" {
  description = "Calls that go through your VPC endpoints, by a label: service, such as s3.amazonaws.com, and event_names. PAID for each event."
  type = map(object({
    service     = string
    event_names = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.network_events : key if !can(regex("^[a-z0-9-]+\\.amazonaws\\.com$", value.service))]) == 0
    error_message = "network_events[*].service must be a name such as s3.amazonaws.com. Invalid keys: ${join(", ", [for key, value in var.network_events : key if !can(regex("^[a-z0-9-]+\\.amazonaws\\.com$", value.service))])}."
  }
}

variable "insights" {
  description = "Finds unusual numbers of calls: call_rate and error_rate. PAID by the number of events. Needs management_events all or write for call_rate, and any for error_rate."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(setsubtract(var.insights, ["call_rate", "error_rate"])) == 0
    error_message = "insights must be call_rate or error_rate."
  }

  validation {
    condition     = length(var.insights) == 0 || var.management_events.record != "none" && !(contains(var.insights, "call_rate") && var.management_events.record == "read")
    error_message = "insights need management_events: call_rate needs all or write."
  }
}

variable "logs" {
  description = "A copy in CloudWatch Logs, to search it at once and for metrics. Off by default. PAID by size."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_in_days)
    error_message = "logs.retention_in_days must be a number of days that CloudWatch Logs allows, such as 3, 30 or 365."
  }
}

variable "files_topic_arn" {
  description = "SNS topic that gets a message for each new log file, for tools that read them. The topic and its key must allow cloudtrail.amazonaws.com, see the README. For messages to people use alerts."
  type        = string
  default     = null

  validation {
    condition     = var.files_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.files_topic_arn))
    error_message = "files_topic_arn must be the ARN of a standard SNS topic."
  }
}

variable "record_own_deliveries" {
  description = "Also record that CloudTrail writes its own log files. Matters only when data_events include the bucket of the trail."
  type        = bool
  default     = true
  nullable    = false
}

variable "delegated_admin_account_id" {
  description = "Member account that may manage the trails of the organization. Only in the management account. Leave it out when delegated_administrators of the module organization has cloudtrail.amazonaws.com."
  type        = string
  default     = null

  validation {
    condition     = var.delegated_admin_account_id == null ? true : can(regex("^[0-9]{12}$", var.delegated_admin_account_id))
    error_message = "delegated_admin_account_id must have 12 digits."
  }
}

variable "role" {
  description = "Your own role for the copy in CloudWatch Logs, as { arn }. By default the module makes one. It must trust cloudtrail.amazonaws.com."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role."
  }

  validation {
    condition     = var.role == null || length(var.managed_policy_arns) == 0 && var.permissions_boundary_arn == null
    error_message = "managed_policy_arns and permissions_boundary_arn belong to the role of the module. Leave them out together with role."
  }
}

variable "managed_policy_arns" {
  description = "ARNs of more policies for the role of the module."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of a policy that limits the roles of the module. Null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy."
  }
}

variable "alerts" {
  description = "Messages to an SNS topic, by a label, off by default. events: trail_changed (default), when somebody stops, changes or deletes a trail, root_used (default), login_without_mfa, access_key_created and key_deletion, when a KMS key is turned off or deleted. enabled = false pauses it. alert_regions says from where. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["trail_changed", "root_used"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-trail-${key}") > 64]) == 0
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-trail-<key> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-trail-${key}") > 64])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))]) == 0
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["trail_changed", "root_used", "login_without_mfa", "access_key_created", "key_deletion"])) > 0]) == 0
    error_message = "alerts[*].events must be trail_changed, root_used, login_without_mfa, access_key_created or key_deletion. Invalid keys: ${join(", ", [for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["trail_changed", "root_used", "login_without_mfa", "access_key_created", "key_deletion"])) > 0])}."
  }
}

variable "alert_regions" {
  description = "Regions whose events reach alerts too. AWS records a sign-in as root in us-east-1, us-east-2 or us-west-2, and every call of IAM in us-east-1: these three are the default, and none in China and GovCloud. For login_without_mfa add the Regions where your people sign in, such as eu-north-1 and ap-southeast-2. A rule in each one sends the events to this Region. [] is only this Region."
  type        = set(string)
  default     = null

  validation {
    condition     = var.alert_regions == null ? true : alltrue([for region in var.alert_regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))])
    error_message = "alert_regions must be names of Regions such as us-east-1. Got ${var.alert_regions == null ? "null" : join(", ", var.alert_regions)}."
  }
}
