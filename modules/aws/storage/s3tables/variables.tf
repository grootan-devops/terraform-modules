variable "application" {
  description = "Application name. First part of the table bucket name <application>-<environment>-<name> and the Application tag. Lowercase letters, digits and hyphens; starts and ends with a letter or digit."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.application))
    error_message = "application is \"${var.application}\". Allowed: lowercase letters, digits and hyphens, starting and ending with a letter or digit (table bucket name characters)."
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
  description = "Table bucket name part. The table bucket is named <application>-<environment>-<name>. Lowercase letters, digits and hyphens. The rendered name is validated, not truncated: 3 to 63 characters, no reserved prefix (xn--, sthree-, amzn-s3-demo-, aws) and no reserved suffix (-s3alias, --ol-s3, --x-s3, --table-s3). Changing it replaces the bucket and deletes its tables."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.name))
    error_message = "name is \"${var.name}\". Allowed: lowercase letters, digits and hyphens, starting and ending with a letter or digit (table bucket name characters)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 63
    error_message = "The rendered table bucket name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 63. Shorten application or name."
  }

  validation {
    condition     = !anytrue([for prefix in ["xn--", "sthree-", "amzn-s3-demo-", "aws"] : startswith("${var.application}-${var.environment}-${var.name}", prefix)])
    error_message = "The rendered table bucket name \"${var.application}-${var.environment}-${var.name}\" starts with a reserved prefix. Not allowed: xn--, sthree-, amzn-s3-demo-, aws. Change application."
  }

  validation {
    condition     = !anytrue([for suffix in ["-s3alias", "--ol-s3", "--x-s3", "--table-s3"] : endswith("${var.application}-${var.environment}-${var.name}", suffix)])
    error_message = "The rendered table bucket name \"${var.application}-${var.environment}-${var.name}\" ends with a reserved suffix. Not allowed: -s3alias, --ol-s3, --x-s3, --table-s3. Change name."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the table bucket and passed to the alarm child. At most 46; keys must not start with aws:. Provider default_tags count against the same 50-tag AWS limit. Namespaces have no tags."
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
  description = "ARN of the customer managed KMS key that is the table bucket's default encryption key (SSE-KMS). Required. S3 Tables takes a key ARN only, so key IDs and aliases are rejected. Create the key with security/kms at the root of your stack and pass its arn. The key must be in the same account and Region as the table bucket. A key change applies only to tables created afterwards."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key id>). Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "table_bucket" {
  description = "Table bucket settings. force_destroy (default false) deletes every namespace and table when the bucket is destroyed; it takes effect only after an apply that sets it. maintenance.unreferenced_file_removal: status (enabled or disabled, default enabled), unreferenced_days (default 3) and non_current_days (default 10), whole numbers of at least 1."
  type = object({
    force_destroy = optional(bool, false)
    maintenance = optional(object({
      unreferenced_file_removal = optional(object({
        status            = optional(string, "enabled")
        unreferenced_days = optional(number, 3)
        non_current_days  = optional(number, 10)
      }), {})
    }), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["enabled", "disabled"], var.table_bucket.maintenance.unreferenced_file_removal.status)
    error_message = "table_bucket.maintenance.unreferenced_file_removal.status is \"${var.table_bucket.maintenance.unreferenced_file_removal.status}\". Allowed: enabled or disabled."
  }

  validation {
    condition     = var.table_bucket.maintenance.unreferenced_file_removal.unreferenced_days >= 1 && floor(var.table_bucket.maintenance.unreferenced_file_removal.unreferenced_days) == var.table_bucket.maintenance.unreferenced_file_removal.unreferenced_days
    error_message = "table_bucket.maintenance.unreferenced_file_removal.unreferenced_days is ${var.table_bucket.maintenance.unreferenced_file_removal.unreferenced_days}. Allowed: a whole number of at least 1."
  }

  validation {
    condition     = var.table_bucket.maintenance.unreferenced_file_removal.non_current_days >= 1 && floor(var.table_bucket.maintenance.unreferenced_file_removal.non_current_days) == var.table_bucket.maintenance.unreferenced_file_removal.non_current_days
    error_message = "table_bucket.maintenance.unreferenced_file_removal.non_current_days is ${var.table_bucket.maintenance.unreferenced_file_removal.non_current_days}. Allowed: a whole number of at least 1."
  }
}

variable "namespaces" {
  description = "Namespaces to create in the table bucket, used exactly as given (not rendered). Each is 1 to 255 lowercase letters, digits and underscores, starts and ends with a letter or digit, and must not start with aws. Hyphens are not allowed."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for namespace in var.namespaces : can(regex("^[a-z0-9]([a-z0-9_]{0,253}[a-z0-9])?$", namespace))])
    error_message = "namespaces ${jsonencode([for namespace in var.namespaces : namespace if !can(regex("^[a-z0-9]([a-z0-9_]{0,253}[a-z0-9])?$", namespace))])} are invalid. Allowed: 1 to 255 lowercase letters, digits and underscores, starting and ending with a letter or digit (no hyphens or periods)."
  }

  validation {
    condition     = !anytrue([for namespace in var.namespaces : startswith(namespace, "aws")])
    error_message = "namespaces ${jsonencode([for namespace in var.namespaces : namespace if startswith(namespace, "aws")])} start with the reserved prefix aws. Allowed: names that do not start with aws."
  }
}

variable "bucket_policy" {
  description = "Table bucket policy, off by default. create = true writes an authoritative policy from readers and writers (maps of key to IAM role ARN) and statements (extra statements keyed by Sid: effect Allow or Deny, default Allow; actions, s3tables: actions only, no * or s3tables:*; principals, list of {type AWS or Service, identifiers}, no *; resources, a set of bucket and tables, default [tables]; conditions, list of {test, variable, values}). Keys Readers and Writers are reserved."
  type = object({
    create  = optional(bool, false)
    readers = optional(map(string), {})
    writers = optional(map(string), {})
    statements = optional(map(object({
      effect  = optional(string, "Allow")
      actions = list(string)
      principals = list(object({
        type        = string
        identifiers = list(string)
      }))
      resources = optional(set(string), ["tables"])
      conditions = optional(list(object({
        test     = string
        variable = string
        values   = list(string)
      })), [])
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.bucket_policy.create || (length(var.bucket_policy.readers) == 0 && length(var.bucket_policy.writers) == 0 && length(var.bucket_policy.statements) == 0)
    error_message = "bucket_policy.create is false but readers (${length(var.bucket_policy.readers)}), writers (${length(var.bucket_policy.writers)}) or statements (${length(var.bucket_policy.statements)}) are set. Allowed: set create = true to write the policy, or leave all three empty."
  }

  validation {
    condition     = !var.bucket_policy.create || length(var.bucket_policy.readers) + length(var.bucket_policy.writers) + length(var.bucket_policy.statements) > 0
    error_message = "bucket_policy.create is true but readers, writers and statements are all empty. Allowed: at least one reader, writer or statement, or create = false."
  }

  validation {
    condition     = alltrue([for arn in concat(values(var.bucket_policy.readers), values(var.bucket_policy.writers)) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])
    error_message = "bucket_policy readers or writers ${jsonencode(merge({ for key, arn in var.bucket_policy.readers : "readers.${key}" => arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn)) }, { for key, arn in var.bucket_policy.writers : "writers.${key}" => arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn)) }))} are not IAM role ARNs. Allowed: ^arn:aws[a-z-]*:iam::<12-digit account>:role/<path and name>$."
  }

  validation {
    condition     = alltrue([for key in keys(var.bucket_policy.statements) : can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key)) && !contains(["Readers", "Writers"], key)])
    error_message = "bucket_policy.statements keys ${jsonencode([for key in keys(var.bucket_policy.statements) : key if !can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key)) || contains(["Readers", "Writers"], key)])} are invalid. Allowed: ^[A-Za-z][A-Za-z0-9]{0,63}$ (the key is the statement Sid), except the reserved Readers and Writers."
  }

  validation {
    condition     = alltrue([for statement in values(var.bucket_policy.statements) : contains(["Allow", "Deny"], statement.effect)])
    error_message = "bucket_policy.statements with an invalid effect: ${jsonencode({ for key, statement in var.bucket_policy.statements : key => statement.effect if !contains(["Allow", "Deny"], statement.effect) })}. Allowed: Allow or Deny."
  }

  validation {
    condition     = alltrue([for statement in values(var.bucket_policy.statements) : length(statement.actions) >= 1 && alltrue([for action in statement.actions : can(regex("^s3tables:[A-Za-z*]+$", action)) && lower(action) != "s3tables:*"])])
    error_message = "bucket_policy.statements ${jsonencode([for key, statement in var.bucket_policy.statements : key if !(length(statement.actions) >= 1 && alltrue([for action in statement.actions : can(regex("^s3tables:[A-Za-z*]+$", action)) && lower(action) != "s3tables:*"]))])} have no actions, a non-s3tables action, or a * or s3tables:* action. Allowed: at least one named s3tables: action."
  }

  validation {
    condition     = alltrue([for statement in values(var.bucket_policy.statements) : length(statement.principals) >= 1 && alltrue([for principal in statement.principals : contains(["AWS", "Service"], principal.type) && length(principal.identifiers) >= 1 && !contains(principal.identifiers, "*")])])
    error_message = "bucket_policy.statements ${jsonencode([for key, statement in var.bucket_policy.statements : key if !(length(statement.principals) >= 1 && alltrue([for principal in statement.principals : contains(["AWS", "Service"], principal.type) && length(principal.identifiers) >= 1 && !contains(principal.identifiers, "*")]))])} have no principals, a principal type other than AWS or Service, an empty identifier list, or a * principal. Allowed: named AWS or Service principals; S3 Tables does not support public access."
  }

  validation {
    condition     = alltrue([for statement in values(var.bucket_policy.statements) : length(statement.resources) >= 1 && alltrue([for resource in statement.resources : contains(["bucket", "tables"], resource)])])
    error_message = "bucket_policy.statements with invalid resources: ${jsonencode({ for key, statement in var.bucket_policy.statements : key => statement.resources if !(length(statement.resources) >= 1 && alltrue([for resource in statement.resources : contains(["bucket", "tables"], resource)])) })}. Allowed: a non-empty set of bucket (the table bucket ARN) and tables (<bucket ARN>/table/*)."
  }

  validation {
    condition     = alltrue([for statement in values(var.bucket_policy.statements) : length(statement.conditions) == length(distinct([for condition in statement.conditions : "${condition.test} ${condition.variable}"]))])
    error_message = "bucket_policy.statements ${jsonencode([for key, statement in var.bucket_policy.statements : key if length(statement.conditions) != length(distinct([for condition in statement.conditions : "${condition.test} ${condition.variable}"]))])} repeat a condition test and variable pair. Allowed: each pair once per statement; list every value in its values."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. The only key is putrows_commit_blocked (default threshold 1)."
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
    condition     = alltrue([for key in var.alarms.disabled : contains(["putrows_commit_blocked"], key)])
    error_message = "alarms.disabled has unknown keys ${jsonencode([for key in var.alarms.disabled : key if !contains(["putrows_commit_blocked"], key)])}. Allowed: putrows_commit_blocked."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(["putrows_commit_blocked"], key)])
    error_message = "alarms.thresholds has unknown keys ${jsonencode([for key in keys(var.alarms.thresholds) : key if !contains(["putrows_commit_blocked"], key)])}. Allowed: putrows_commit_blocked."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : threshold > 0])
    error_message = "alarms.thresholds ${jsonencode({ for key, threshold in var.alarms.thresholds : key => threshold if threshold <= 0 })} are not positive. Allowed: a threshold greater than 0."
  }
}
