variable "application" {
  description = "First part of the bucket name. Lowercase letters, digits and -. A change fails at plan, because the files would be lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.application))
    error_message = "application must have only lowercase letters, digits and -, and no - at the start or end. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. Changes no default. A change fails at plan, because the files would be lost."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the bucket name <application>-<environment>-<name>. Lowercase letters, digits and -. A change fails at plan, because the files would be lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.name))
    error_message = "name must have only lowercase letters, digits and -, and no - at the start or end. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Additional tags, at most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9+=._:/ @-]{1,128}$", key)) && !startswith(lower(key), "aws:") && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and must not start with aws:. Values have at most 256 characters. Got the keys ${join(", ", keys(var.tags))}."
  }
}

variable "bucket_name" {
  description = "Own first part of the name in place of <application>-<environment>-<name>. The module always adds --<zone_id>--x-s3. A change fails at plan, because the files would be lost."
  type        = string
  default     = null

  validation {
    condition     = var.bucket_name == null || can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.bucket_name))
    error_message = "bucket_name must have only lowercase letters, digits and -, and no - at the start or end. Got \"${coalesce(var.bucket_name, "null")}\"."
  }

  validation {
    condition     = var.bucket_name == null || !can(regex("^(xn--|sthree-|amzn-s3-demo-)|(-s3alias|--ol-s3|--x-s3|--table-s3|-an)$", var.bucket_name))
    error_message = "bucket_name must not start with xn--, sthree- or amzn-s3-demo-, and not end with -s3alias, --ol-s3, --x-s3, --table-s3 or -an, which AWS reserves. Got \"${coalesce(var.bucket_name, "null")}\"."
  }
}

variable "zone_id" {
  description = "ID of the zone, such as euw1-az1, not its name eu-west-1a: the ID is the same zone in every account. S3 Express exists only in some zones, see the README. Take the zone of your servers. A change fails at plan, because the files would be lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)+$", var.zone_id)) && !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9][a-z]?$", var.zone_id))
    error_message = "zone_id must be the ID of a zone such as euw1-az1, not a name such as eu-west-1a. Got \"${var.zone_id}\"."
  }

  validation {
    condition     = length("${coalesce(var.bucket_name, "${var.application}-${var.environment}-${var.name}")}--${var.zone_id}--x-s3") <= 63
    error_message = "The whole bucket name with --<zone_id>--x-s3 must be at most 63 characters. Got ${length("${coalesce(var.bucket_name, "${var.application}-${var.environment}-${var.name}")}--${var.zone_id}--x-s3")}. Shorten application or name, or set bucket_name."
  }
}

variable "local_zone" {
  description = "Set true when zone_id is a Local Zone. AWS must first open the Local Zone for your account. A change fails at plan, because the files would be lost."
  type        = bool
  default     = false
  nullable    = false
}

variable "force_destroy" {
  description = "Delete all files when the bucket is destroyed. With false, the destroy fails while files are in the bucket. Set it and apply before the destroy."
  type        = bool
  default     = false
  nullable    = false
}

variable "encryption" {
  description = "Encryption of new files: customer_key uses kms_key_arn, aws_key uses keys that S3 owns (SSE-S3). S3 always encrypts."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key. Required while encryption is customer_key. It must be symmetric and in the account and Region of the bucket. Create it with security/kms. **A bucket takes only one key in its whole life:** another key fails at plan."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "min_tls_version" {
  description = "Oldest TLS version that a client may use: 1.2 or 1.3. HTTP does not work at all."
  type        = string
  default     = "1.2"
  nullable    = false

  validation {
    condition     = contains(["1.2", "1.3"], var.min_tls_version)
    error_message = "min_tls_version must be 1.2 or 1.3. Got \"${var.min_tls_version}\"."
  }
}

variable "allow" {
  description = "Who may use the files, by label. Needed for other accounts; roles of this account can also use reader_policy_json and writer_policy_json. principal_arns are roles, users or accounts (arn:aws:iam::<account>:root). access is read or read_write. Express knows no rights for a single folder here: use access_points for that."
  type = map(object({
    principal_arns = set(string)
    access         = optional(string, "read")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, allow in var.allow : can(regex("^[a-z][a-z0-9-]*$", label)) && contains(["read", "read_write"], allow.access) && length(allow.principal_arns) > 0])
    error_message = "allow needs labels of lowercase letters, digits and -, principal_arns, and an access of read or read_write. Got ${jsonencode({ for label, allow in var.allow : label => allow.access })}."
  }

  validation {
    condition     = alltrue(flatten([for allow in values(var.allow) : [for arn in allow.principal_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/.+)$", arn))]]))
    error_message = "allow[*].principal_arns must be ARNs of roles, users or accounts (arn:aws:iam::<account>:root)."
  }
}

variable "access_points" {
  description = "More names for this bucket, by label, each with own limits: prefixes are the only folders it can reach, permissions the only calls, such as GetObject and ListBucket. Empty means all. vpc = { id } lets only that network in. allow works as for the bucket. A change of the label or vpc makes a new access point."
  type = map(object({
    vpc         = optional(object({ id = string }), null)
    prefixes    = optional(set(string), [])
    permissions = optional(set(string), [])
    allow = optional(map(object({
      principal_arns = set(string)
      access         = optional(string, "read")
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.access_points) : can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", label)) && length("${coalesce(var.bucket_name, "${var.application}-${var.environment}-${var.name}")}-${label}") <= 50])
    error_message = "access_points labels must have only lowercase letters, digits and -, and the name of the bucket without its end, with -<label>, at most 50 characters. Got ${join(", ", keys(var.access_points))}."
  }

  validation {
    condition     = alltrue([for point in values(var.access_points) : point.vpc == null || can(regex("^vpc-[0-9a-f]+$", point.vpc.id))])
    error_message = "access_points[*].vpc.id must be a VPC ID such as vpc-0123456789abcdef0. Got ${jsonencode({ for label, point in var.access_points : label => point.vpc })}."
  }

  validation {
    condition     = alltrue([for point in values(var.access_points) : length(join("", point.prefixes)) < 256 && alltrue([for prefix in point.prefixes : length(prefix) > 0 && !startswith(prefix, "/")])])
    error_message = "access_points[*].prefixes must not be empty or start with /, and all of one access point together must be under 256 characters. Got ${jsonencode({ for label, point in var.access_points : label => point.prefixes })}."
  }

  validation {
    condition     = alltrue([for point in values(var.access_points) : length(setsubtract(point.permissions, ["PutObject", "GetObject", "DeleteObject", "ListBucket", "GetObjectAttributes", "AbortMultipartUpload", "ListBucketMultipartUploads", "ListMultipartUploadParts"])) == 0])
    error_message = "access_points[*].permissions take PutObject, GetObject, DeleteObject, ListBucket, GetObjectAttributes, AbortMultipartUpload, ListBucketMultipartUploads and ListMultipartUploadParts. Got ${jsonencode({ for label, point in var.access_points : label => point.permissions })}."
  }

  validation {
    condition     = alltrue(flatten([for point in values(var.access_points) : [for label, allow in point.allow : can(regex("^[a-z][a-z0-9-]*$", label)) && contains(["read", "read_write"], allow.access) && length(allow.principal_arns) > 0]]))
    error_message = "access_points[*].allow needs labels of lowercase letters, digits and -, principal_arns, and an access of read or read_write. Got ${jsonencode({ for label, point in var.access_points : label => { for name, allow in point.allow : name => allow.access } })}."
  }

  validation {
    condition     = alltrue(flatten([for point in values(var.access_points) : [for allow in values(point.allow) : [for arn in allow.principal_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/.+)$", arn))]]]))
    error_message = "access_points[*].allow[*].principal_arns must be ARNs of roles, users or accounts (arn:aws:iam::<account>:root)."
  }
}

variable "retention" {
  description = "Clean-up of the whole bucket: delete_after_days deletes every file after so many days (null, the default, keeps them), and abort_uploads_after_days removes unfinished uploads (7, 0 for never). Express costs much more for each GB than normal S3, so delete what is no longer needed."
  type = object({
    delete_after_days        = optional(number, null)
    abort_uploads_after_days = optional(number, 7)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.retention.delete_after_days == null ? true : var.retention.delete_after_days >= 1 && floor(var.retention.delete_after_days) == var.retention.delete_after_days
    error_message = "retention.delete_after_days must be a whole number from 1, or null to keep the files. Got ${jsonencode(var.retention.delete_after_days)}."
  }

  validation {
    condition     = var.retention.abort_uploads_after_days >= 0 && floor(var.retention.abort_uploads_after_days) == var.retention.abort_uploads_after_days
    error_message = "retention.abort_uploads_after_days must be a whole number, or 0 for never. Got ${var.retention.abort_uploads_after_days}."
  }
}

variable "lifecycle_rules" {
  description = "Delete some files earlier, by label: delete_after_days, for files that match all of prefix (a folder with / at the end), larger_than_bytes and smaller_than_bytes. AWS cannot move files of Express to cheaper storage."
  type = map(object({
    enabled            = optional(bool, true)
    prefix             = optional(string, null)
    larger_than_bytes  = optional(number, null)
    smaller_than_bytes = optional(number, null)
    delete_after_days  = number
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.lifecycle_rules) <= 999 && alltrue([for label in keys(var.lifecycle_rules) : can(regex("^[a-z][a-z0-9_-]{0,254}$", label)) && label != "retention"])
    error_message = "lifecycle_rules takes at most 999 labels. They start with a lowercase letter and have only lowercase letters, digits, _ and -. retention is taken. Got ${join(", ", keys(var.lifecycle_rules))}."
  }

  validation {
    condition     = alltrue([for rule in values(var.lifecycle_rules) : rule.prefix == null ? true : can(regex("^[^/].*/$", rule.prefix))])
    error_message = "lifecycle_rules[*].prefix must be a folder such as cache/, with / at the end and not at the start. Got ${jsonencode({ for label, rule in var.lifecycle_rules : label => rule.prefix })}."
  }

  validation {
    condition     = alltrue([for rule in values(var.lifecycle_rules) : try(rule.delete_after_days >= 1 && floor(rule.delete_after_days) == rule.delete_after_days && rule.delete_after_days <= coalesce(var.retention.delete_after_days, rule.delete_after_days), false)])
    error_message = "lifecycle_rules[*].delete_after_days must be a whole number from 1, and not above retention.delete_after_days, which wins. Got ${jsonencode({ for label, rule in var.lifecycle_rules : label => rule.delete_after_days })}."
  }

  validation {
    condition     = alltrue([for rule in values(var.lifecycle_rules) : coalesce(rule.larger_than_bytes, 0) >= 0 && (rule.smaller_than_bytes == null ? true : rule.smaller_than_bytes > coalesce(rule.larger_than_bytes, 0))])
    error_message = "lifecycle_rules[*].larger_than_bytes must be 0 or more, and below smaller_than_bytes. Got ${jsonencode({ for label, rule in var.lifecycle_rules : label => [rule.larger_than_bytes, rule.smaller_than_bytes] })}."
  }
}

variable "inventories" {
  description = "Daily or weekly lists of all files, by label, written to a normal bucket. bucket: arn, account_id (own account by default), prefix, and kms_key = { arn } to encrypt the list with a key. That bucket and key must allow s3express.amazonaws.com, see the README. format is Parquet, ORC or CSV. fields are extra columns."
  type = map(object({
    enabled   = optional(bool, true)
    prefix    = optional(string, null)
    frequency = optional(string, "Weekly")
    format    = optional(string, "Parquet")
    fields    = optional(set(string), ["Size", "LastModifiedDate", "StorageClass", "EncryptionStatus"])
    bucket = object({
      arn        = string
      account_id = optional(string, null)
      prefix     = optional(string, null)
      kms_key    = optional(object({ arn = string }), null)
    })
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, inventory in var.inventories : can(regex("^[a-z][a-z0-9-]{0,62}$", label)) && contains(["Daily", "Weekly"], inventory.frequency) && contains(["Parquet", "ORC", "CSV"], inventory.format)])
    error_message = "inventories need labels of lowercase letters, digits and -, a frequency of Daily or Weekly and a format of Parquet, ORC or CSV. Got ${jsonencode({ for label, inventory in var.inventories : label => [inventory.frequency, inventory.format] })}."
  }

  validation {
    condition     = alltrue([for inventory in values(var.inventories) : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", inventory.bucket.arn)) && (inventory.bucket.account_id == null || can(regex("^[0-9]{12}$", inventory.bucket.account_id)))])
    error_message = "inventories[*].bucket needs the ARN of a normal bucket and, if set, a 12-digit account_id. Got ${jsonencode({ for label, inventory in var.inventories : label => inventory.bucket })}."
  }

  validation {
    condition     = alltrue([for inventory in values(var.inventories) : length(setsubtract(inventory.fields, ["Size", "LastModifiedDate", "StorageClass", "ETag", "IsMultipartUploaded", "EncryptionStatus", "BucketKeyStatus", "ChecksumAlgorithm", "LifecycleExpirationDate"])) == 0])
    error_message = "inventories[*].fields take Size, LastModifiedDate, StorageClass, ETag, IsMultipartUploaded, EncryptionStatus, BucketKeyStatus, ChecksumAlgorithm and LifecycleExpirationDate. Got ${jsonencode({ for label, inventory in var.inventories : label => inventory.fields })}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. disabled skips keys and thresholds changes them: server_errors and client_errors in percent, first_byte_latency in milliseconds, and bucket_size in GiB. first_byte_latency and bucket_size exist only with a threshold."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds)), ["server_errors", "client_errors", "first_byte_latency", "bucket_size"])) == 0
    error_message = "alarms.disabled and alarms.thresholds take server_errors, client_errors, first_byte_latency and bucket_size. Got ${join(", ", distinct(concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds))))}."
  }

  validation {
    condition     = alltrue([for key, value in var.alarms.thresholds : try(value > 0 && (!contains(["server_errors", "client_errors"], key) || value <= 100), false)])
    error_message = "alarms.thresholds must be above 0, and server_errors and client_errors at most 100 percent. Got ${jsonencode(var.alarms.thresholds)}."
  }
}
