variable "application" {
  description = "Application name. First part of the rendered name <application>-<environment>-<name> and the Application tag. Lowercase letters, digits and hyphens, starting with a letter or digit; no periods. Must not start with xn--, sthree- or amzn-s3-demo- (S3 reserved prefixes)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application)) && !startswith(var.application, "xn--") && !startswith(var.application, "sthree-") && !startswith(var.application, "amzn-s3-demo-")
    error_message = "application is \"${var.application}\". Allowed: lowercase letters, digits and hyphens matching ^[a-z0-9][a-z0-9-]*$, not starting with xn--, sthree- or amzn-s3-demo- (S3 bucket naming rules)."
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
  description = "Bucket name part. The bucket is named <application>-<environment>-<name>-<8-character hash of account and Region> unless bucket.name_override is set. Lowercase letters, digits and hyphens, starting and ending with a letter or digit; no periods. Without name_override the rendered name <application>-<environment>-<name> is at most 54 characters (the hash suffix makes 63)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.name))
    error_message = "name is \"${var.name}\". Allowed: lowercase letters, digits and hyphens matching ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ (no periods)."
  }

  validation {
    condition     = var.bucket.name_override != null || length("${var.application}-${var.environment}-${var.name}") <= 54
    error_message = "The rendered name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 54, because the module appends - and an 8-character hash and S3 bucket names are at most 63 characters. Shorten name or set bucket.name_override."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the bucket, and passed to the replication role and alarm children. At most 46. Provider default_tags count against the same 50-tag AWS limit."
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

  # With replication.create the tags also go to the replication role (security/iam/role). IAM
  # restricts the tag character set and treats keys as case-insensitive, so the three checks
  # below repeat the child's rules. Failing here names this module's input rather than the child's.
  validation {
    condition = !var.replication.create || alltrue([
      for key, value in var.tags :
      can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))
    ])
    error_message = "replication.create is true and tags ${jsonencode([for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)))])} are not valid IAM tags (they also tag the replication role). Allowed: keys of 1 to 128 and values of 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -."
  }

  validation {
    condition     = !var.replication.create || length(distinct([for key in keys(var.tags) : lower(key)])) == length(var.tags)
    error_message = "replication.create is true and tags keys ${jsonencode(keys(var.tags))} are not unique ignoring case. They also tag the replication role, and IAM tag keys are not case-sensitive. Allowed: keys that differ by more than case."
  }

  validation {
    condition = !var.replication.create || alltrue([
      for key in keys(var.tags) :
      !contains(["application", "environment", "name", "managedby"], lower(key)) || contains(["Application", "Environment", "Name", "ManagedBy"], key)
    ])
    error_message = "replication.create is true and tags keys ${jsonencode([for key in keys(var.tags) : key if contains(["application", "environment", "name", "managedby"], lower(key)) && !contains(["Application", "Environment", "Name", "ManagedBy"], key)])} differ only by case from a governance tag (Application, Environment, Name, ManagedBy). They also tag the replication role, where IAM would treat them as the same key. Allowed: the exact governance key, which the module overrides, or a different key."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed, symmetric KMS key that encrypts every object in the bucket (SSE-KMS default encryption). Required. Create the key with security/kms at the root of your stack, in the bucket's Region, and pass its arn. The module resolves a key ID to the key ARN; aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN set as the permissions boundary of the replication role. Used only when replication.create is true. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", coalesce(var.permissions_boundary_arn, "null")))
    error_message = "permissions_boundary_arn is \"${coalesce(var.permissions_boundary_arn, "null")}\". Allowed: null or an IAM policy ARN matching ^arn:aws[a-z-]*:iam::(aws|<12-digit account>):policy/<path and name>$."
  }
}

variable "bucket" {
  description = "Bucket settings. name_override (null) replaces the rendered name and hash with an exact bucket name: 3 to 63 lowercase letters, digits and hyphens, no periods, none of the S3 reserved prefixes or suffixes. force_destroy (false) deletes every object version when the bucket is destroyed; it takes effect only after an apply that sets it. Changing the name recreates the bucket."
  type = object({
    name_override = optional(string)
    force_destroy = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.bucket.name_override == null || can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", coalesce(var.bucket.name_override, "null")))
    error_message = "bucket.name_override is \"${coalesce(var.bucket.name_override, "null")}\". Allowed: null or 3 to 63 lowercase letters, digits and hyphens matching ^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$ (periods are not accepted)."
  }

  validation {
    condition = var.bucket.name_override == null || !(
      anytrue([for prefix in ["xn--", "sthree-", "amzn-s3-demo-"] : startswith(coalesce(var.bucket.name_override, "null"), prefix)]) ||
      anytrue([for suffix in ["-s3alias", "--ol-s3", "--x-s3", "--table-s3"] : endswith(coalesce(var.bucket.name_override, "null"), suffix)])
    )
    error_message = "bucket.name_override is \"${coalesce(var.bucket.name_override, "null")}\". Allowed: a name that does not start with xn--, sthree- or amzn-s3-demo- and does not end with -s3alias, --ol-s3, --x-s3 or --table-s3 (S3 reserved prefixes and suffixes)."
  }
}

variable "encryption" {
  description = "Default encryption. sse_algorithm is aws:kms (default) or aws:kms:dsse (dual-layer); both use kms_key_arn. bucket_key_enabled (true) reduces KMS requests; S3 Bucket Keys are not supported with aws:kms:dsse. SSE-C uploads are always blocked."
  type = object({
    sse_algorithm      = optional(string, "aws:kms")
    bucket_key_enabled = optional(bool, true)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["aws:kms", "aws:kms:dsse"], var.encryption.sse_algorithm)
    error_message = "encryption.sse_algorithm is \"${var.encryption.sse_algorithm}\". Allowed: aws:kms or aws:kms:dsse. SSE-S3 (AES256) and SSE-C are not accepted."
  }

  validation {
    condition     = !(var.encryption.sse_algorithm == "aws:kms:dsse" && var.encryption.bucket_key_enabled)
    error_message = "encryption.sse_algorithm is aws:kms:dsse and encryption.bucket_key_enabled is true. Allowed: bucket_key_enabled = false with aws:kms:dsse (S3 Bucket Keys are not supported for DSSE-KMS)."
  }
}

variable "versioning" {
  description = "Versioning. status is Enabled (default) or Suspended. Versioning is the recovery path; replication needs Enabled."
  type = object({
    status = optional(string, "Enabled")
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["Enabled", "Suspended"], var.versioning.status)
    error_message = "versioning.status is \"${var.versioning.status}\". Allowed: Enabled or Suspended."
  }
}

variable "public_access_block" {
  description = "Bucket public access block. All four flags default to true. Setting one to false is an explicit public-exposure opt-in."
  type = object({
    block_public_acls       = optional(bool, true)
    block_public_policy     = optional(bool, true)
    ignore_public_acls      = optional(bool, true)
    restrict_public_buckets = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "policy_statements" {
  description = "Extra bucket-policy statements keyed by Sid. Each has effect (Allow or Deny, default Allow), actions (s3: actions, no * or s3:*), resource_suffixes (appended to the bucket ARN: \"\" is the bucket, \"/*\" every object; default [\"/*\"]), principals (list of {type, identifiers}; no * principal on Allow) and conditions (list of {test, variable, values}). Keys DenyInsecureTransport, DenyOutdatedTls, DenyUnexpectedEncryptionAlgorithm and DenyUnexpectedKmsKey are reserved; those statements are always present."
  type = map(object({
    effect            = optional(string, "Allow")
    actions           = list(string)
    resource_suffixes = optional(list(string), ["/*"])
    principals = list(object({
      type        = string
      identifiers = list(string)
    }))
    conditions = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.policy_statements) : can(regex("^[A-Za-z0-9]{1,64}$", key))])
    error_message = "policy_statements keys ${jsonencode([for key in keys(var.policy_statements) : key if !can(regex("^[A-Za-z0-9]{1,64}$", key))])} are invalid. Allowed: ^[A-Za-z0-9]{1,64}$ (the key is the statement Sid)."
  }

  validation {
    condition     = alltrue([for key in keys(var.policy_statements) : !contains(["DenyInsecureTransport", "DenyOutdatedTls", "DenyUnexpectedEncryptionAlgorithm", "DenyUnexpectedKmsKey"], key)])
    error_message = "policy_statements keys ${jsonencode([for key in keys(var.policy_statements) : key if contains(["DenyInsecureTransport", "DenyOutdatedTls", "DenyUnexpectedEncryptionAlgorithm", "DenyUnexpectedKmsKey"], key)])} are reserved. Allowed: any key except DenyInsecureTransport, DenyOutdatedTls, DenyUnexpectedEncryptionAlgorithm and DenyUnexpectedKmsKey."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : contains(["Allow", "Deny"], statement.effect)])
    error_message = "policy_statements with an invalid effect: ${jsonencode({ for key, statement in var.policy_statements : key => statement.effect if !contains(["Allow", "Deny"], statement.effect) })}. Allowed: Allow or Deny."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : length(statement.actions) >= 1 && alltrue([for action in statement.actions : can(regex("^s3:[A-Za-z0-9*]+$", action)) && !contains(["s3:*"], lower(action))])])
    error_message = "policy_statements with invalid actions: ${jsonencode({ for key, statement in var.policy_statements : key => statement.actions if !(length(statement.actions) >= 1 && alltrue([for action in statement.actions : can(regex("^s3:[A-Za-z0-9*]+$", action)) && !contains(["s3:*"], lower(action))])) })}. Allowed: one or more s3:<Action> entries; * and s3:* are rejected (least privilege)."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : length(statement.resource_suffixes) >= 1 && alltrue([for suffix in statement.resource_suffixes : suffix == "" || can(regex("^/[^\\s]*$", suffix))])])
    error_message = "policy_statements with invalid resource_suffixes: ${jsonencode({ for key, statement in var.policy_statements : key => statement.resource_suffixes if !(length(statement.resource_suffixes) >= 1 && alltrue([for suffix in statement.resource_suffixes : suffix == "" || can(regex("^/[^\\s]*$", suffix))])) })}. Allowed: one or more of \"\" (the bucket) or a suffix starting with / (objects, for example /* or /reports/*)."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : length(statement.principals) >= 1 && alltrue([for principal in statement.principals : contains(["AWS", "Service", "Federated", "CanonicalUser"], principal.type) && length(principal.identifiers) >= 1])])
    error_message = "policy_statements with invalid principals: ${jsonencode([for key, statement in var.policy_statements : key if !(length(statement.principals) >= 1 && alltrue([for principal in statement.principals : contains(["AWS", "Service", "Federated", "CanonicalUser"], principal.type) && length(principal.identifiers) >= 1]))])}. Allowed: at least one principal of type AWS, Service, Federated or CanonicalUser, each with at least one identifier."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : statement.effect != "Allow" || !anytrue([for principal in statement.principals : contains(principal.identifiers, "*")])])
    error_message = "policy_statements ${jsonencode([for key, statement in var.policy_statements : key if statement.effect == "Allow" && anytrue([for principal in statement.principals : contains(principal.identifiers, "*")])])} allow a * principal. Allowed: named principals on Allow statements; public access is not supported. A * principal is accepted on Deny statements only."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : length(statement.conditions) == length(distinct([for condition in statement.conditions : "${condition.test} ${condition.variable}"]))])
    error_message = "policy_statements ${jsonencode([for key, statement in var.policy_statements : key if length(statement.conditions) != length(distinct([for condition in statement.conditions : "${condition.test} ${condition.variable}"]))])} repeat a condition test and variable pair. Allowed: each test and variable pair once per statement; list every value in its values."
  }
}

variable "lifecycle_configuration" {
  description = "Lifecycle configuration (named lifecycle_configuration because lifecycle is a reserved Terraform name). create (true) manages the bucket's whole lifecycle configuration. abort_incomplete_multipart_upload_days (7; 0 removes the built-in rule) adds the rule abort-incomplete-multipart-uploads for every object. rules is a map of rule ID to rule; see the README for each field. At most 1000 rules including the built-in one."
  type = object({
    create                                 = optional(bool, true)
    abort_incomplete_multipart_upload_days = optional(number, 7)
    rules = optional(map(object({
      enabled = optional(bool, true)
      filter = optional(object({
        prefix                   = optional(string)
        tags                     = optional(map(string), {})
        object_size_greater_than = optional(number)
        object_size_less_than    = optional(number)
      }), {})
      abort_incomplete_multipart_upload_days = optional(number)
      expiration = optional(object({
        days                         = optional(number)
        date                         = optional(string)
        expired_object_delete_marker = optional(bool)
      }))
      transitions = optional(list(object({
        days          = optional(number)
        date          = optional(string)
        storage_class = string
      })), [])
      noncurrent_version_expiration = optional(object({
        noncurrent_days           = number
        newer_noncurrent_versions = optional(number)
      }))
      noncurrent_version_transitions = optional(list(object({
        noncurrent_days           = number
        newer_noncurrent_versions = optional(number)
        storage_class             = string
      })), [])
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.lifecycle_configuration.abort_incomplete_multipart_upload_days >= 0 && floor(var.lifecycle_configuration.abort_incomplete_multipart_upload_days) == var.lifecycle_configuration.abort_incomplete_multipart_upload_days
    error_message = "lifecycle_configuration.abort_incomplete_multipart_upload_days is ${var.lifecycle_configuration.abort_incomplete_multipart_upload_days}. Allowed: a whole number of days, 1 or more, or 0 to remove the built-in rule."
  }

  validation {
    condition     = !var.lifecycle_configuration.create || length(var.lifecycle_configuration.rules) + (var.lifecycle_configuration.abort_incomplete_multipart_upload_days > 0 ? 1 : 0) >= 1
    error_message = "lifecycle_configuration.create is true but there are no rules (rules is empty and abort_incomplete_multipart_upload_days is 0). Allowed: at least one rule, or create = false."
  }

  validation {
    condition     = var.lifecycle_configuration.create || length(var.lifecycle_configuration.rules) == 0
    error_message = "lifecycle_configuration.rules has ${length(var.lifecycle_configuration.rules)} rules but lifecycle_configuration.create is false. Allowed: rules only when create = true."
  }

  validation {
    condition     = length(var.lifecycle_configuration.rules) + (var.lifecycle_configuration.abort_incomplete_multipart_upload_days > 0 ? 1 : 0) <= 1000
    error_message = "lifecycle_configuration has ${length(var.lifecycle_configuration.rules) + (var.lifecycle_configuration.abort_incomplete_multipart_upload_days > 0 ? 1 : 0)} rules including the built-in one. Allowed: at most 1000 rules per bucket."
  }

  validation {
    condition     = alltrue([for key in keys(var.lifecycle_configuration.rules) : length(key) >= 1 && length(key) <= 255 && key != "abort-incomplete-multipart-uploads"])
    error_message = "lifecycle_configuration.rules keys ${jsonencode([for key in keys(var.lifecycle_configuration.rules) : key if !(length(key) >= 1 && length(key) <= 255 && key != "abort-incomplete-multipart-uploads")])} are invalid. Allowed: 1 to 255 characters, except abort-incomplete-multipart-uploads (reserved for the built-in rule)."
  }

  validation {
    condition = alltrue([for rule in values(var.lifecycle_configuration.rules) : (
      rule.abort_incomplete_multipart_upload_days != null || rule.expiration != null || length(rule.transitions) > 0 ||
      rule.noncurrent_version_expiration != null || length(rule.noncurrent_version_transitions) > 0
    )])
    error_message = "lifecycle_configuration.rules ${jsonencode([for key, rule in var.lifecycle_configuration.rules : key if !(rule.abort_incomplete_multipart_upload_days != null || rule.expiration != null || length(rule.transitions) > 0 || rule.noncurrent_version_expiration != null || length(rule.noncurrent_version_transitions) > 0)])} have no action. Allowed: each rule sets at least one of abort_incomplete_multipart_upload_days, expiration, transitions, noncurrent_version_expiration or noncurrent_version_transitions."
  }

  validation {
    condition = alltrue([for rule in values(var.lifecycle_configuration.rules) : rule.expiration == null || length([
      for set in [try(rule.expiration.days, null) != null, try(rule.expiration.date, null) != null, try(rule.expiration.expired_object_delete_marker, null) == true] : set if set
    ]) == 1])
    error_message = "lifecycle_configuration.rules ${jsonencode([for key, rule in var.lifecycle_configuration.rules : key if rule.expiration != null && length([for set in [try(rule.expiration.days, null) != null, try(rule.expiration.date, null) != null, try(rule.expiration.expired_object_delete_marker, null) == true] : set if set]) != 1])} set an expiration with other than exactly one form. Allowed: exactly one of expiration.days, expiration.date or expiration.expired_object_delete_marker = true."
  }

  validation {
    condition     = alltrue([for rule in values(var.lifecycle_configuration.rules) : alltrue([for transition in rule.transitions : (transition.days == null) != (transition.date == null)])])
    error_message = "lifecycle_configuration.rules ${jsonencode([for key, rule in var.lifecycle_configuration.rules : key if !alltrue([for transition in rule.transitions : (transition.days == null) != (transition.date == null)])])} have a transition without exactly one of days or date. Allowed: each transition sets days or date, not both."
  }

  validation {
    condition = alltrue([for rule in values(var.lifecycle_configuration.rules) : alltrue([
      for storage_class in concat([for transition in rule.transitions : transition.storage_class], [for transition in rule.noncurrent_version_transitions : transition.storage_class]) :
      contains(["STANDARD_IA", "ONEZONE_IA", "INTELLIGENT_TIERING", "GLACIER_IR", "GLACIER", "DEEP_ARCHIVE"], storage_class)
    ])])
    error_message = "lifecycle_configuration.rules use invalid transition storage classes: ${jsonencode({ for key, rule in var.lifecycle_configuration.rules : key => [for storage_class in concat([for transition in rule.transitions : transition.storage_class], [for transition in rule.noncurrent_version_transitions : transition.storage_class]) : storage_class if !contains(["STANDARD_IA", "ONEZONE_IA", "INTELLIGENT_TIERING", "GLACIER_IR", "GLACIER", "DEEP_ARCHIVE"], storage_class)] if length([for storage_class in concat([for transition in rule.transitions : transition.storage_class], [for transition in rule.noncurrent_version_transitions : transition.storage_class]) : storage_class if !contains(["STANDARD_IA", "ONEZONE_IA", "INTELLIGENT_TIERING", "GLACIER_IR", "GLACIER", "DEEP_ARCHIVE"], storage_class)]) > 0 })}. Allowed: STANDARD_IA, ONEZONE_IA, INTELLIGENT_TIERING, GLACIER_IR, GLACIER, DEEP_ARCHIVE."
  }

  validation {
    condition = alltrue([for rule in values(var.lifecycle_configuration.rules) : alltrue([
      for versions in concat(
        [try(rule.noncurrent_version_expiration.newer_noncurrent_versions, null)],
        [for transition in rule.noncurrent_version_transitions : transition.newer_noncurrent_versions],
      ) : versions == null ? true : versions >= 1 && versions <= 100 && floor(versions) == versions
    ])])
    error_message = "lifecycle_configuration.rules ${jsonencode([for key, rule in var.lifecycle_configuration.rules : key if !alltrue([for versions in concat([try(rule.noncurrent_version_expiration.newer_noncurrent_versions, null)], [for transition in rule.noncurrent_version_transitions : transition.newer_noncurrent_versions]) : versions == null ? true : versions >= 1 && versions <= 100 && floor(versions) == versions])])} set newer_noncurrent_versions out of range. Allowed: null or a whole number from 1 to 100."
  }

  validation {
    condition = alltrue([for rule in values(var.lifecycle_configuration.rules) : alltrue(concat(
      [rule.abort_incomplete_multipart_upload_days == null ? true : rule.abort_incomplete_multipart_upload_days >= 1 && floor(rule.abort_incomplete_multipart_upload_days) == rule.abort_incomplete_multipart_upload_days],
      [try(rule.expiration.days, null) == null ? true : rule.expiration.days >= 1 && floor(rule.expiration.days) == rule.expiration.days],
      [for transition in rule.transitions : transition.days == null ? true : transition.days >= 0 && floor(transition.days) == transition.days],
      [try(rule.noncurrent_version_expiration.noncurrent_days, null) == null ? true : rule.noncurrent_version_expiration.noncurrent_days >= 1 && floor(rule.noncurrent_version_expiration.noncurrent_days) == rule.noncurrent_version_expiration.noncurrent_days],
      [for transition in rule.noncurrent_version_transitions : transition.noncurrent_days >= 1 && floor(transition.noncurrent_days) == transition.noncurrent_days],
    ))])
    error_message = "lifecycle_configuration.rules ${jsonencode([for key, rule in var.lifecycle_configuration.rules : key if !alltrue(concat([rule.abort_incomplete_multipart_upload_days == null ? true : rule.abort_incomplete_multipart_upload_days >= 1 && floor(rule.abort_incomplete_multipart_upload_days) == rule.abort_incomplete_multipart_upload_days], [try(rule.expiration.days, null) == null ? true : rule.expiration.days >= 1 && floor(rule.expiration.days) == rule.expiration.days], [for transition in rule.transitions : transition.days == null ? true : transition.days >= 0 && floor(transition.days) == transition.days], [try(rule.noncurrent_version_expiration.noncurrent_days, null) == null ? true : rule.noncurrent_version_expiration.noncurrent_days >= 1 && floor(rule.noncurrent_version_expiration.noncurrent_days) == rule.noncurrent_version_expiration.noncurrent_days], [for transition in rule.noncurrent_version_transitions : transition.noncurrent_days >= 1 && floor(transition.noncurrent_days) == transition.noncurrent_days]))])} have invalid day counts. Allowed: whole numbers; abort_incomplete_multipart_upload_days, expiration.days and noncurrent_days at least 1; transition days at least 0."
  }

  validation {
    condition = alltrue([for rule in values(var.lifecycle_configuration.rules) : alltrue([
      for date in concat([try(rule.expiration.date, null)], [for transition in rule.transitions : transition.date]) : date == null ? true : can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}T00:00:00Z$", date))
    ])])
    error_message = "lifecycle_configuration.rules ${jsonencode([for key, rule in var.lifecycle_configuration.rules : key if !alltrue([for date in concat([try(rule.expiration.date, null)], [for transition in rule.transitions : transition.date]) : date == null ? true : can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}T00:00:00Z$", date))])])} have an invalid date. Allowed: midnight UTC in RFC 3339 form, for example 2027-01-01T00:00:00Z."
  }

  validation {
    condition     = alltrue([for rule in values(var.lifecycle_configuration.rules) : length(rule.filter.tags) == 0 || (rule.abort_incomplete_multipart_upload_days == null && try(rule.expiration.expired_object_delete_marker, null) != true)])
    error_message = "lifecycle_configuration.rules ${jsonencode([for key, rule in var.lifecycle_configuration.rules : key if length(rule.filter.tags) > 0 && (rule.abort_incomplete_multipart_upload_days != null || try(rule.expiration.expired_object_delete_marker, null) == true)])} combine a tag filter with abort_incomplete_multipart_upload_days or expired_object_delete_marker. Allowed: no tag filter on rules with either action (S3 rejects the combination)."
  }

  validation {
    condition = alltrue([for rule in values(var.lifecycle_configuration.rules) : alltrue([
      for size in [rule.filter.object_size_greater_than, rule.filter.object_size_less_than] : size == null ? true : size >= 0 && floor(size) == size
      ]) && (rule.filter.object_size_greater_than == null || rule.filter.object_size_less_than == null ? true : rule.filter.object_size_greater_than < rule.filter.object_size_less_than)
    ])
    error_message = "lifecycle_configuration.rules ${jsonencode([for key, rule in var.lifecycle_configuration.rules : key if !(alltrue([for size in [rule.filter.object_size_greater_than, rule.filter.object_size_less_than] : size == null ? true : size >= 0 && floor(size) == size]) && (rule.filter.object_size_greater_than == null || rule.filter.object_size_less_than == null ? true : rule.filter.object_size_greater_than < rule.filter.object_size_less_than))])} have invalid object size filters. Allowed: whole numbers of bytes, 0 or more, with object_size_greater_than below object_size_less_than when both are set."
  }
}

variable "logging" {
  description = "Server access logging. create (false) turns it on; s3 is then required. s3.target_bucket is the name of a bucket you own in the same Region that uses SSE-S3 (S3 cannot deliver server access logs to an SSE-KMS bucket) and whose policy lets logging.s3.amazonaws.com write (see the README). s3.target_prefix defaults to <bucket name>/; s3.key_format is partitioned (default) or simple; s3.partition_date_source is EventTime (default) or DeliveryTime. S3 is the only destination today; the object is shaped so other destinations can be added beside s3."
  type = object({
    create = optional(bool, false)
    s3 = optional(object({
      target_bucket         = string
      target_prefix         = optional(string)
      key_format            = optional(string, "partitioned")
      partition_date_source = optional(string, "EventTime")
    }))
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.logging.create || var.logging.s3 != null
    error_message = "logging.create is true but logging.s3 is null. Allowed: set logging.s3.target_bucket to the name of an SSE-S3 log bucket when create = true."
  }

  validation {
    condition     = var.logging.s3 == null || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", try(var.logging.s3.target_bucket, "")))
    error_message = "logging.s3.target_bucket is \"${try(var.logging.s3.target_bucket, "null")}\". Allowed: an S3 bucket name (3 to 63 lowercase letters, digits, periods and hyphens), not an ARN."
  }

  validation {
    condition     = var.logging.s3 == null || contains(["partitioned", "simple"], try(var.logging.s3.key_format, ""))
    error_message = "logging.s3.key_format is \"${try(var.logging.s3.key_format, "null")}\". Allowed: partitioned or simple."
  }

  validation {
    condition     = var.logging.s3 == null || contains(["EventTime", "DeliveryTime"], try(var.logging.s3.partition_date_source, ""))
    error_message = "logging.s3.partition_date_source is \"${try(var.logging.s3.partition_date_source, "null")}\". Allowed: EventTime or DeliveryTime."
  }
}

variable "replication" {
  description = "Replication (S3 CRR or SRR). create (false) adds the replication configuration and a role created through security/iam/role. rules is a map of rule ID to rule: destination_bucket_arn, replica_kms_key_arn (key ARN in the destination Region, required), priority (unique), enabled (true), filter ({prefix, tags}), delete_marker_replication (false; not allowed with filter.tags), storage_class (null keeps the source class), destination_account_id (null; set it for a destination in another account to make that account own the replicas), metrics_enabled (true; feeds the replication_failed_<rule> alarm) and replication_time_enabled (false; S3 RTC, needs metrics). Rule IDs are lowercase letters, digits and underscores, at most 45 characters. Needs versioning.status = Enabled."
  type = object({
    create = optional(bool, false)
    rules = optional(map(object({
      destination_bucket_arn = string
      replica_kms_key_arn    = string
      priority               = number
      enabled                = optional(bool, true)
      filter = optional(object({
        prefix = optional(string)
        tags   = optional(map(string), {})
      }), {})
      delete_marker_replication = optional(bool, false)
      storage_class             = optional(string)
      destination_account_id    = optional(string)
      metrics_enabled           = optional(bool, true)
      replication_time_enabled  = optional(bool, false)
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.replication.create || (length(var.replication.rules) >= 1 && length(var.replication.rules) <= 1000)
    error_message = "replication.create is true and replication.rules has ${length(var.replication.rules)} rules. Allowed: 1 to 1000 rules when create = true."
  }

  validation {
    condition     = var.replication.create || length(var.replication.rules) == 0
    error_message = "replication.rules has ${length(var.replication.rules)} rules but replication.create is false. Allowed: rules only when create = true."
  }

  validation {
    condition     = !var.replication.create || var.versioning.status == "Enabled"
    error_message = "replication.create is true but versioning.status is \"${var.versioning.status}\". Allowed: versioning.status = Enabled with replication (S3 requires versioning on the source and destination)."
  }

  validation {
    condition     = alltrue([for key in keys(var.replication.rules) : can(regex("^[a-z][a-z0-9_]{0,44}$", key))])
    error_message = "replication.rules keys ${jsonencode([for key in keys(var.replication.rules) : key if !can(regex("^[a-z][a-z0-9_]{0,44}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,44}$ (the key is the rule ID and part of the alarm key replication_failed_<rule>)."
  }

  validation {
    condition     = alltrue([for rule in values(var.replication.rules) : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", rule.destination_bucket_arn))])
    error_message = "replication.rules with an invalid destination_bucket_arn: ${jsonencode({ for key, rule in var.replication.rules : key => rule.destination_bucket_arn if !can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", rule.destination_bucket_arn)) })}. Allowed: an S3 bucket ARN matching ^arn:aws[a-z-]*:s3:::<bucket>$."
  }

  validation {
    condition     = alltrue([for rule in values(var.replication.rules) : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", rule.replica_kms_key_arn))])
    error_message = "replication.rules with an invalid replica_kms_key_arn: ${jsonencode({ for key, rule in var.replication.rules : key => rule.replica_kms_key_arn if !can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", rule.replica_kms_key_arn)) })}. Allowed: a KMS key ARN (not a key ID or alias) in the destination Region; the Region in the ARN scopes the role's kms:ViaService condition."
  }

  validation {
    condition     = length(distinct([for rule in values(var.replication.rules) : rule.priority])) == length(var.replication.rules) && alltrue([for rule in values(var.replication.rules) : rule.priority >= 0 && floor(rule.priority) == rule.priority])
    error_message = "replication.rules priorities ${jsonencode({ for key, rule in var.replication.rules : key => rule.priority })} are invalid. Allowed: unique whole numbers, 0 or more."
  }

  validation {
    condition     = alltrue([for rule in values(var.replication.rules) : rule.storage_class == null || contains(["STANDARD", "STANDARD_IA", "ONEZONE_IA", "INTELLIGENT_TIERING", "GLACIER_IR", "GLACIER", "DEEP_ARCHIVE"], coalesce(rule.storage_class, "null"))])
    error_message = "replication.rules with an invalid storage_class: ${jsonencode({ for key, rule in var.replication.rules : key => rule.storage_class if rule.storage_class != null && !contains(["STANDARD", "STANDARD_IA", "ONEZONE_IA", "INTELLIGENT_TIERING", "GLACIER_IR", "GLACIER", "DEEP_ARCHIVE"], coalesce(rule.storage_class, "null")) })}. Allowed: null (keep the source class), STANDARD, STANDARD_IA, ONEZONE_IA, INTELLIGENT_TIERING, GLACIER_IR, GLACIER or DEEP_ARCHIVE."
  }

  validation {
    condition     = alltrue([for rule in values(var.replication.rules) : rule.destination_account_id == null || can(regex("^[0-9]{12}$", coalesce(rule.destination_account_id, "null")))])
    error_message = "replication.rules with an invalid destination_account_id: ${jsonencode({ for key, rule in var.replication.rules : key => rule.destination_account_id if rule.destination_account_id != null && !can(regex("^[0-9]{12}$", coalesce(rule.destination_account_id, "null"))) })}. Allowed: null or a 12-digit AWS account ID."
  }

  validation {
    condition     = alltrue([for rule in values(var.replication.rules) : !rule.replication_time_enabled || rule.metrics_enabled])
    error_message = "replication.rules ${jsonencode([for key, rule in var.replication.rules : key if rule.replication_time_enabled && !rule.metrics_enabled])} enable replication_time_enabled with metrics_enabled = false. Allowed: S3 Replication Time Control only with replication metrics on."
  }

  # S3 does not support delete marker replication on tag-based rules (PutBucketReplication rejects it).
  validation {
    condition     = alltrue([for rule in values(var.replication.rules) : !rule.delete_marker_replication || length(rule.filter.tags) == 0])
    error_message = "replication.rules ${jsonencode([for key, rule in var.replication.rules : key if rule.delete_marker_replication && length(rule.filter.tags) > 0])} set delete_marker_replication = true with a tag filter. Allowed: delete_marker_replication only on rules without filter.tags (S3 does not replicate delete markers for tag-based rules)."
  }
}

variable "notifications" {
  description = "Event notifications. create (false) manages the bucket's whole notification configuration. eventbridge (false) sends every event to EventBridge (the route for FIFO targets and many subscribers). queues, topics and lambda_functions map an ID to {arn, events, filter_prefix, filter_suffix}. Queues and topics must be standard (not FIFO), in the bucket's Region, with a policy that lets s3.amazonaws.com send (integration/sqs producers, integration/sns publishers). Lambda functions must be in the bucket's account and Region; the module adds their invoke permission. IDs are unique across the three maps."
  type = object({
    create      = optional(bool, false)
    eventbridge = optional(bool, false)
    queues = optional(map(object({
      arn           = string
      events        = list(string)
      filter_prefix = optional(string)
      filter_suffix = optional(string)
    })), {})
    topics = optional(map(object({
      arn           = string
      events        = list(string)
      filter_prefix = optional(string)
      filter_suffix = optional(string)
    })), {})
    lambda_functions = optional(map(object({
      arn           = string
      events        = list(string)
      filter_prefix = optional(string)
      filter_suffix = optional(string)
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.notifications.create || (!var.notifications.eventbridge && length(var.notifications.queues) + length(var.notifications.topics) + length(var.notifications.lambda_functions) == 0)
    error_message = "notifications sets eventbridge or destinations but notifications.create is false. Allowed: eventbridge, queues, topics and lambda_functions only when create = true."
  }

  validation {
    condition     = alltrue([for key in concat(keys(var.notifications.queues), keys(var.notifications.topics), keys(var.notifications.lambda_functions)) : can(regex("^[A-Za-z0-9_-]{1,64}$", key))]) && length(distinct(concat(keys(var.notifications.queues), keys(var.notifications.topics), keys(var.notifications.lambda_functions)))) == length(concat(keys(var.notifications.queues), keys(var.notifications.topics), keys(var.notifications.lambda_functions)))
    error_message = "notifications IDs ${jsonencode(concat(keys(var.notifications.queues), keys(var.notifications.topics), keys(var.notifications.lambda_functions)))} are invalid or repeated. Allowed: ^[A-Za-z0-9_-]{1,64}$, unique across queues, topics and lambda_functions."
  }

  validation {
    condition     = alltrue([for queue in values(var.notifications.queues) : can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}(\\.fifo)?$", queue.arn))])
    error_message = "notifications.queues with an invalid arn: ${jsonencode({ for key, queue in var.notifications.queues : key => queue.arn if !can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}(\\.fifo)?$", queue.arn)) })}. Allowed: an SQS queue ARN matching ^arn:aws[a-z-]*:sqs:<region>:<account>:<queue>$."
  }

  validation {
    condition     = alltrue([for topic in values(var.notifications.topics) : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", topic.arn))])
    error_message = "notifications.topics with an invalid arn: ${jsonencode({ for key, topic in var.notifications.topics : key => topic.arn if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", topic.arn)) })}. Allowed: an SNS topic ARN matching ^arn:aws[a-z-]*:sns:<region>:<account>:<topic>$."
  }

  validation {
    condition     = !anytrue([for target in concat(values(var.notifications.queues), values(var.notifications.topics)) : endswith(target.arn, ".fifo")])
    error_message = "notifications targets ${jsonencode(concat([for key, queue in var.notifications.queues : key if endswith(queue.arn, ".fifo")], [for key, topic in var.notifications.topics : key if endswith(topic.arn, ".fifo")]))} are FIFO queues or topics. Allowed: standard queues and topics only; S3 cannot send to FIFO. Use eventbridge = true to reach a FIFO target."
  }

  validation {
    condition     = alltrue([for function in values(var.notifications.lambda_functions) : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9$_-]{1,128})?$", function.arn))])
    error_message = "notifications.lambda_functions with an invalid arn: ${jsonencode({ for key, function in var.notifications.lambda_functions : key => function.arn if !can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9$_-]{1,128})?$", function.arn)) })}. Allowed: a Lambda function ARN, optionally with a version or alias qualifier."
  }

  validation {
    condition = alltrue([
      for target in concat(values(var.notifications.queues), values(var.notifications.topics), values(var.notifications.lambda_functions)) :
      length(target.events) >= 1 && alltrue([for event in target.events : contains(local.notification_event_types, event)])
    ])
    error_message = "notifications with invalid events: ${jsonencode(merge(
      { for key, target in var.notifications.queues : key => [for event in target.events : event if !contains(local.notification_event_types, event)] if length(target.events) == 0 || !alltrue([for event in target.events : contains(local.notification_event_types, event)]) },
      { for key, target in var.notifications.topics : key => [for event in target.events : event if !contains(local.notification_event_types, event)] if length(target.events) == 0 || !alltrue([for event in target.events : contains(local.notification_event_types, event)]) },
      { for key, target in var.notifications.lambda_functions : key => [for event in target.events : event if !contains(local.notification_event_types, event)] if length(target.events) == 0 || !alltrue([for event in target.events : contains(local.notification_event_types, event)]) },
    ))}. Allowed: at least one event per target from the S3 event types listed in the README (for example s3:ObjectCreated:*)."
  }

  validation {
    condition = !anytrue([
      for target in concat(values(var.notifications.queues), values(var.notifications.topics), values(var.notifications.lambda_functions)) :
      strcontains(coalesce(target.filter_prefix, "-"), "*") || strcontains(coalesce(target.filter_suffix, "-"), "*")
    ])
    error_message = "notifications filters contain a * wildcard. Allowed: literal prefixes and suffixes only; S3 does not support wildcards in notification filters."
  }

  # S3 rejects two destinations whose event types overlap and whose prefixes and suffixes both
  # overlap. This check is conservative: an empty filter overlaps every filter.
  validation {
    condition = alltrue([
      for entries in [flatten([
        for type, targets in {
          queues           = var.notifications.queues
          topics           = var.notifications.topics
          lambda_functions = var.notifications.lambda_functions
          } : [
          for key, target in targets : {
            id     = "${type}.${key}"
            events = target.events
            prefix = target.filter_prefix == null ? "" : target.filter_prefix
            suffix = target.filter_suffix == null ? "" : target.filter_suffix
          }
        ]
      ])] :
      alltrue(flatten([
        for i, a in entries : [
          for j, b in entries : !(
            i < j &&
            anytrue(flatten([for ea in a.events : [for eb in b.events : ea == eb || (endswith(ea, ":*") && startswith(eb, trimsuffix(ea, "*"))) || (endswith(eb, ":*") && startswith(ea, trimsuffix(eb, "*")))]])) &&
            (startswith(a.prefix, b.prefix) || startswith(b.prefix, a.prefix)) &&
            (endswith(a.suffix, b.suffix) || endswith(b.suffix, a.suffix))
          )
        ]
      ]))
    ])
    error_message = "notifications have overlapping destinations: ${jsonencode([
      for entries in [flatten([
        for type, targets in {
          queues           = var.notifications.queues
          topics           = var.notifications.topics
          lambda_functions = var.notifications.lambda_functions
          } : [
          for key, target in targets : {
            id     = "${type}.${key}"
            events = target.events
            prefix = target.filter_prefix == null ? "" : target.filter_prefix
            suffix = target.filter_suffix == null ? "" : target.filter_suffix
          }
        ]
      ])] :
      flatten([
        for i, a in entries : [
          for j, b in entries : "${a.id} and ${b.id}" if(
            i < j &&
            anytrue(flatten([for ea in a.events : [for eb in b.events : ea == eb || (endswith(ea, ":*") && startswith(eb, trimsuffix(ea, "*"))) || (endswith(eb, ":*") && startswith(ea, trimsuffix(eb, "*")))]])) &&
            (startswith(a.prefix, b.prefix) || startswith(b.prefix, a.prefix)) &&
            (endswith(a.suffix, b.suffix) || endswith(b.suffix, a.suffix))
          )
        ]
      ])
    ][0])}. Allowed: destinations that share an event type must have prefixes or suffixes that do not overlap (S3 rejects overlapping filters). Use eventbridge = true to fan out one event to many targets."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. Keys: bucket_5xx_error_rate and bucket_4xx_error_rate (need an S3 request-metrics configuration, which the module creates while either key is active and which is billed as CloudWatch custom metrics) and replication_failed_<rule> for each replication rule with metrics_enabled. Thresholds: error rates are fractions of requests (0 to 1); replication_failed_<rule> is a count of failed operations per 5 minutes."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", coalesce(var.alarms.sns_topic_arn, "null")))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN matching ^arn:aws[a-z-]*:sns:<region>:<12-digit account>:<topic>(.fifo)?$."
  }

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(concat(["bucket_5xx_error_rate", "bucket_4xx_error_rate"], [for rule in keys(var.replication.rules) : "replication_failed_${rule}"]), key)])
    error_message = "alarms.disabled has unknown keys ${jsonencode([for key in var.alarms.disabled : key if !contains(concat(["bucket_5xx_error_rate", "bucket_4xx_error_rate"], [for rule in keys(var.replication.rules) : "replication_failed_${rule}"]), key)])}. Allowed: ${jsonencode(concat(["bucket_5xx_error_rate", "bucket_4xx_error_rate"], [for rule in keys(var.replication.rules) : "replication_failed_${rule}"]))}."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(concat(["bucket_5xx_error_rate", "bucket_4xx_error_rate"], [for rule in keys(var.replication.rules) : "replication_failed_${rule}"]), key)])
    error_message = "alarms.thresholds has unknown keys ${jsonencode([for key in keys(var.alarms.thresholds) : key if !contains(concat(["bucket_5xx_error_rate", "bucket_4xx_error_rate"], [for rule in keys(var.replication.rules) : "replication_failed_${rule}"]), key)])}. Allowed: ${jsonencode(concat(["bucket_5xx_error_rate", "bucket_4xx_error_rate"], [for rule in keys(var.replication.rules) : "replication_failed_${rule}"]))}."
  }

  validation {
    condition     = length(setintersection(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), [for key, rule in var.replication.rules : "replication_failed_${key}" if !rule.metrics_enabled])) == 0
    error_message = "alarms.disabled or alarms.thresholds set ${jsonencode(setintersection(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), [for key, rule in var.replication.rules : "replication_failed_${key}" if !rule.metrics_enabled]))} for replication rules with metrics_enabled = false, so the alarm has no OperationsFailedReplication metric. Allowed: replication_failed_<rule> only for rules with metrics_enabled = true."
  }

  validation {
    condition     = alltrue([for key, threshold in var.alarms.thresholds : threshold > 0 && (startswith(key, "replication_failed_") || threshold <= 1)])
    error_message = "alarms.thresholds ${jsonencode({ for key, threshold in var.alarms.thresholds : key => threshold if !(threshold > 0 && (startswith(key, "replication_failed_") || threshold <= 1)) })} are out of range. Allowed: greater than 0; the bucket_*_error_rate keys at most 1 (a fraction of requests)."
  }
}
