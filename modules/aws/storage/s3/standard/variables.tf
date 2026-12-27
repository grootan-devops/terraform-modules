variable "application" {
  description = "First part of the bucket name. Lowercase letters, digits and -. An existing bucket keeps its name after a change."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.application))
    error_message = "application must have only lowercase letters, digits and -, and no - at the start or end. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. Changes no default. An existing bucket keeps its name after a change."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the bucket name <application>-<environment>-<name>. Lowercase letters, digits and -. An existing bucket keeps its name after a change."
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
  description = "Own name in place of <application>-<environment>-<name>, for services that want a fixed start such as aws-waf-logs-. With bucket_namespace account-regional the account and Region still follow; with global this is the whole name. An existing bucket keeps its name after a change."
  type        = string
  default     = null

  validation {
    condition     = var.bucket_name == null || can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.bucket_name))
    error_message = "bucket_name must have only lowercase letters, digits and -, and no - at the start or end. S3 allows a period too, but HTTPS then fails. Got \"${coalesce(var.bucket_name, "null")}\"."
  }

  validation {
    condition     = var.bucket_name == null || !can(regex("^(xn--|sthree-|amzn-s3-demo-)|(-s3alias|--ol-s3|--x-s3|--table-s3|-an)$", var.bucket_name))
    error_message = "bucket_name must not start with xn--, sthree- or amzn-s3-demo-, and not end with -s3alias, --ol-s3, --x-s3, --table-s3 or -an, which AWS reserves. Got \"${coalesce(var.bucket_name, "null")}\"."
  }
}

variable "bucket_namespace" {
  description = "account-regional: the name ends in -<account>-<region>-an, and no other account can ever take it. global: the name has no suffix and must be free in the whole world. An existing bucket keeps its name after a change."
  type        = string
  default     = "account-regional"
  nullable    = false

  validation {
    condition     = contains(["account-regional", "global"], var.bucket_namespace)
    error_message = "bucket_namespace must be account-regional or global. Got \"${var.bucket_namespace}\"."
  }
}

variable "force_destroy" {
  description = "Delete all files, also files locked with GOVERNANCE, when the bucket is destroyed. With false, the destroy fails while files are in the bucket. Set it and apply before the destroy."
  type        = bool
  default     = false
  nullable    = false
}

variable "encryption" {
  description = "Encryption of new files: customer_key uses kms_key_arn, aws_key uses keys that S3 owns (SSE-S3). S3 always encrypts. ALB logs, S3 access logs and public files need aws_key."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key. Required while encryption is customer_key. It must be symmetric and in the account and Region of the bucket. Create it with security/kms. A new key is used for new files only: keep the old one."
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
  description = "Oldest TLS version that a client may use: 1.2 or 1.3. HTTP without TLS is always refused."
  type        = string
  default     = "1.2"
  nullable    = false

  validation {
    condition     = contains(["1.2", "1.3"], var.min_tls_version)
    error_message = "min_tls_version must be 1.2 or 1.3. Got \"${var.min_tls_version}\"."
  }
}

variable "versioning" {
  description = "Keep the old version when a file is changed or deleted. false pauses it: old versions stay, new ones are not kept."
  type        = bool
  default     = true
  nullable    = false
}

variable "retention" {
  description = "Clean-up of the whole bucket. delete_after_days deletes every file. delete_old_versions_after_days deletes old versions, but always keeps the newest keep_old_versions (1 to 100) of each file. abort_uploads_after_days removes unfinished uploads. 0 turns off the two that have a default."
  type = object({
    delete_after_days              = optional(number, null)
    delete_old_versions_after_days = optional(number, 30)
    keep_old_versions              = optional(number, null)
    abort_uploads_after_days       = optional(number, 7)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.retention.delete_after_days == null || try(var.retention.delete_after_days >= 1 && floor(var.retention.delete_after_days) == var.retention.delete_after_days, false)
    error_message = "retention.delete_after_days must be a whole number of 1 or more. Leave it out to keep files. Got ${jsonencode(var.retention.delete_after_days)}."
  }

  validation {
    condition     = alltrue([for days in [var.retention.delete_old_versions_after_days, var.retention.abort_uploads_after_days] : days >= 0 && floor(days) == days])
    error_message = "retention.delete_old_versions_after_days and abort_uploads_after_days must be whole numbers of 0 or more; 0 is off. Got ${var.retention.delete_old_versions_after_days} and ${var.retention.abort_uploads_after_days}."
  }

  validation {
    condition     = var.retention.keep_old_versions == null || try(var.retention.keep_old_versions >= 1 && var.retention.keep_old_versions <= 100 && var.retention.delete_old_versions_after_days > 0, false)
    error_message = "retention.keep_old_versions must be 1 to 100 and needs delete_old_versions_after_days above 0. Got ${jsonencode(var.retention.keep_old_versions)}."
  }
}

variable "lifecycle_rules" {
  description = "More clean-up rules, by label. A rule is for files that match all of prefix, tags, larger_than_bytes and smaller_than_bytes. move_after_days and move_old_versions_after_days map a storage class to days, such as { GLACIER_IR = 90 }. delete_after_days, delete_old_versions_after_days and keep_old_versions work as in retention."
  type = map(object({
    enabled                        = optional(bool, true)
    prefix                         = optional(string, null)
    tags                           = optional(map(string), {})
    larger_than_bytes              = optional(number, null)
    smaller_than_bytes             = optional(number, null)
    move_after_days                = optional(map(number), {})
    move_old_versions_after_days   = optional(map(number), {})
    delete_after_days              = optional(number, null)
    delete_old_versions_after_days = optional(number, null)
    keep_old_versions              = optional(number, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.lifecycle_rules) <= 999 && alltrue([for label in keys(var.lifecycle_rules) : can(regex("^[a-z][a-z0-9_-]{0,254}$", label)) && label != "retention"])
    error_message = "lifecycle_rules takes at most 999 labels. They start with a lowercase letter and have only lowercase letters, digits, _ and -. retention is taken. Got ${join(", ", keys(var.lifecycle_rules))}."
  }

  validation {
    condition     = alltrue([for rule in values(var.lifecycle_rules) : length(rule.move_after_days) + length(rule.move_old_versions_after_days) > 0 || rule.delete_after_days != null || rule.delete_old_versions_after_days != null])
    error_message = "Each lifecycle_rules entry needs move_after_days, move_old_versions_after_days, delete_after_days or delete_old_versions_after_days. Without: ${join(", ", [for label, rule in var.lifecycle_rules : label if length(rule.move_after_days) + length(rule.move_old_versions_after_days) == 0 && rule.delete_after_days == null && rule.delete_old_versions_after_days == null])}."
  }

  validation {
    condition     = alltrue(flatten([for rule in values(var.lifecycle_rules) : [for class, days in merge(rule.move_after_days, rule.move_old_versions_after_days) : contains(["STANDARD_IA", "ONEZONE_IA", "INTELLIGENT_TIERING", "GLACIER_IR", "GLACIER", "DEEP_ARCHIVE"], class)]]))
    error_message = "lifecycle_rules can move files to STANDARD_IA, ONEZONE_IA, INTELLIGENT_TIERING, GLACIER_IR, GLACIER and DEEP_ARCHIVE. Got ${join(", ", distinct(flatten([for rule in values(var.lifecycle_rules) : concat(keys(rule.move_after_days), keys(rule.move_old_versions_after_days))])))}."
  }

  validation {
    condition     = alltrue(flatten([for rule in values(var.lifecycle_rules) : [for moves in [rule.move_after_days, rule.move_old_versions_after_days] : [for class, days in moves : try(floor(days) == days && days >= (contains(["STANDARD_IA", "ONEZONE_IA"], class) ? 30 : 0), false)]]]))
    error_message = "lifecycle_rules move files after a whole number of days, 0 or more. STANDARD_IA and ONEZONE_IA need at least 30. Got ${jsonencode({ for label, rule in var.lifecycle_rules : label => [rule.move_after_days, rule.move_old_versions_after_days] })}."
  }

  validation {
    condition = alltrue(flatten([for rule in values(var.lifecycle_rules) : [
      for days, moves in { files = [rule.delete_after_days, rule.move_after_days], old = [rule.delete_old_versions_after_days, rule.move_old_versions_after_days] } :
      moves[0] == null || try(moves[0] >= 1 && floor(moves[0]) == moves[0] && alltrue([for day in values(moves[1]) : day < moves[0]]), false)
    ]]))
    error_message = "lifecycle_rules delete after a whole number of days, 1 or more, and later than the last move of the same files. Got ${jsonencode({ for label, rule in var.lifecycle_rules : label => { delete_after_days = rule.delete_after_days, delete_old_versions_after_days = rule.delete_old_versions_after_days } })}."
  }

  validation {
    condition     = alltrue([for rule in values(var.lifecycle_rules) : rule.keep_old_versions == null || try(rule.keep_old_versions >= 1 && rule.keep_old_versions <= 100 && rule.delete_old_versions_after_days != null, false)])
    error_message = "lifecycle_rules[*].keep_old_versions must be 1 to 100 and needs delete_old_versions_after_days. Got ${jsonencode({ for label, rule in var.lifecycle_rules : label => rule.keep_old_versions })}."
  }

  validation {
    condition     = alltrue([for rule in values(var.lifecycle_rules) : rule.larger_than_bytes == null || rule.smaller_than_bytes == null || try(rule.larger_than_bytes < rule.smaller_than_bytes, false)])
    error_message = "lifecycle_rules[*].larger_than_bytes must be below smaller_than_bytes. Got ${jsonencode({ for label, rule in var.lifecycle_rules : label => [rule.larger_than_bytes, rule.smaller_than_bytes] })}."
  }

  validation {
    condition = alltrue(flatten([for rule in values(var.lifecycle_rules) : [
      for limit, days in { files = concat([rule.delete_after_days], values(rule.move_after_days)), old = concat([rule.delete_old_versions_after_days], values(rule.move_old_versions_after_days)) } : [
        for day in days : day == null ? true : try(coalesce(limit == "files" ? var.retention.delete_after_days : var.retention.delete_old_versions_after_days, 0) == 0 || day <= (limit == "files" ? var.retention.delete_after_days : var.retention.delete_old_versions_after_days), true)
      ]
    ]]))
    error_message = "lifecycle_rules has days after the deletion of retention, which also applies to these files and wins. Raise retention.delete_after_days (${jsonencode(var.retention.delete_after_days)}) or retention.delete_old_versions_after_days (${var.retention.delete_old_versions_after_days}), or set delete_old_versions_after_days = 0 there and write it in every rule."
  }

  validation {
    condition = alltrue(flatten([for rule in values(var.lifecycle_rules) : [
      for moves in [rule.move_after_days, rule.move_old_versions_after_days] : [
        for classes in [[for class in local.storage_classes : class if contains(keys(moves), class)]] : [
          for index in range(max(length(classes) - 1, 0)) :
          moves[classes[index + 1]] >= moves[classes[index]] + lookup(local.minimum_days, classes[index], 0) && !(classes[index] == "ONEZONE_IA" && classes[index + 1] == "GLACIER_IR")
        ]
      ]
    ]]))
    error_message = "lifecycle_rules has moves that S3 refuses. The order is ${join(", ", local.storage_classes)}. The next move is at least 30 days after STANDARD_IA or ONEZONE_IA, and 90 days after GLACIER_IR or GLACIER. ONEZONE_IA cannot move to GLACIER_IR."
  }
}

variable "archive_tiers" {
  description = "Archive tiers for files in the storage class INTELLIGENT_TIERING, by label, for all files or for a prefix and tags. Files that nobody opened for archive_after_days (90 to 730) or deep_archive_after_days (180 to 730) move there, and must be restored before you can read them."
  type = map(object({
    enabled                 = optional(bool, true)
    prefix                  = optional(string, null)
    tags                    = optional(map(string), {})
    archive_after_days      = optional(number, null)
    deep_archive_after_days = optional(number, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.archive_tiers) : can(regex("^[a-z][a-z0-9-]{0,62}$", label))])
    error_message = "archive_tiers labels must start with a lowercase letter and have only lowercase letters, digits and -, at most 63. Got ${join(", ", keys(var.archive_tiers))}."
  }

  validation {
    condition = alltrue([for tier in values(var.archive_tiers) : alltrue([
      tier.archive_after_days != null || tier.deep_archive_after_days != null,
      tier.archive_after_days == null || try(tier.archive_after_days >= 90 && tier.archive_after_days <= 730, false),
      tier.deep_archive_after_days == null || try(tier.deep_archive_after_days >= 180 && tier.deep_archive_after_days <= 730, false),
      try(tier.archive_after_days < tier.deep_archive_after_days, true),
    ])])
    error_message = "archive_tiers need archive_after_days (90 to 730), deep_archive_after_days (180 to 730) or both, and the deep archive comes later. Got ${jsonencode({ for label, tier in var.archive_tiers : label => [tier.archive_after_days, tier.deep_archive_after_days] })}."
  }
}

variable "object_lock" {
  description = "Object Lock: nobody can change or delete a file version before its time is over. {} turns it on, and the app sets the time for each file. mode with days or years sets it for every new file: GOVERNANCE lets special roles delete, COMPLIANCE lets nobody, not even the root user. event_hold with days or years locks every new file until your app releases it, and for this time after that; it needs a mode. It cannot be turned off again."
  type = object({
    mode  = optional(string, null)
    days  = optional(number, null)
    years = optional(number, null)
    event_hold = optional(object({
      days  = optional(number, null)
      years = optional(number, null)
    }), null)
  })
  default = null

  validation {
    condition     = var.object_lock == null || var.versioning
    error_message = "object_lock needs versioning = true."
  }

  validation {
    condition     = var.object_lock == null || try(var.object_lock.mode == null || contains(["GOVERNANCE", "COMPLIANCE"], var.object_lock.mode), false)
    error_message = "object_lock.mode must be GOVERNANCE or COMPLIANCE. Got ${jsonencode(try(var.object_lock.mode, null))}."
  }

  validation {
    condition     = var.object_lock == null || try(contains(var.object_lock.mode == null ? [0] : var.object_lock.event_hold == null ? [1] : [0, 1], length([for time in [var.object_lock.days, var.object_lock.years] : time if time != null])) && (var.object_lock.mode != null || var.object_lock.event_hold == null), false)
    error_message = "object_lock takes either days or years together with mode, and neither without mode. event_hold needs a mode too, and can replace days and years. Got ${jsonencode(var.object_lock)}."
  }

  validation {
    condition     = try(var.object_lock.days, null) == null || try(var.object_lock.days >= 1 && var.object_lock.days <= 36500 && floor(var.object_lock.days) == var.object_lock.days, false)
    error_message = "object_lock.days must be 1 to 36500. Got ${jsonencode(try(var.object_lock.days, null))}."
  }

  validation {
    condition     = try(var.object_lock.years, null) == null || try(var.object_lock.years >= 1 && var.object_lock.years <= 100 && floor(var.object_lock.years) == var.object_lock.years, false)
    error_message = "object_lock.years must be 1 to 100. Got ${jsonencode(try(var.object_lock.years, null))}."
  }

  validation {
    condition     = try(var.object_lock.event_hold, null) == null || try(length([for time in [[var.object_lock.event_hold.days, 36500], [var.object_lock.event_hold.years, 100]] : time if time[0] != null]) == 1 && alltrue([for time in [[var.object_lock.event_hold.days, 36500], [var.object_lock.event_hold.years, 100]] : time[0] == null || try(time[0] >= 1 && time[0] <= time[1] && floor(time[0]) == time[0], false)]), false)
    error_message = "object_lock.event_hold needs either days from 1 to 36500 or years from 1 to 100. Got ${jsonencode(try(var.object_lock.event_hold, null))}."
  }

  validation {
    condition     = try(coalesce(var.object_lock.days, try(var.object_lock.years * 365, null)) >= coalesce(var.object_lock.event_hold.days, try(var.object_lock.event_hold.years * 365, null)), true)
    error_message = "object_lock.days or years must not be shorter than event_hold. Got ${jsonencode(var.object_lock)}."
  }
}

variable "public_read" {
  description = "Let everybody on the internet read the files that match paths, by HTTPS link. No list and no upload. Null keeps the bucket private. Needs encryption = aws_key. A block of public access for the account or the organization always wins, and the apply then fails."
  type = object({
    paths = optional(list(string), ["*"])
  })
  default = null

  validation {
    condition     = var.public_read == null || var.encryption == "aws_key"
    error_message = "public_read needs encryption = \"aws_key\": nobody can read a file with a KMS key without signing in. Got \"${var.encryption}\"."
  }

  validation {
    condition     = var.public_read == null || try(length(var.public_read.paths) > 0 && alltrue([for path in var.public_read.paths : length(path) > 0 && !startswith(path, "/")]), false)
    error_message = "public_read.paths needs at least one path such as public/*, without / at the start. Got ${jsonencode(try(var.public_read.paths, []))}."
  }
}

variable "log_delivery" {
  description = "AWS services that may write logs into this bucket: alb, cloudfront, cloudtrail, cloudwatch_delivery, config, global_accelerator, network_firewall, nlb, route53_resolver, s3_access_logs, s3_inventory, vpc_flow_logs, waf. alb and s3_access_logs need encryption = aws_key."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(setsubtract(var.log_delivery, ["alb", "cloudfront", "cloudtrail", "cloudwatch_delivery", "config", "global_accelerator", "network_firewall", "nlb", "route53_resolver", "s3_access_logs", "s3_inventory", "vpc_flow_logs", "waf"])) == 0
    error_message = "log_delivery takes alb, cloudfront, cloudtrail, cloudwatch_delivery, config, global_accelerator, network_firewall, nlb, route53_resolver, s3_access_logs, s3_inventory, vpc_flow_logs and waf. Use policy_statements for other senders. Got ${join(", ", var.log_delivery)}."
  }

  validation {
    condition     = var.encryption == "aws_key" || length(setintersection(var.log_delivery, ["alb", "s3_access_logs"])) == 0
    error_message = "log_delivery with alb or s3_access_logs needs encryption = \"aws_key\": these services cannot write to a bucket with a KMS key. Got \"${var.encryption}\"."
  }

  validation {
    condition     = var.object_lock == null || !contains(var.log_delivery, "s3_access_logs")
    error_message = "log_delivery with s3_access_logs does not work with object_lock: S3 writes no access logs to a locked bucket."
  }
}

variable "log_source_accounts" {
  description = "IDs of other accounts whose services may write logs. The account of the bucket is always allowed. Not for s3_access_logs, which AWS allows only from the same account."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for account in var.log_source_accounts : can(regex("^[0-9]{12}$", account))])
    error_message = "log_source_accounts must be 12-digit account IDs. Got ${join(", ", var.log_source_accounts)}."
  }

  validation {
    condition     = length(var.log_source_accounts) == 0 || length(setsubtract(var.log_delivery, ["s3_access_logs"])) > 0
    error_message = "log_source_accounts needs a log_delivery other than s3_access_logs."
  }
}

variable "policy_statements" {
  description = "Own statements of the bucket policy, by label (letters and digits). principals is a list of { type, identifiers }, with type AWS, Service, Federated or CanonicalUser; AWS with * is everybody and needs a condition such as aws:PrincipalOrgID. resource_suffixes are added to the bucket ARN: \"\" is the bucket, \"/*\" all files."
  type = map(object({
    effect            = optional(string, "Allow")
    actions           = list(string)
    resource_suffixes = optional(list(string), ["", "/*"])
    principals        = list(object({ type = string, identifiers = list(string) }))
    conditions        = optional(list(object({ test = string, variable = string, values = list(string) })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, statement in var.policy_statements : can(regex("^[A-Za-z0-9]{1,64}$", label)) && contains(["Allow", "Deny"], statement.effect)])
    error_message = "policy_statements labels must be 1 to 64 letters and digits, and effect must be Allow or Deny. Got ${jsonencode({ for label, statement in var.policy_statements : label => statement.effect })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : startswith(action, "s3:")])])
    error_message = "policy_statements[*].actions must be S3 actions such as s3:GetObject. Got ${jsonencode({ for label, statement in var.policy_statements : label => statement.actions })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : length(statement.principals) > 0 && alltrue([for principal in statement.principals : contains(["AWS", "Service", "Federated", "CanonicalUser"], principal.type) && length(principal.identifiers) > 0])])
    error_message = "policy_statements[*].principals needs entries with a type of AWS, Service, Federated or CanonicalUser and at least one identifier. Got the types ${jsonencode({ for label, statement in var.policy_statements : label => statement.principals[*].type })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : length(statement.resource_suffixes) > 0 && alltrue([for suffix in statement.resource_suffixes : suffix == "" || startswith(suffix, "/")])])
    error_message = "policy_statements[*].resource_suffixes must be \"\" for the bucket or start with /, such as /reports/*. Got ${jsonencode({ for label, statement in var.policy_statements : label => statement.resource_suffixes })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : "${condition.test} ${lower(condition.variable)}"])) == length(statement.conditions)])
    error_message = "policy_statements[*].conditions need values, and each pair of test and variable only once. Got ${jsonencode({ for label, statement in var.policy_statements : label => [for condition in statement.conditions : "${condition.test} ${condition.variable}"] })}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : statement.effect == "Deny" || length(statement.conditions) > 0 || !anytrue([for principal in statement.principals : contains(principal.identifiers, "*")])])
    error_message = "policy_statements that allow * (everybody) need a condition, such as aws:PrincipalOrgID. For files that everybody may read, use public_read. Without a condition: ${join(", ", [for label, statement in var.policy_statements : label if !(statement.effect == "Deny" || length(statement.conditions) > 0 || !anytrue([for principal in statement.principals : contains(principal.identifiers, "*")]))])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : statement.effect == "Deny" || !contains(statement.principals[*].type, "Service") || anytrue([for condition in statement.conditions : contains(["aws:sourcearn", "aws:sourceaccount", "aws:sourceorgid"], lower(condition.variable))])])
    error_message = "policy_statements that allow an AWS service need a condition on aws:SourceArn, aws:SourceAccount or aws:SourceOrgID, or the service could act for somebody else. Without one: ${join(", ", [for label, statement in var.policy_statements : label if !(statement.effect == "Deny" || !contains(statement.principals[*].type, "Service") || anytrue([for condition in statement.conditions : contains(["aws:sourcearn", "aws:sourceaccount", "aws:sourceorgid"], lower(condition.variable))]))])}."
  }
}

variable "access_points" {
  description = "More names for this bucket, by label, each with rules of its own. vpc = { id } lets only that network in. allow, by label: principal_arns, access (read, write or read_write) and prefix. policy_statements work as those of the bucket. Public access is always off. A change of the label or VPC replaces the access point."
  type = map(object({
    vpc = optional(object({ id = string }), null)
    allow = optional(map(object({
      principal_arns = set(string)
      access         = optional(string, "read")
      prefix         = optional(string, "")
    })), {})
    policy_statements = optional(map(object({
      effect            = optional(string, "Allow")
      actions           = list(string)
      resource_suffixes = optional(list(string), ["", "/*"])
      principals        = list(object({ type = string, identifiers = list(string) }))
      conditions        = optional(list(object({ test = string, variable = string, values = list(string) })), [])
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.access_points) : can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", label)) && length("${var.application}-${var.environment}-${var.name}-${label}") <= 50])
    error_message = "access_points labels must have only lowercase letters, digits and -, and <application>-<environment>-<name>-<label> at most 50 characters. Got ${join(", ", [for label in keys(var.access_points) : "${var.application}-${var.environment}-${var.name}-${label}"])}."
  }

  validation {
    condition     = alltrue([for point in values(var.access_points) : point.vpc == null || can(regex("^vpc-[0-9a-f]+$", point.vpc.id))])
    error_message = "access_points[*].vpc.id must be a VPC ID such as vpc-0123456789abcdef0. Got ${jsonencode({ for label, point in var.access_points : label => point.vpc })}."
  }

  validation {
    condition     = alltrue(flatten([for point in values(var.access_points) : [for label, allow in point.allow : can(regex("^[a-z][a-z0-9-]*$", label)) && contains(["read", "write", "read_write"], allow.access) && length(allow.principal_arns) > 0 && !startswith(allow.prefix, "/")]]))
    error_message = "access_points[*].allow needs labels of lowercase letters, digits and -, principal_arns, an access of read, write or read_write, and a prefix without / at the start. Got ${jsonencode({ for label, point in var.access_points : label => { for name, allow in point.allow : name => [allow.access, allow.prefix] } })}."
  }

  validation {
    condition     = alltrue(flatten([for point in values(var.access_points) : [for allow in values(point.allow) : [for arn in allow.principal_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/.+)$", arn))]]]))
    error_message = "access_points[*].allow[*].principal_arns must be ARNs of roles, users or accounts (arn:aws:iam::<account>:root)."
  }

  validation {
    condition = alltrue(flatten([for point in values(var.access_points) : [for label, statement in point.policy_statements : alltrue([
      can(regex("^[A-Za-z0-9]{1,64}$", label)),
      contains(["Allow", "Deny"], statement.effect),
      length(statement.actions) > 0 && alltrue([for action in statement.actions : startswith(action, "s3:")]),
      length(statement.principals) > 0 && alltrue([for principal in statement.principals : contains(["AWS", "Service", "Federated", "CanonicalUser"], principal.type) && length(principal.identifiers) > 0]),
      alltrue([for suffix in statement.resource_suffixes : suffix == "" || startswith(suffix, "/")]),
    ])]]))
    error_message = "access_points[*].policy_statements follow the rules of policy_statements: labels of letters and digits, Allow or Deny, s3: actions, principals, and suffixes that are \"\" or start with /. Got the labels ${jsonencode({ for label, point in var.access_points : label => keys(point.policy_statements) })}."
  }
}

variable "access_point_accounts" {
  description = "Other accounts that make access points for this bucket, by label: account_id, access (read, write or read_write) and prefix. They decide who uses their access point."
  type = map(object({
    account_id = string
    access     = optional(string, "read")
    prefix     = optional(string, "")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, account in var.access_point_accounts : can(regex("^[a-z][a-z0-9-]*$", label)) && can(regex("^[0-9]{12}$", account.account_id)) && contains(["read", "write", "read_write"], account.access) && !startswith(account.prefix, "/")])
    error_message = "access_point_accounts needs labels of lowercase letters, digits and -, a 12-digit account_id, an access of read, write or read_write, and a prefix without / at the start. Got ${jsonencode(var.access_point_accounts)}."
  }

  validation {
    condition     = length(distinct([for label in keys(var.access_point_accounts) : replace(label, "-", "")])) == length(var.access_point_accounts)
    error_message = "access_point_accounts has labels that differ only in -. Give them different names. Got ${join(", ", keys(var.access_point_accounts))}."
  }
}

variable "access_grants" {
  description = "Access to folders for roles, and for people and groups of a company directory, with S3 Access Grants. Null (default) is off. instance_arn is access_grants_instance_arn of account-settings/s3. grants, by label: exactly one of principal_arn (role or user), directory_user and directory_group, path (all files), such as reports/, one_file = true when path is one file, and access: read (default), write or read_write. The module makes the role that AWS uses; role = { arn } takes yours."
  type = object({
    instance_arn = string
    grants = optional(map(object({
      principal_arn   = optional(string, null)
      directory_user  = optional(string, null)
      directory_group = optional(string, null)
      path            = optional(string, "")
      one_file        = optional(bool, false)
      access          = optional(string, "read")
    })), {})
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default = null

  validation {
    condition     = var.access_grants == null ? true : can(regex("^arn:aws[a-z-]*:s3:[a-z0-9-]+:[0-9]{12}:access-grants/default$", var.access_grants.instance_arn))
    error_message = "access_grants.instance_arn must be the ARN of an instance, arn:aws:s3:<region>:<account>:access-grants/default. Got ${jsonencode(try(var.access_grants.instance_arn, null))}."
  }

  validation {
    condition     = var.access_grants == null ? true : alltrue([for label, grant in var.access_grants.grants : can(regex("^[a-z][a-z0-9-]*$", label)) && length([for grantee in [grant.principal_arn != null, grant.directory_user != null, grant.directory_group != null] : grantee if grantee]) == 1])
    error_message = "access_grants.grants need exactly one of principal_arn, directory_user and directory_group, and labels with lowercase letters, digits and -. Got ${jsonencode(try(var.access_grants.grants, null))}."
  }

  validation {
    condition     = var.access_grants == null ? true : alltrue([for grant in values(var.access_grants.grants) : grant.principal_arn == null ? length(try(coalesce(grant.directory_user, grant.directory_group), "")) <= 128 : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/.+$", grant.principal_arn))])
    error_message = "access_grants.grants[*].principal_arn must be the ARN of an IAM role or user, and directory_user and directory_group have at most 128 characters."
  }

  validation {
    condition     = var.access_grants == null ? true : alltrue([for grant in values(var.access_grants.grants) : !startswith(grant.path, "/") && !strcontains(grant.path, "*") && (!grant.one_file || (grant.path != "" && !endswith(grant.path, "/")))])
    error_message = "access_grants.grants[*].path is the start of the file names, such as reports/, without / at the start and without *. With one_file it is the whole name of one file."
  }

  validation {
    condition     = var.access_grants == null ? true : alltrue([for grant in values(var.access_grants.grants) : contains(["read", "write", "read_write"], grant.access)])
    error_message = "access_grants.grants[*].access must be read, write or read_write."
  }

  validation {
    condition     = var.access_grants == null ? true : var.access_grants.role == null || (can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.access_grants.role.arn)) && length(var.access_grants.managed_policy_arns) == 0 && var.access_grants.permissions_boundary_arn == null)
    error_message = "access_grants.role.arn must be the ARN of an IAM role, without managed_policy_arns and permissions_boundary_arn, which are for the role of the module."
  }

  validation {
    condition     = var.access_grants == null ? true : alltrue([for arn in concat(var.access_grants.managed_policy_arns, compact([var.access_grants.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "access_grants.managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies."
  }
}

variable "cors_rules" {
  description = "Websites whose scripts may use this bucket from a browser, by label: origins such as https://www.example.com, methods, headers, expose_headers and max_age_seconds. This gives no access: the request still needs a signed link or a role."
  type = map(object({
    origins         = set(string)
    methods         = set(string)
    headers         = optional(set(string), [])
    expose_headers  = optional(set(string), [])
    max_age_seconds = optional(number, 3000)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.cors_rules) <= 100 && alltrue([for rule in values(var.cors_rules) : length(rule.origins) > 0 && length(rule.methods) > 0 && length(setsubtract(rule.methods, ["GET", "PUT", "POST", "DELETE", "HEAD"])) == 0])
    error_message = "cors_rules takes at most 100 entries with origins and methods of GET, PUT, POST, DELETE and HEAD. Got ${jsonencode({ for label, rule in var.cors_rules : label => rule.methods })}."
  }
}

variable "replication" {
  description = "Copies of new files to other buckets, by label. bucket_arn: use ready.arn of the target. kms_key_arn: key of the target, needed with customer_key. account_id: only for a target in another account, which then owns the copies. prefix and tags limit the files. delete_markers also hides deleted files there. metrics and time_control (99.9% in 15 minutes) cost money. two_way also copies later changes of tags and locks back."
  type = map(object({
    enabled        = optional(bool, true)
    bucket_arn     = string
    kms_key_arn    = optional(string, null)
    account_id     = optional(string, null)
    prefix         = optional(string, null)
    tags           = optional(map(string), {})
    storage_class  = optional(string, null)
    delete_markers = optional(bool, false)
    metrics        = optional(bool, false)
    time_control   = optional(bool, false)
    two_way        = optional(bool, false)
    priority       = optional(number, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.replication) : can(regex("^[a-z][a-z0-9-]{0,62}$", label))])
    error_message = "replication labels must start with a lowercase letter and have only lowercase letters, digits and -, at most 63. Got ${join(", ", keys(var.replication))}."
  }

  validation {
    condition     = length(var.replication) == 0 || var.versioning
    error_message = "replication needs versioning = true, here and in the target."
  }

  validation {
    condition     = alltrue([for rule in values(var.replication) : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", rule.bucket_arn))])
    error_message = "replication[*].bucket_arn must be the ARN of a bucket. Got ${jsonencode({ for label, rule in var.replication : label => rule.bucket_arn })}."
  }

  validation {
    condition     = alltrue([for rule in values(var.replication) : (var.encryption == "customer_key") == (rule.kms_key_arn != null)])
    error_message = "replication[*].kms_key_arn, the key of the target, is needed exactly when encryption is customer_key. Files keep their kind of encryption when they are copied. Got encryption \"${var.encryption}\"."
  }

  validation {
    condition     = alltrue([for rule in values(var.replication) : rule.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", rule.kms_key_arn))])
    error_message = "replication[*].kms_key_arn must be a KMS key ARN. Got ${jsonencode({ for label, rule in var.replication : label => rule.kms_key_arn })}."
  }

  validation {
    condition     = alltrue([for rule in values(var.replication) : rule.account_id == null || can(regex("^[0-9]{12}$", rule.account_id))])
    error_message = "replication[*].account_id must be a 12-digit account ID. Got ${jsonencode({ for label, rule in var.replication : label => rule.account_id })}."
  }

  validation {
    condition     = alltrue([for rule in values(var.replication) : rule.storage_class == null || contains(["STANDARD", "STANDARD_IA", "ONEZONE_IA", "INTELLIGENT_TIERING", "GLACIER_IR", "GLACIER", "DEEP_ARCHIVE"], rule.storage_class)])
    error_message = "replication[*].storage_class must be STANDARD, STANDARD_IA, ONEZONE_IA, INTELLIGENT_TIERING, GLACIER_IR, GLACIER or DEEP_ARCHIVE. Got ${jsonencode({ for label, rule in var.replication : label => rule.storage_class })}."
  }

  validation {
    condition     = alltrue([for rule in values(var.replication) : !rule.delete_markers || length(rule.tags) == 0])
    error_message = "replication[*].delete_markers does not work together with tags. Use prefix. With both: ${join(", ", [for label, rule in var.replication : label if rule.delete_markers && length(rule.tags) > 0])}."
  }

  validation {
    condition     = contains([0, length(var.replication)], length([for rule in values(var.replication) : rule.priority if rule.priority != null])) && length(distinct([for label, rule in var.replication : rule.priority == null ? label : tostring(rule.priority)])) == length(var.replication)
    error_message = "replication[*].priority must be set for all entries or for none, and each number only once. Got ${jsonencode({ for label, rule in var.replication : label => rule.priority })}."
  }

  validation {
    condition     = length(distinct([for label in keys(var.replication) : replace(label, "-", "")])) == length(var.replication)
    error_message = "replication has labels that differ only in -. Give them different names. Got ${join(", ", keys(var.replication))}."
  }
}

variable "replication_role" {
  description = "Role that copies files. By default the module makes one with only the rights it needs. managed_policy_arns and permissions_boundary_arn extend it; role = { arn } uses your own."
  type = object({
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.replication_role.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.replication_role.role.arn))
    error_message = "replication_role.role.arn must be the ARN of an IAM role. Got ${jsonencode(var.replication_role.role)}."
  }

  validation {
    condition     = var.replication_role.role == null || (length(var.replication_role.managed_policy_arns) == 0 && var.replication_role.permissions_boundary_arn == null)
    error_message = "replication_role takes managed_policy_arns and permissions_boundary_arn only for the role of the module, not together with role."
  }
}

variable "replication_sources" {
  description = "On the target of a copy from another account, by label: role_arn, the output replication_role_arn of the source. The bucket policy then lets this role write copies. Not needed inside one account."
  type        = map(object({ role_arn = string }))
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for label, source in var.replication_sources : can(regex("^[a-z][a-z0-9-]*$", label)) && can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", source.role_arn))])
    error_message = "replication_sources needs labels of lowercase letters, digits and -, and the ARN of an IAM role in role_arn. Got ${jsonencode(var.replication_sources)}."
  }

  validation {
    condition     = length(var.replication_sources) == 0 || var.versioning
    error_message = "replication_sources needs versioning = true: S3 copies only into a bucket with versions."
  }

  validation {
    condition     = length(distinct([for label in keys(var.replication_sources) : replace(label, "-", "")])) == length(var.replication_sources)
    error_message = "replication_sources has labels that differ only in -. Give them different names. Got ${join(", ", keys(var.replication_sources))}."
  }
}

variable "notifications" {
  description = "Messages about files. eventbridge = true sends every event to EventBridge, for rules of integration/eventbridge/rules, and is paid for each event. queues, topics and functions, by label, get the chosen events directly: arn, events such as s3:ObjectCreated:*, prefix and suffix. The queue or topic must allow s3.amazonaws.com; for functions the module does it."
  type = object({
    eventbridge = optional(bool, false)
    queues = optional(map(object({
      arn    = string
      events = optional(set(string), ["s3:ObjectCreated:*"])
      prefix = optional(string, null)
      suffix = optional(string, null)
    })), {})
    topics = optional(map(object({
      arn    = string
      events = optional(set(string), ["s3:ObjectCreated:*"])
      prefix = optional(string, null)
      suffix = optional(string, null)
    })), {})
    functions = optional(map(object({
      arn    = string
      events = optional(set(string), ["s3:ObjectCreated:*"])
      prefix = optional(string, null)
      suffix = optional(string, null)
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in concat(keys(var.notifications.queues), keys(var.notifications.topics), keys(var.notifications.functions)) : can(regex("^[a-z][a-z0-9-]{0,47}$", label)) && !startswith(label, "alert-")])
    error_message = "notifications labels must start with a lowercase letter and have only lowercase letters, digits and -, at most 48. They must not start with alert-. Got ${join(", ", concat(keys(var.notifications.queues), keys(var.notifications.topics), keys(var.notifications.functions)))}."
  }

  validation {
    condition     = length(distinct(concat(keys(var.notifications.queues), keys(var.notifications.topics), keys(var.notifications.functions)))) == length(var.notifications.queues) + length(var.notifications.topics) + length(var.notifications.functions)
    error_message = "notifications need a different label for each queue, topic and function. Got ${join(", ", concat(keys(var.notifications.queues), keys(var.notifications.topics), keys(var.notifications.functions)))}."
  }

  validation {
    condition = alltrue(concat(
      [for queue in values(var.notifications.queues) : can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]+$", queue.arn))],
      [for topic in values(var.notifications.topics) : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]+$", topic.arn))],
      [for function in values(var.notifications.functions) : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_$-]+)?$", function.arn))],
    ))
    error_message = "notifications take ARNs of SQS queues, SNS topics and Lambda functions. FIFO queues and topics do not work: use eventbridge for them. Got ${jsonencode([for target in concat(values(var.notifications.queues), values(var.notifications.topics), values(var.notifications.functions)) : target.arn])}."
  }

  validation {
    condition     = alltrue([for target in concat(values(var.notifications.queues), values(var.notifications.topics), values(var.notifications.functions)) : length(target.events) > 0 && alltrue([for event in target.events : can(regex("^s3:[A-Z][A-Za-z]+(:([A-Z][A-Za-z]+|\\*))?$", event))])])
    error_message = "notifications events must look like s3:ObjectCreated:* or s3:ObjectRemoved:Delete. Got ${jsonencode(distinct(flatten([for target in concat(values(var.notifications.queues), values(var.notifications.topics), values(var.notifications.functions)) : tolist(target.events)])))}."
  }
}

variable "access_logs" {
  description = "Logs of every request to this bucket, off by default. create = true sends them to CloudWatch Logs, encrypted as the bucket, for retention_in_days (0 is forever). bucket = { name, prefix } writes text files to a log bucket with log_delivery s3_access_logs, in the same account and Region. Both can be on."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
    bucket = optional(object({
      name   = string
      prefix = optional(string, "s3-access-logs/")
    }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.access_logs.retention_in_days)
    error_message = "access_logs.retention_in_days must be 0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.access_logs.retention_in_days}."
  }
}

variable "inventories" {
  description = "Daily or weekly lists of all files, by label, written to a bucket of the same Region with log_delivery s3_inventory. bucket: arn, account_id (own account by default), prefix, and kms_key = { arn } to encrypt the list with a key. format is Parquet, ORC or CSV. old_versions also lists old versions. fields are extra columns."
  type = map(object({
    enabled      = optional(bool, true)
    prefix       = optional(string, null)
    frequency    = optional(string, "Weekly")
    format       = optional(string, "Parquet")
    old_versions = optional(bool, true)
    fields       = optional(set(string), ["Size", "LastModifiedDate", "StorageClass", "ReplicationStatus", "EncryptionStatus"])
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
    error_message = "inventories[*].bucket needs the ARN of a bucket and, if set, a 12-digit account_id. Got ${jsonencode({ for label, inventory in var.inventories : label => inventory.bucket })}."
  }

  validation {
    condition = alltrue([for inventory in values(var.inventories) : length(setsubtract(inventory.fields, [
      "Size", "LastModifiedDate", "StorageClass", "ETag", "IsMultipartUploaded", "ReplicationStatus", "EncryptionStatus", "ObjectLockRetainUntilDate", "ObjectLockMode",
      "ObjectLockLegalHoldStatus", "ObjectLockEventHoldStatus", "ObjectLockEventHoldDuration", "IntelligentTieringAccessTier", "IntelligentTieringReferenceDate", "BucketKeyStatus", "ChecksumAlgorithm", "ObjectAccessControlList", "ObjectOwner", "LifecycleExpirationDate",
    ])) == 0])
    error_message = "inventories[*].fields take Size, LastModifiedDate, StorageClass, ETag, IsMultipartUploaded, ReplicationStatus, EncryptionStatus, ObjectLockRetainUntilDate, ObjectLockMode, ObjectLockLegalHoldStatus, ObjectLockEventHoldStatus, ObjectLockEventHoldDuration, IntelligentTieringAccessTier, IntelligentTieringReferenceDate, BucketKeyStatus, ChecksumAlgorithm, ObjectAccessControlList, ObjectOwner and LifecycleExpirationDate. Got ${jsonencode({ for label, inventory in var.inventories : label => inventory.fields })}."
  }
}

variable "transfer_acceleration" {
  description = "Faster uploads from far away through the edge locations of CloudFront. Clients must use another address. Costs money for each GB."
  type        = bool
  default     = false
  nullable    = false
}

variable "abac" {
  description = "Use the tags of the bucket in IAM policies (aws:ResourceTag). Terraform then needs s3:TagResource, s3:UntagResource and s3:ListTagsForResource."
  type        = bool
  default     = false
  nullable    = false
}

variable "backup" {
  description = "Adds the bucket to an existing AWS Backup plan: plan_id, and role_arn of a role that may back up S3. Null adds nothing. It also turns on EventBridge, which continuous backups need and which is paid for each event. Create the plan with storage/backup and include_s3 = true."
  type = object({
    plan_id  = string
    role_arn = string
  })
  default = null

  validation {
    condition     = var.backup == null || var.versioning
    error_message = "backup needs versioning = true."
  }

  validation {
    condition     = var.backup == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.backup.role_arn))
    error_message = "backup.role_arn must be the ARN of an IAM role. Got \"${try(coalesce(var.backup.role_arn, "null"), "null")}\"."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. disabled skips keys and thresholds changes them: server_errors and client_errors in percent, first_byte_latency in milliseconds, bucket_size in GiB, and <label>_replication_failed for each replication with metrics. first_byte_latency and bucket_size exist only with a threshold."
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
    condition     = length(setsubtract(concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds)), concat(["server_errors", "client_errors", "first_byte_latency", "bucket_size"], [for label, rule in var.replication : "${label}_replication_failed" if rule.metrics || rule.time_control]))) == 0
    error_message = "alarms.disabled and alarms.thresholds take server_errors, client_errors, first_byte_latency, bucket_size and <label>_replication_failed for a replication with metrics. Got ${join(", ", distinct(concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds))))}."
  }

  validation {
    condition     = alltrue([for key, value in var.alarms.thresholds : try(value > 0 && (!contains(["server_errors", "client_errors"], key) || value <= 100), false)])
    error_message = "alarms.thresholds must be above 0, and server_errors and client_errors at most 100 percent. Got ${jsonencode(var.alarms.thresholds)}."
  }
}

variable "alerts" {
  description = "Messages about single files to an SNS topic, by label, off by default. events: replication_failed (needs a replication with metrics) and replication_late (needs time_control). enabled = false pauses it. The topic and its key must allow s3.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["replication_failed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : can(regex("^[a-z][a-z0-9-]{0,62}$", label)) && can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn))])
    error_message = "alerts need labels of lowercase letters, digits and -, and the ARN of an SNS topic that is not FIFO. Got ${jsonencode({ for label, alert in var.alerts : label => alert.sns_topic_arn })}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : length(alert.events) > 0 && length(setsubtract(alert.events, ["replication_failed", "replication_late"])) == 0])
    error_message = "alerts[*].events takes replication_failed and replication_late. Use notifications for other events. Got ${jsonencode({ for label, alert in var.alerts : label => alert.events })}."
  }

  validation {
    condition     = length(flatten([for alert in values(var.alerts) : tolist(alert.events) if alert.enabled])) == length(distinct(flatten([for alert in values(var.alerts) : tolist(alert.events) if alert.enabled]))) && (length([for alert in values(var.alerts) : alert if alert.enabled]) == 0 || !anytrue([for target in concat(values(var.notifications.queues), values(var.notifications.topics), values(var.notifications.functions)) : anytrue([for event in target.events : startswith(event, "s3:Replication:")])]))
    error_message = "S3 sends each event to one target only. Use replication_failed and replication_late in one alert each, and no s3:Replication: events in notifications."
  }

  validation {
    condition = alltrue([for alert in values(var.alerts) : !alert.enabled || (
      (!contains(alert.events, "replication_failed") || anytrue([for rule in values(var.replication) : rule.metrics || rule.time_control])) &&
      (!contains(alert.events, "replication_late") || anytrue([for rule in values(var.replication) : rule.time_control]))
    )])
    error_message = "alerts with replication_failed need a replication with metrics or time_control, and replication_late needs time_control."
  }
}

variable "files" {
  description = "Small files that belong to the infrastructure, by their path in the bucket: rules, settings, templates. source is a file on this computer, content is the text itself, and content_base64 is binary data such as base64gzip(\"...\"), which needs content_encoding = \"gzip\". content_disposition says if a browser shows the file or saves it, and under which name. source_hash is needed when Terraform makes the file in the same apply. content_type null follows the end of the path. Taking an entry away deletes the file with all its old versions. content and content_base64 are in the Terraform state: no secrets. For big or many files use aws s3 sync."
  type = map(object({
    source              = optional(string)
    content_base64      = optional(string)
    content_encoding    = optional(string)
    content_disposition = optional(string)
    content_language    = optional(string)
    source_hash         = optional(string)
    content             = optional(string)
    content_type        = optional(string)
    cache_control       = optional(string)
    metadata            = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for path in keys(var.files) : length(path) >= 1 && length(path) <= 1024 && !can(regex("^/|/$|//|(^|/)\\.\\.?(/|$)", path))])
    error_message = "files are named by their path in the bucket: 1 to 1024 characters, no / at the start or end, no // and no folder named . or .. . Got ${join(", ", keys(var.files))}."
  }

  validation {
    condition     = alltrue([for file in values(var.files) : try(length([for part in [file.source, file.content, file.content_base64] : part if part != null]) == 1 && (file.source_hash == null || file.source != null), false)])
    error_message = "Each entry of files needs one of source, content and content_base64, and source_hash only goes with source. Wrong: ${join(", ", [for path, file in var.files : path if !try(length([for part in [file.source, file.content, file.content_base64] : part if part != null]) == 1 && (file.source_hash == null || file.source != null), false)])}."
  }

  validation {
    condition     = alltrue(flatten([for file in values(var.files) : [for name in keys(try(file.metadata, {})) : can(regex("^[a-z0-9-]+$", name))]]))
    error_message = "files[*].metadata takes names with lowercase letters, digits and -."
  }

  validation {
    condition     = length(var.files) == 0 || (var.object_lock == null && var.retention.delete_after_days == null)
    error_message = "files does not go with object_lock, which stops Terraform from deleting them, or with retention.delete_after_days, which deletes them so that each apply uploads them again. Use a second bucket."
  }
}
