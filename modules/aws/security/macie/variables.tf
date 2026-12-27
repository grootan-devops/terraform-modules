variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes the jobs again."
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
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "<application>-<environment>-<name> must be at most 200 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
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
  description = "false pauses Macie and its jobs, and keeps the findings."
  type        = bool
  default     = true
  nullable    = false
}

variable "update_minutes" {
  description = "How often a finding about a bucket setting that happens again is sent: 15 (default), 60 or 360 minutes. New ones come at once."
  type        = number
  default     = 15
  nullable    = false

  validation {
    condition     = contains([15, 60, 360], var.update_minutes)
    error_message = "update_minutes must be 15, 60 or 360."
  }
}

variable "results_export" {
  description = "Store the details of every scanned file in a bucket: bucket_name and prefix. AWS keeps them for only 90 days, and asks for this within 30 days. Needs kms_key_arn, your key in the Region of the bucket: AWS always encrypts the export."
  type = object({
    bucket_name = string
    kms_key_arn = string
    prefix      = optional(string, null)
  })
  default = null

  validation {
    condition     = try(var.results_export == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.results_export.bucket_name)) && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.results_export.kms_key_arn)), false)
    error_message = "results_export needs the name of a bucket, and kms_key_arn, the ARN of a KMS key and not an alias."
  }
}

variable "jobs" {
  description = "Scans of files for personal data, by a name. PAID by size. Choose buckets or buckets_of_accounts (account ID to bucket names), or let rules choose at each run, and a bucket must match all that you give: bucket_tags, bucket_accounts, bucket_access (public, not_public, unknown) and bucket_sharing (external, internal, not_shared, unknown). skip_buckets leaves out buckets of these rules. every: once (default), day, week or month, with on_weekday (MONDAY) and on_day (1). A repeated job reads only new files; scan_existing = false also skips the old ones at the start. sample_percent (100) reads only a part. prefixes, extensions and object_tags choose files, which must match all that you give. skip_prefixes, skip_extensions and skip_object_tags leave out files that match all of them, not only one. identifiers are labels of data_identifiers. Nearly every change makes a new job, which reads and costs again."
  type = map(object({
    description         = optional(string, null)
    buckets             = optional(list(string), [])
    buckets_of_accounts = optional(map(list(string)), {})
    bucket_tags         = optional(map(string), {})
    bucket_accounts     = optional(set(string), [])
    bucket_access       = optional(set(string), [])
    bucket_sharing      = optional(set(string), [])
    skip_buckets        = optional(set(string), [])
    every               = optional(string, "once")
    on_weekday          = optional(string, "MONDAY")
    on_day              = optional(number, 1)
    scan_existing       = optional(bool, true)
    sample_percent      = optional(number, 100)
    prefixes            = optional(list(string), [])
    extensions          = optional(list(string), [])
    skip_prefixes       = optional(list(string), [])
    skip_extensions     = optional(list(string), [])
    object_tags         = optional(map(string), {})
    skip_object_tags    = optional(map(string), {})
    identifiers         = optional(set(string), [])
    paused              = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.jobs : key if(length(value.buckets) + length(value.buckets_of_accounts) > 0) == (length(value.bucket_tags) + length(value.bucket_accounts) + length(value.bucket_access) + length(value.bucket_sharing) > 0) || length(value.skip_buckets) > 0 && !(length(value.bucket_tags) + length(value.bucket_accounts) + length(value.bucket_access) + length(value.bucket_sharing) > 0)]) == 0
    error_message = "jobs need buckets or buckets_of_accounts, or rules (bucket_tags, bucket_accounts, bucket_access, bucket_sharing), but not both kinds, and skip_buckets works only with rules. Invalid keys: ${join(", ", [for key, value in var.jobs : key if(length(value.buckets) + length(value.buckets_of_accounts) > 0) == (length(value.bucket_tags) + length(value.bucket_accounts) + length(value.bucket_access) + length(value.bucket_sharing) > 0) || length(value.skip_buckets) > 0 && !(length(value.bucket_tags) + length(value.bucket_accounts) + length(value.bucket_access) + length(value.bucket_sharing) > 0)])}."
  }

  validation {
    condition     = length([for key, value in var.jobs : key if length(setsubtract(value.bucket_access, ["public", "not_public", "unknown"])) + length(setsubtract(value.bucket_sharing, ["external", "internal", "not_shared", "unknown"])) + length([for account in value.bucket_accounts : account if !can(regex("^[0-9]{12}$", account))]) > 0]) == 0
    error_message = "jobs: bucket_access must be public, not_public or unknown, bucket_sharing external, internal, not_shared or unknown, and bucket_accounts 12-digit account IDs. Invalid keys: ${join(", ", [for key, value in var.jobs : key if length(setsubtract(value.bucket_access, ["public", "not_public", "unknown"])) + length(setsubtract(value.bucket_sharing, ["external", "internal", "not_shared", "unknown"])) + length([for account in value.bucket_accounts : account if !can(regex("^[0-9]{12}$", account))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.jobs : key if !contains(["once", "day", "week", "month"], value.every) || !contains(["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY", "SUNDAY"], value.on_weekday) || value.on_day < 1 || value.on_day > 31 || value.sample_percent < 1 || value.sample_percent > 100]) == 0
    error_message = "jobs: every must be once, day, week or month, on_weekday a day such as MONDAY, on_day from 1 to 31, and sample_percent from 1 to 100. Invalid keys: ${join(", ", [for key, value in var.jobs : key if !contains(["once", "day", "week", "month"], value.every) || !contains(["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY", "SUNDAY"], value.on_weekday) || value.on_day < 1 || value.on_day > 31 || value.sample_percent < 1 || value.sample_percent > 100])}."
  }

  validation {
    condition     = length([for key, value in var.jobs : key if length([for account in keys(value.buckets_of_accounts) : account if !can(regex("^[0-9]{12}$", account))]) > 0 || length(setsubtract(value.identifiers, keys(var.data_identifiers))) > 0 || !try(value.description == null ? true : length(value.description) <= 200, false)]) == 0
    error_message = "jobs: buckets_of_accounts needs 12-digit account IDs, identifiers must be keys of data_identifiers, and description has at most 200 characters. Invalid keys: ${join(", ", [for key, value in var.jobs : key if length([for account in keys(value.buckets_of_accounts) : account if !can(regex("^[0-9]{12}$", account))]) > 0 || length(setsubtract(value.identifiers, keys(var.data_identifiers))) > 0 || !try(value.description == null ? true : length(value.description) <= 200, false)])}."
  }
}

variable "data_identifiers" {
  description = "Your own patterns for data that Macie does not know, such as customer numbers, by a label: regex, keywords that must be near (within max_distance characters, 50) and ignore_words."
  type = map(object({
    regex        = string
    description  = optional(string, null)
    keywords     = optional(set(string), [])
    max_distance = optional(number, 50)
    ignore_words = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.data_identifiers : key if length(value.regex) < 1 || length(value.regex) > 512 || length(value.keywords) > 50 || length(value.ignore_words) > 10 || value.max_distance < 1 || value.max_distance > 300]) == 0
    error_message = "data_identifiers: regex has at most 512 characters, keywords 50 entries, ignore_words 10, and max_distance is from 1 to 300. Invalid keys: ${join(", ", [for key, value in var.data_identifiers : key if length(value.regex) < 1 || length(value.regex) > 512 || length(value.keywords) > 50 || length(value.ignore_words) > 10 || value.max_distance < 1 || value.max_distance > 300])}."
  }

  validation {
    condition     = length([for key, value in var.data_identifiers : key if length([for word in value.keywords : word if length(word) < 3 || length(word) > 90]) + length([for word in value.ignore_words : word if length(word) < 4 || length(word) > 90]) > 0]) == 0
    error_message = "data_identifiers: a keyword has 3 to 90 characters, and an ignore word 4 to 90. Invalid keys: ${join(", ", [for key, value in var.data_identifiers : key if length([for word in value.keywords : word if length(word) < 3 || length(word) > 90]) + length([for word in value.ignore_words : word if length(word) < 4 || length(word) > 90]) > 0])}."
  }
}

variable "filters" {
  description = "Saved filters of findings, by a name. archive = true hides matching findings, also from alerts. criteria: name of a field, such as type or resourcesAffected.s3Bucket.name, to eq, neq, eq_exact_match, gt, gte, lt or lte."
  type = map(object({
    description = optional(string, null)
    archive     = optional(bool, false)
    position    = optional(number, null)
    criteria = map(object({
      eq             = optional(set(string), null)
      neq            = optional(set(string), null)
      eq_exact_match = optional(set(string), null)
      gt             = optional(string, null)
      gte            = optional(string, null)
      lt             = optional(string, null)
      lte            = optional(string, null)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.filters : key if !can(regex("^[A-Za-z0-9_-]{1,30}$", key)) || length(value.criteria) == 0 || length("${var.application}-${var.environment}-${var.name}-${key}") > 64]) == 0
    error_message = "filters names must have only letters, digits, _ and -, at most 30, need criteria, and <application>-<environment>-<name>-<key> has at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.filters : key if !can(regex("^[A-Za-z0-9_-]{1,30}$", key)) || length(value.criteria) == 0 || length("${var.application}-${var.environment}-${var.name}-${key}") > 64])}."
  }
}

variable "delegated_admin_account_id" {
  description = "Account that manages Macie for the organization. Only in the management account, once for each Region."
  type        = string
  default     = null

  validation {
    condition     = var.delegated_admin_account_id == null ? true : can(regex("^[0-9]{12}$", var.delegated_admin_account_id))
    error_message = "delegated_admin_account_id must have 12 digits."
  }
}

variable "organization" {
  description = "Only in the account of delegated_admin_account_id. auto_enable = true (default) turns Macie on in each new account of the organization. Accounts that exist already go into members."
  type        = object({ auto_enable = optional(bool, true) })
  default     = null
}

variable "members" {
  description = "Accounts that this one manages, by a label: account_id and email of its root user. invite = true asks an account that is not in the organization. enabled = false pauses Macie there."
  type = map(object({
    account_id = string
    email      = string
    invite     = optional(bool, false)
    message    = optional(string, null)
    enabled    = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.members : key if !can(regex("^[0-9]{12}$", value.account_id)) || !can(regex("^[^@ ]+@[^@ ]+$", value.email))]) == 0
    error_message = "members need account_id with 12 digits and email. Invalid keys: ${join(", ", [for key, value in var.members : key if !can(regex("^[0-9]{12}$", value.account_id)) || !can(regex("^[^@ ]+@[^@ ]+$", value.email))])}."
  }
}

variable "accept_invitation_from" {
  description = "ID of an account outside the organization that may manage Macie here."
  type        = string
  default     = null

  validation {
    condition     = var.accept_invitation_from == null ? true : can(regex("^[0-9]{12}$", var.accept_invitation_from))
    error_message = "accept_invitation_from must have 12 digits."
  }
}

variable "alerts" {
  description = "Messages to an SNS topic, by a label, off by default. events: personal_data (default), when a job finds some, and bucket_setting (default), when a bucket becomes public or loses its encryption. only_high = true leaves out low and medium ones. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["personal_data", "bucket_setting"])
    only_high     = optional(bool, false)
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-macie-${key}") > 64]) == 0
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-macie-<key> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-macie-${key}") > 64])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))]) == 0
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["personal_data", "bucket_setting"])) > 0]) == 0
    error_message = "alerts[*].events must be personal_data or bucket_setting. Invalid keys: ${join(", ", [for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["personal_data", "bucket_setting"])) > 0])}."
  }
}
