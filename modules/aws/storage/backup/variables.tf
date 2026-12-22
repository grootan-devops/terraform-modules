variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag. Letters, digits, _ and - only."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: a non-empty string of letters, digits, _ and - (^[A-Za-z0-9_-]+$)."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>, which names the vault and the plan (above 50 characters: the first 44, -, and a 5-character MD5 hash). Letters, digits, _ and - only."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: a non-empty string of letters, digits, _ and - (^[A-Za-z0-9_-]+$)."
  }
}

variable "tags" {
  description = "Caller tags merged under the governance tags (Application, Environment, Name, ManagedBy), which win. At most 46; keys must not start with aws:."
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
  description = "ARN (or key ID, where the service accepts only that form) of the customer managed KMS key that encrypts every resource this module creates. Required. Create the key with security/kms at the root of your stack and pass its arn. The vault receives the key ARN read back from KMS; an existing vault must already use this key."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN set as the permissions boundary of the backup service role this module creates. Passed to security/iam/role. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn is \"${coalesce(var.permissions_boundary_arn, "null")}\". Allowed: null or an IAM policy ARN (arn:<partition>:iam::<aws or account>:policy/<path><name>)."
  }
}

variable "vault" {
  description = "Backup vault. create = true (default) creates a vault named <application>-<environment>-<name>, encrypted with kms_key_arn. create = false uses the existing vault at arn (same account and Region, already encrypted with kms_key_arn) and creates none. force_destroy deletes all recovery points when the vault is destroyed; default false."
  type = object({
    create        = optional(bool, true)
    arn           = optional(string)
    force_destroy = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.vault.create ? var.vault.arn == null : var.vault.arn != null
    error_message = "vault.create is ${var.vault.create} and vault.arn is ${jsonencode(var.vault.arn)}. Allowed: create = true with arn = null, or create = false with the ARN of an existing vault."
  }

  validation {
    condition     = var.vault.arn == null ? true : can(regex("^arn:aws[a-z-]*:backup:[a-z0-9-]+:[0-9]{12}:backup-vault:[A-Za-z0-9_-]{2,50}$", var.vault.arn))
    error_message = "vault.arn is ${jsonencode(var.vault.arn)}. Allowed: null or a Backup vault ARN matching ^arn:aws[a-z-]*:backup:<region>:<12-digit account>:backup-vault:<2 to 50 of A-Z a-z 0-9 _ ->$."
  }

  validation {
    condition     = var.vault.create || !var.vault.force_destroy
    error_message = "vault.force_destroy is true with vault.create = false. Allowed: force_destroy only on a vault this module creates."
  }
}

variable "vault_lock" {
  description = "Vault Lock on the vault this module creates (vault.create = true). Off by default. mode governance (default) needs no grace period and can be removed by an authorized principal; mode compliance needs grace_period_days (3 to 36500) and acknowledge_immutability = true, and becomes immutable when the grace period ends. min_retention_days and max_retention_days are 1 to 36500."
  type = object({
    create                   = optional(bool, false)
    mode                     = optional(string, "governance")
    grace_period_days        = optional(number)
    min_retention_days       = optional(number)
    max_retention_days       = optional(number)
    acknowledge_immutability = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.vault_lock.create || var.vault.create
    error_message = "vault_lock.create is true with vault.create = false. Allowed: a lock only on a vault this module creates; this module never locks an existing vault."
  }

  validation {
    condition     = contains(["governance", "compliance"], var.vault_lock.mode)
    error_message = "vault_lock.mode is \"${var.vault_lock.mode}\". Allowed values: governance, compliance."
  }

  validation {
    condition     = var.vault_lock.mode != "governance" || var.vault_lock.grace_period_days == null
    error_message = "vault_lock.grace_period_days is ${jsonencode(var.vault_lock.grace_period_days)} with mode governance. Allowed: null in governance mode (a grace period makes the lock a compliance lock)."
  }

  validation {
    condition = var.vault_lock.mode != "compliance" || (
      var.vault_lock.acknowledge_immutability &&
      try(var.vault_lock.grace_period_days >= 3 && var.vault_lock.grace_period_days <= 36500 && floor(var.vault_lock.grace_period_days) == var.vault_lock.grace_period_days, false)
    )
    error_message = "vault_lock mode compliance has grace_period_days = ${jsonencode(var.vault_lock.grace_period_days)} and acknowledge_immutability = ${var.vault_lock.acknowledge_immutability}. Allowed: a whole number of grace days from 3 to 36500 and acknowledge_immutability = true (after the grace period nobody, including AWS, can remove the lock or delete the vault before its recovery points expire)."
  }

  validation {
    condition = alltrue([
      for days in [var.vault_lock.min_retention_days, var.vault_lock.max_retention_days] :
      days == null ? true : days >= 1 && days <= 36500 && floor(days) == days
    ])
    error_message = "vault_lock min_retention_days is ${jsonencode(var.vault_lock.min_retention_days)} and max_retention_days is ${jsonencode(var.vault_lock.max_retention_days)}. Allowed: null or a whole number of days from 1 to 36500."
  }

  validation {
    condition     = var.vault_lock.min_retention_days == null || var.vault_lock.max_retention_days == null ? true : var.vault_lock.min_retention_days <= var.vault_lock.max_retention_days
    error_message = "vault_lock.min_retention_days (${jsonencode(var.vault_lock.min_retention_days)}) is greater than max_retention_days (${jsonencode(var.vault_lock.max_retention_days)}). Allowed: min_retention_days <= max_retention_days."
  }
}

variable "notifications" {
  description = "Vault notifications to a caller-owned standard SNS topic in the same account and Region, on the vault this module creates (vault.create = true). Off by default. The topic policy must let backup.amazonaws.com publish (integration/sns publisher type backup); apply it first. events defaults to the job outcome and failure events."
  type = object({
    create    = optional(bool, false)
    topic_arn = optional(string)
    events = optional(set(string), [
      "BACKUP_JOB_COMPLETED",
      "COPY_JOB_FAILED",
      "RESTORE_JOB_COMPLETED",
      "S3_BACKUP_OBJECT_FAILED",
      "S3_RESTORE_OBJECT_FAILED",
      "CONTINUOUS_BACKUP_INTERRUPTED",
    ])
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.notifications.create || var.vault.create
    error_message = "notifications.create is true with vault.create = false. Allowed: notifications only on a vault this module creates; the owner of an existing vault owns its notifications."
  }

  validation {
    condition     = !var.notifications.create || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.notifications.topic_arn))
    error_message = "notifications.topic_arn is ${jsonencode(var.notifications.topic_arn)}. Allowed when notifications.create = true: a standard SNS topic ARN (arn:<partition>:sns:<region>:<account>:<topic>); FIFO topics (.fifo) are not supported by AWS Backup."
  }

  validation {
    condition     = var.notifications.create || var.notifications.topic_arn == null
    error_message = "notifications.topic_arn is set with notifications.create = false. Allowed: topic_arn only when create = true."
  }

  validation {
    condition = length(var.notifications.events) > 0 && alltrue([
      for event in var.notifications.events : contains([
        "BACKUP_JOB_STARTED", "BACKUP_JOB_COMPLETED",
        "COPY_JOB_STARTED", "COPY_JOB_SUCCESSFUL", "COPY_JOB_FAILED",
        "RESTORE_JOB_STARTED", "RESTORE_JOB_COMPLETED",
        "RECOVERY_POINT_MODIFIED",
        "S3_BACKUP_OBJECT_FAILED", "S3_RESTORE_OBJECT_FAILED",
        "CONTINUOUS_BACKUP_INTERRUPTED",
        "RECOVERY_POINT_INDEX_COMPLETED", "RECOVERY_POINT_INDEX_DELETED", "RECOVERY_POINT_INDEXING_FAILED",
      ], event)
    ])
    error_message = "notifications.events is ${jsonencode(var.notifications.events)}. Allowed: a non-empty set of BACKUP_JOB_STARTED, BACKUP_JOB_COMPLETED, COPY_JOB_STARTED, COPY_JOB_SUCCESSFUL, COPY_JOB_FAILED, RESTORE_JOB_STARTED, RESTORE_JOB_COMPLETED, RECOVERY_POINT_MODIFIED, S3_BACKUP_OBJECT_FAILED, S3_RESTORE_OBJECT_FAILED, CONTINUOUS_BACKUP_INTERRUPTED, RECOVERY_POINT_INDEX_COMPLETED, RECOVERY_POINT_INDEX_DELETED, RECOVERY_POINT_INDEXING_FAILED. Deprecated events (BACKUP_JOB_SUCCESSFUL, BACKUP_JOB_FAILED, BACKUP_JOB_EXPIRED, RESTORE_JOB_SUCCESSFUL, RESTORE_JOB_FAILED, BACKUP_PLAN_CREATED, BACKUP_PLAN_MODIFIED) send nothing."
  }
}

variable "plan" {
  description = "Backup plan. create = true (default) creates one plan named <application>-<environment>-<name> targeting the vault. rules is keyed by rule name (^[a-z][a-z0-9_]{0,31}$, the key is the rule name; do not rename); the default is one rule daily at cron(0 5 ? * * *) UTC that keeps recovery points 35 days. Every rule sets lifecycle.delete_after. copy_actions is keyed by a stable copy key (^[a-z][a-z0-9_]{0,46}$) with a destination vault ARN in this account and a lifecycle. recovery_point_tags apply to every rule; the governance tags are added last."
  type = object({
    create = optional(bool, true)
    rules = optional(map(object({
      schedule                 = optional(string, "cron(0 5 ? * * *)")
      schedule_timezone        = optional(string, "Etc/UTC")
      start_window             = optional(number, 480)
      completion_window        = optional(number, 10080)
      enable_continuous_backup = optional(bool, false)
      lifecycle = optional(object({
        delete_after       = optional(number)
        cold_storage_after = optional(number)
        opt_in_to_archive  = optional(bool)
      }), {})
      recovery_point_tags = optional(map(string), {})
      copy_actions = optional(map(object({
        destination_vault_arn = string
        lifecycle = optional(object({
          delete_after       = optional(number)
          cold_storage_after = optional(number)
          opt_in_to_archive  = optional(bool)
        }), {})
      })), {})
    })), { daily = { lifecycle = { delete_after = 35 } } })
    recovery_point_tags = optional(map(string), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.plan.create || (length(var.plan.rules) >= 1 && length(var.plan.rules) <= 10)
    error_message = "plan.rules has ${length(var.plan.rules)} rules. Allowed: 1 to 10 rules per plan."
  }

  validation {
    condition     = alltrue([for key in keys(var.plan.rules) : can(regex("^[a-z][a-z0-9_]{0,31}$", key))])
    error_message = "plan.rules keys ${jsonencode([for key in keys(var.plan.rules) : key if !can(regex("^[a-z][a-z0-9_]{0,31}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,31}$ (the key is the rule name)."
  }

  validation {
    condition     = alltrue([for rule in values(var.plan.rules) : can(regex("^cron\\(.+\\)$", rule.schedule))])
    error_message = "plan.rules with an invalid schedule: ${jsonencode({ for key, rule in var.plan.rules : key => rule.schedule if !can(regex("^cron\\(.+\\)$", rule.schedule)) })}. Allowed: a cron(...) expression, for example cron(0 5 ? * * *)."
  }

  validation {
    condition = alltrue([
      for rule in values(var.plan.rules) :
      rule.start_window >= 60 && floor(rule.start_window) == rule.start_window && rule.completion_window >= 1 && floor(rule.completion_window) == rule.completion_window
    ])
    error_message = "plan.rules with an invalid window: ${jsonencode({ for key, rule in var.plan.rules : key => { start_window = rule.start_window, completion_window = rule.completion_window } if !(rule.start_window >= 60 && floor(rule.start_window) == rule.start_window && rule.completion_window >= 1 && floor(rule.completion_window) == rule.completion_window) })}. Allowed: start_window a whole number of minutes >= 60, completion_window a whole number of minutes >= 1."
  }

  validation {
    condition = alltrue([
      for rule in values(var.plan.rules) :
      try(rule.lifecycle.delete_after >= 1 && floor(rule.lifecycle.delete_after) == rule.lifecycle.delete_after, false)
    ])
    error_message = "plan.rules without a valid lifecycle.delete_after: ${jsonencode([for key, rule in var.plan.rules : key if !try(rule.lifecycle.delete_after >= 1 && floor(rule.lifecycle.delete_after) == rule.lifecycle.delete_after, false)])}. Allowed: every rule sets lifecycle.delete_after to a whole number of days >= 1."
  }

  validation {
    condition = alltrue([
      for rule in values(var.plan.rules) :
      rule.lifecycle.cold_storage_after == null ? true : try(rule.lifecycle.cold_storage_after >= 1 && floor(rule.lifecycle.cold_storage_after) == rule.lifecycle.cold_storage_after && rule.lifecycle.delete_after >= rule.lifecycle.cold_storage_after + 90, false)
    ])
    error_message = "plan.rules with cold storage and a short retention: ${jsonencode({ for key, rule in var.plan.rules : key => rule.lifecycle if rule.lifecycle.cold_storage_after == null ? false : !try(rule.lifecycle.cold_storage_after >= 1 && floor(rule.lifecycle.cold_storage_after) == rule.lifecycle.cold_storage_after && rule.lifecycle.delete_after >= rule.lifecycle.cold_storage_after + 90, false) })}. Allowed: cold_storage_after a whole number of days >= 1 and delete_after >= cold_storage_after + 90 (cold storage has a 90-day minimum)."
  }

  validation {
    condition = alltrue(flatten([
      for rule in values(var.plan.rules) : [
        for copy in values(rule.copy_actions) :
        try(copy.lifecycle.delete_after >= 1 && floor(copy.lifecycle.delete_after) == copy.lifecycle.delete_after, false) && (copy.lifecycle.cold_storage_after == null ? true : try(copy.lifecycle.cold_storage_after >= 1 && floor(copy.lifecycle.cold_storage_after) == copy.lifecycle.cold_storage_after && copy.lifecycle.delete_after >= copy.lifecycle.cold_storage_after + 90, false))
      ]
    ]))
    error_message = "plan.rules copy_actions with an invalid lifecycle: ${jsonencode(flatten([for key, rule in var.plan.rules : [for copy_key, copy in rule.copy_actions : "${key}.${copy_key}" if !(try(copy.lifecycle.delete_after >= 1 && floor(copy.lifecycle.delete_after) == copy.lifecycle.delete_after, false) && (copy.lifecycle.cold_storage_after == null ? true : try(copy.lifecycle.cold_storage_after >= 1 && floor(copy.lifecycle.cold_storage_after) == copy.lifecycle.cold_storage_after && copy.lifecycle.delete_after >= copy.lifecycle.cold_storage_after + 90, false)))]]))}. Allowed: each copy sets lifecycle.delete_after (whole days >= 1); with cold_storage_after, delete_after >= cold_storage_after + 90."
  }

  validation {
    condition = alltrue([
      for rule in values(var.plan.rules) :
      !rule.enable_continuous_backup || (rule.lifecycle.cold_storage_after == null && try(rule.lifecycle.delete_after <= 35, false))
    ])
    error_message = "plan.rules with continuous backup and an unsupported lifecycle: ${jsonencode({ for key, rule in var.plan.rules : key => rule.lifecycle if rule.enable_continuous_backup && !(rule.lifecycle.cold_storage_after == null && try(rule.lifecycle.delete_after <= 35, false)) })}. Allowed: with enable_continuous_backup, delete_after at most 35 days and no cold_storage_after."
  }

  validation {
    condition = !var.vault_lock.create || alltrue([
      for rule in values(var.plan.rules) :
      try((var.vault_lock.min_retention_days == null || rule.lifecycle.delete_after >= var.vault_lock.min_retention_days) && (var.vault_lock.max_retention_days == null || rule.lifecycle.delete_after <= var.vault_lock.max_retention_days), false)
    ])
    error_message = "plan.rules retention outside the vault lock (min ${jsonencode(var.vault_lock.min_retention_days)}, max ${jsonencode(var.vault_lock.max_retention_days)}): ${jsonencode({ for key, rule in var.plan.rules : key => rule.lifecycle.delete_after if var.vault_lock.create && !try((var.vault_lock.min_retention_days == null || rule.lifecycle.delete_after >= var.vault_lock.min_retention_days) && (var.vault_lock.max_retention_days == null || rule.lifecycle.delete_after <= var.vault_lock.max_retention_days), false) })}. Allowed: with vault_lock.create, each rule's delete_after within the lock's min and max retention days (backup jobs outside them fail)."
  }

  validation {
    condition     = alltrue([for rule in values(var.plan.rules) : length(rule.copy_actions) <= 5])
    error_message = "plan.rules with more than 5 copy_actions: ${jsonencode({ for key, rule in var.plan.rules : key => length(rule.copy_actions) if length(rule.copy_actions) > 5 })}. Allowed: at most 5 copy actions per rule."
  }

  validation {
    condition     = alltrue([for rule in values(var.plan.rules) : length(merge(var.plan.recovery_point_tags, rule.recovery_point_tags)) <= 6])
    error_message = "plan recovery_point_tags plus rule recovery_point_tags exceed 6 for rules ${jsonencode([for key, rule in var.plan.rules : key if length(merge(var.plan.recovery_point_tags, rule.recovery_point_tags)) > 6])}. Allowed: at most 6 caller recovery point tags per rule (the module adds the 4 governance tags)."
  }

  validation {
    condition     = alltrue(flatten([for rule in values(var.plan.rules) : [for key in keys(rule.copy_actions) : can(regex("^[a-z][a-z0-9_]{0,46}$", key))]]))
    error_message = "plan.rules copy_actions keys ${jsonencode(flatten([for rule in values(var.plan.rules) : [for key in keys(rule.copy_actions) : key if !can(regex("^[a-z][a-z0-9_]{0,46}$", key))]]))} are invalid. Allowed: ^[a-z][a-z0-9_]{0,46}$ (the key names the copy_jobs_failed_<key> alarm)."
  }

  validation {
    condition     = alltrue(flatten([for rule in values(var.plan.rules) : [for copy in values(rule.copy_actions) : can(regex("^arn:aws[a-z-]*:backup:[a-z0-9-]+:[0-9]{12}:backup-vault:[A-Za-z0-9_-]{2,50}$", copy.destination_vault_arn))]]))
    error_message = "plan.rules copy_actions destination_vault_arn values ${jsonencode(flatten([for rule in values(var.plan.rules) : [for copy in values(rule.copy_actions) : copy.destination_vault_arn if !can(regex("^arn:aws[a-z-]*:backup:[a-z0-9-]+:[0-9]{12}:backup-vault:[A-Za-z0-9_-]{2,50}$", copy.destination_vault_arn))]]))} are invalid. Allowed: Backup vault ARNs (arn:<partition>:backup:<region>:<account>:backup-vault:<name>)."
  }

  validation {
    condition = alltrue(flatten([
      for rule in values(var.plan.rules) : [
        for key, copy in rule.copy_actions : alltrue([
          for other in values(var.plan.rules) : !contains(keys(other.copy_actions), key) || other.copy_actions[key].destination_vault_arn == copy.destination_vault_arn
        ])
      ]
    ]))
    error_message = "plan.rules use one copy_actions key for different destination vaults. Allowed: a copy key that appears in several rules names the same destination_vault_arn in each (the key names one copy_jobs_failed_<key> alarm)."
  }
}

variable "selections" {
  description = "Backup selections of the plan, keyed by selection name (^[A-Za-z0-9_.-]{1,50}$; do not rename, the selection is replaced). Each selects resources by ARN (resources, a * only as the last character), excluded by not_resources, and narrowed by tag conditions (keys start with aws:ResourceTag/). resources = [\"*\"] needs conditions. S3 Files, S3 Tables and S3 Vectors ARNs are rejected."
  type = map(object({
    resources     = optional(set(string), [])
    not_resources = optional(set(string), [])
    conditions = optional(object({
      string_equals     = optional(list(object({ key = string, value = string })), [])
      string_like       = optional(list(object({ key = string, value = string })), [])
      string_not_equals = optional(list(object({ key = string, value = string })), [])
      string_not_like   = optional(list(object({ key = string, value = string })), [])
    }), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.selections) == 0 || var.plan.create
    error_message = "selections has ${length(var.selections)} entries with plan.create = false. Allowed: selections only when this module creates the plan."
  }

  validation {
    condition     = alltrue([for key in keys(var.selections) : can(regex("^[A-Za-z0-9_.-]{1,50}$", key))])
    error_message = "selections keys ${jsonencode([for key in keys(var.selections) : key if !can(regex("^[A-Za-z0-9_.-]{1,50}$", key))])} are invalid. Allowed: ^[A-Za-z0-9_.-]{1,50}$ (the key is the selection name)."
  }

  validation {
    condition = alltrue([
      for selection in values(var.selections) :
      length(selection.resources) > 0 || length(concat(selection.conditions.string_equals, selection.conditions.string_like, selection.conditions.string_not_equals, selection.conditions.string_not_like)) > 0
    ])
    error_message = "selections with nothing selected (not_resources alone is rejected): ${jsonencode([for key, selection in var.selections : key if !(length(selection.resources) > 0 || length(concat(selection.conditions.string_equals, selection.conditions.string_like, selection.conditions.string_not_equals, selection.conditions.string_not_like)) > 0)])}. Allowed: a non-empty resources or at least one condition."
  }

  validation {
    condition = alltrue([
      for selection in values(var.selections) :
      !contains(selection.resources, "*") || length(concat(selection.conditions.string_equals, selection.conditions.string_like, selection.conditions.string_not_equals, selection.conditions.string_not_like)) > 0
    ])
    error_message = "selections with resources \"*\" and no conditions: ${jsonencode([for key, selection in var.selections : key if contains(selection.resources, "*") && length(concat(selection.conditions.string_equals, selection.conditions.string_like, selection.conditions.string_not_equals, selection.conditions.string_not_like)) == 0])}. Allowed: \"*\" only with at least one tag condition (\"*\" alone selects every supported resource in the account and Region)."
  }

  validation {
    condition = alltrue(flatten([
      for selection in values(var.selections) : [
        for arn in setunion(selection.resources, selection.not_resources) :
        (arn == "*" || can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:", arn))) && !strcontains(substr(arn, 0, max(length(arn) - 1, 0)), "*")
      ]
    ]))
    error_message = "selections resources or not_resources entries ${jsonencode(flatten([for key, selection in var.selections : [for arn in setunion(selection.resources, selection.not_resources) : "${key}: ${arn}" if !((arn == "*" || can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:", arn))) && !strcontains(substr(arn, 0, max(length(arn) - 1, 0)), "*"))]]))} are invalid. Allowed: \"*\" or an ARN (arn:<partition>:<service>:...) with * only as the last character."
  }

  validation {
    condition = alltrue([
      for selection in values(var.selections) :
      length(setunion(selection.resources, selection.not_resources)) <= (anytrue([for arn in setunion(selection.resources, selection.not_resources) : strcontains(arn, "*")]) ? 30 : 500) &&
      length(concat(selection.conditions.string_equals, selection.conditions.string_like, selection.conditions.string_not_equals, selection.conditions.string_not_like)) <= 30
    ])
    error_message = "selections over the per-selection quotas: ${jsonencode({ for key, selection in var.selections : key => { arns = length(setunion(selection.resources, selection.not_resources)), conditions = length(concat(selection.conditions.string_equals, selection.conditions.string_like, selection.conditions.string_not_equals, selection.conditions.string_not_like)) } if !(length(setunion(selection.resources, selection.not_resources)) <= (anytrue([for arn in setunion(selection.resources, selection.not_resources) : strcontains(arn, "*")]) ? 30 : 500) && length(concat(selection.conditions.string_equals, selection.conditions.string_like, selection.conditions.string_not_equals, selection.conditions.string_not_like)) <= 30) })}. Allowed per selection: at most 500 ARNs in resources and not_resources, 30 when any ARN has a wildcard, and at most 30 conditions."
  }

  validation {
    condition = length(var.selections) <= 100 && length([
      for selection in values(var.selections) : selection
      if length(concat(selection.conditions.string_equals, selection.conditions.string_like, selection.conditions.string_not_equals, selection.conditions.string_not_like)) > 0
    ]) <= 10
    error_message = "selections has ${length(var.selections)} entries, ${length([for selection in values(var.selections) : selection if length(concat(selection.conditions.string_equals, selection.conditions.string_like, selection.conditions.string_not_equals, selection.conditions.string_not_like)) > 0])} with conditions. Allowed per plan: at most 100 selections and at most 10 with conditions."
  }

  validation {
    condition = alltrue(flatten([
      for selection in values(var.selections) : [
        for condition in concat(selection.conditions.string_equals, selection.conditions.string_like, selection.conditions.string_not_equals, selection.conditions.string_not_like) :
        startswith(condition.key, "aws:ResourceTag/") && length(condition.key) > length("aws:ResourceTag/")
      ]
    ]))
    error_message = "selections condition keys ${jsonencode(flatten([for key, selection in var.selections : [for condition in concat(selection.conditions.string_equals, selection.conditions.string_like, selection.conditions.string_not_equals, selection.conditions.string_not_like) : "${key}: ${condition.key}" if !(startswith(condition.key, "aws:ResourceTag/") && length(condition.key) > length("aws:ResourceTag/"))]]))} are invalid. Allowed: keys of the form aws:ResourceTag/<tag key>."
  }

  validation {
    condition = !anytrue(flatten([
      for selection in values(var.selections) : [
        for arn in setunion(selection.resources, selection.not_resources) : can(regex("^arn:aws[a-z-]*:(s3files|s3tables|s3vectors):", arn))
      ]
    ]))
    error_message = "selections name S3 Files, S3 Tables or S3 Vectors resources: ${jsonencode(flatten([for key, selection in var.selections : [for arn in setunion(selection.resources, selection.not_resources) : "${key}: ${arn}" if can(regex("^arn:aws[a-z-]*:(s3files|s3tables|s3vectors):", arn))]]))}. Allowed: none; these services are exempt from this module (see the README)."
  }
}

variable "role" {
  description = "Service role that AWS Backup assumes for backup jobs and restore testing. create = true (default) creates <application>-<environment>-<name>-backup through security/iam/role, with the AWS managed backup policy (plus the restore policy when restore_testing.create, and the S3 backup and restore policies when s3 = true) and an inline policy on kms_key_arn. create = false uses the role at arn, which the caller owns."
  type = object({
    create = optional(bool, true)
    arn    = optional(string)
    s3     = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.role.create ? var.role.arn == null : var.role.arn != null
    error_message = "role.create is ${var.role.create} and role.arn is ${jsonencode(var.role.arn)}. Allowed: create = true with arn = null, or create = false with an IAM role ARN."
  }

  validation {
    condition     = var.role.arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.role.arn))
    error_message = "role.arn is ${jsonencode(var.role.arn)}. Allowed: null or an IAM role ARN (arn:<partition>:iam::<account>:role/<path><name>)."
  }

  validation {
    condition     = var.role.create || !var.role.s3
    error_message = "role.s3 is true with role.create = false. Allowed: s3 only on a role this module creates; attach the S3 policies to your own role yourself."
  }
}

variable "restore_testing" {
  description = "Restore testing plan that restores recovery points on a schedule and deletes the restored resources. Off by default; it costs money and creates real resources. schedule is a cron(...) expression, required when create = true. include_vaults defaults to this module's vault. selections is keyed by name (^[a-z][a-z0-9_]{0,43}$, it also names the restore_jobs_failed_<key> alarm) and is required when create = true."
  type = object({
    create                = optional(bool, false)
    schedule              = optional(string)
    timezone              = optional(string, "Etc/UTC")
    start_window_hours    = optional(number, 24)
    algorithm             = optional(string, "LATEST_WITHIN_WINDOW")
    recovery_point_types  = optional(set(string), ["SNAPSHOT"])
    selection_window_days = optional(number, 30)
    include_vaults        = optional(set(string))
    exclude_vaults        = optional(set(string), [])
    selections = optional(map(object({
      protected_resource_type = string
      protected_resource_arns = optional(set(string), [])
      conditions = optional(object({
        string_equals     = optional(list(object({ key = string, value = string })), [])
        string_not_equals = optional(list(object({ key = string, value = string })), [])
      }), {})
      validation_window_hours    = optional(number)
      restore_metadata_overrides = optional(map(string), {})
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.restore_testing.create || can(regex("^cron\\(.+\\)$", var.restore_testing.schedule))
    error_message = "restore_testing.schedule is ${jsonencode(var.restore_testing.schedule)}. Allowed when restore_testing.create = true: a cron(...) expression."
  }

  validation {
    condition     = var.restore_testing.create ? length(var.restore_testing.selections) >= 1 && length(var.restore_testing.selections) <= 30 : length(var.restore_testing.selections) == 0
    error_message = "restore_testing has create = ${var.restore_testing.create} and ${length(var.restore_testing.selections)} selections. Allowed: 1 to 30 selections when create = true, none when create = false."
  }

  validation {
    condition     = alltrue([for key in keys(var.restore_testing.selections) : can(regex("^[a-z][a-z0-9_]{0,43}$", key))])
    error_message = "restore_testing.selections keys ${jsonencode([for key in keys(var.restore_testing.selections) : key if !can(regex("^[a-z][a-z0-9_]{0,43}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,43}$ (AWS allows ^[A-Za-z0-9_]{1,50}$; the key also names the restore_jobs_failed_<key> alarm, which must fit 64 characters)."
  }

  validation {
    condition     = var.restore_testing.include_vaults == null ? true : length(var.restore_testing.include_vaults) > 0 && alltrue([for arn in var.restore_testing.include_vaults : arn == "*" || can(regex("^arn:aws[a-z-]*:backup:[a-z0-9-]+:[0-9]{12}:backup-vault:[A-Za-z0-9_-]{2,50}$", arn))])
    error_message = "restore_testing.include_vaults is ${jsonencode(var.restore_testing.include_vaults)}. Allowed: null (this module's vault) or a non-empty set of Backup vault ARNs or \"*\"."
  }

  validation {
    condition     = alltrue([for arn in var.restore_testing.exclude_vaults : arn == "*" || can(regex("^arn:aws[a-z-]*:backup:[a-z0-9-]+:[0-9]{12}:backup-vault:[A-Za-z0-9_-]{2,50}$", arn))])
    error_message = "restore_testing.exclude_vaults is ${jsonencode(var.restore_testing.exclude_vaults)}. Allowed: Backup vault ARNs or \"*\"."
  }

  validation {
    condition     = contains(["LATEST_WITHIN_WINDOW", "RANDOM_WITHIN_WINDOW"], var.restore_testing.algorithm)
    error_message = "restore_testing.algorithm is \"${var.restore_testing.algorithm}\". Allowed values: LATEST_WITHIN_WINDOW, RANDOM_WITHIN_WINDOW."
  }

  validation {
    condition     = length(var.restore_testing.recovery_point_types) > 0 && alltrue([for type in var.restore_testing.recovery_point_types : contains(["SNAPSHOT", "CONTINUOUS"], type)])
    error_message = "restore_testing.recovery_point_types is ${jsonencode(var.restore_testing.recovery_point_types)}. Allowed: a non-empty set of SNAPSHOT, CONTINUOUS."
  }

  validation {
    condition     = var.restore_testing.start_window_hours >= 1 && var.restore_testing.start_window_hours <= 168 && floor(var.restore_testing.start_window_hours) == var.restore_testing.start_window_hours
    error_message = "restore_testing.start_window_hours is ${var.restore_testing.start_window_hours}. Allowed: a whole number of hours from 1 to 168."
  }

  validation {
    condition     = var.restore_testing.selection_window_days >= 1 && var.restore_testing.selection_window_days <= 365 && floor(var.restore_testing.selection_window_days) == var.restore_testing.selection_window_days
    error_message = "restore_testing.selection_window_days is ${var.restore_testing.selection_window_days}. Allowed: a whole number of days from 1 to 365."
  }

  validation {
    condition     = alltrue([for selection in values(var.restore_testing.selections) : contains(["Aurora", "DocumentDB", "DynamoDB", "EBS", "EC2", "EFS", "FSx", "Neptune", "RDS", "S3"], selection.protected_resource_type)])
    error_message = "restore_testing.selections protected_resource_type values ${jsonencode({ for key, selection in var.restore_testing.selections : key => selection.protected_resource_type if !contains(["Aurora", "DocumentDB", "DynamoDB", "EBS", "EC2", "EFS", "FSx", "Neptune", "RDS", "S3"], selection.protected_resource_type) })} are invalid. Allowed values: Aurora, DocumentDB, DynamoDB, EBS, EC2, EFS, FSx, Neptune, RDS, S3."
  }

  validation {
    condition = alltrue([
      for selection in values(var.restore_testing.selections) :
      selection.protected_resource_arns == toset(["*"]) ? length(concat(selection.conditions.string_equals, selection.conditions.string_not_equals)) > 0 : (
        length(selection.protected_resource_arns) >= 1 && length(selection.protected_resource_arns) <= 30 &&
        length(concat(selection.conditions.string_equals, selection.conditions.string_not_equals)) == 0 &&
        alltrue([for arn in selection.protected_resource_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:", arn)) && !strcontains(arn, "*")])
      )
    ])
    error_message = "restore_testing.selections with an invalid resource choice: ${jsonencode([for key, selection in var.restore_testing.selections : key if !(selection.protected_resource_arns == toset(["*"]) ? length(concat(selection.conditions.string_equals, selection.conditions.string_not_equals)) > 0 : (length(selection.protected_resource_arns) >= 1 && length(selection.protected_resource_arns) <= 30 && length(concat(selection.conditions.string_equals, selection.conditions.string_not_equals)) == 0 && alltrue([for arn in selection.protected_resource_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:", arn)) && !strcontains(arn, "*")])))])}. Allowed: 1 to 30 resource ARNs without wildcards and no conditions, or protected_resource_arns = [\"*\"] with at least one condition."
  }

  validation {
    condition = alltrue(flatten([
      for selection in values(var.restore_testing.selections) : [
        for condition in concat(selection.conditions.string_equals, selection.conditions.string_not_equals) :
        startswith(condition.key, "aws:ResourceTag/") && length(condition.key) > length("aws:ResourceTag/")
      ]
    ]))
    error_message = "restore_testing.selections condition keys ${jsonencode(flatten([for key, selection in var.restore_testing.selections : [for condition in concat(selection.conditions.string_equals, selection.conditions.string_not_equals) : "${key}: ${condition.key}" if !(startswith(condition.key, "aws:ResourceTag/") && length(condition.key) > length("aws:ResourceTag/"))]]))} are invalid. Allowed: keys of the form aws:ResourceTag/<tag key>."
  }

  validation {
    condition     = alltrue([for selection in values(var.restore_testing.selections) : selection.validation_window_hours == null ? true : selection.validation_window_hours >= 0 && selection.validation_window_hours <= 168 && floor(selection.validation_window_hours) == selection.validation_window_hours])
    error_message = "restore_testing.selections validation_window_hours values ${jsonencode({ for key, selection in var.restore_testing.selections : key => selection.validation_window_hours if selection.validation_window_hours == null ? false : !(selection.validation_window_hours >= 0 && selection.validation_window_hours <= 168 && floor(selection.validation_window_hours) == selection.validation_window_hours) })} are invalid. Allowed: null or a whole number of hours from 0 to 168 (0 deletes the restored resource as soon as the restore completes)."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. thresholds overrides the default threshold (1) per key. Keys: backup_jobs_failed, backup_jobs_expired, recovery_points_expired, recovery_points_partial, copy_jobs_failed_<copy key> per copy key, restore_jobs_failed_<selection key> per restore testing selection."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn is ${jsonencode(var.alarms.sns_topic_arn)}. Allowed: null or an SNS topic ARN (arn:<partition>:sns:<region>:<account>:<topic>)."
  }

  validation {
    condition = alltrue([
      for key in setunion(var.alarms.disabled, keys(var.alarms.thresholds)) : contains(concat(
        ["backup_jobs_failed", "backup_jobs_expired", "recovery_points_expired", "recovery_points_partial"],
        var.plan.create ? flatten([for rule in values(var.plan.rules) : [for copy_key in keys(rule.copy_actions) : "copy_jobs_failed_${copy_key}"]]) : [],
        var.restore_testing.create ? [for selection_key in keys(var.restore_testing.selections) : "restore_jobs_failed_${selection_key}"] : [],
      ), key)
    ])
    error_message = "alarms.disabled or alarms.thresholds name unknown keys: ${jsonencode([for key in setunion(var.alarms.disabled, keys(var.alarms.thresholds)) : key if !contains(concat(["backup_jobs_failed", "backup_jobs_expired", "recovery_points_expired", "recovery_points_partial"], var.plan.create ? flatten([for rule in values(var.plan.rules) : [for copy_key in keys(rule.copy_actions) : "copy_jobs_failed_${copy_key}"]]) : [], var.restore_testing.create ? [for selection_key in keys(var.restore_testing.selections) : "restore_jobs_failed_${selection_key}"] : []), key)])}. Allowed: backup_jobs_failed, backup_jobs_expired, recovery_points_expired, recovery_points_partial, copy_jobs_failed_<copy key> for each plan copy key, restore_jobs_failed_<selection key> for each restore testing selection."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : value >= 0])
    error_message = "alarms.thresholds ${jsonencode(var.alarms.thresholds)} has negative values. Allowed: numbers >= 0 (counts of jobs or recovery points per hour)."
  }
}
