variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new vault. AWS keeps the old one while it has backups."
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

variable "encryption" {
  description = "Encryption of the vault: customer_key uses kms_key_arn, aws_key uses the key of AWS. A change makes a new vault. With existing_vault, the key of that vault, so that the role may use it."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the vault. Needed with encryption customer_key. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = !(true) || (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed with encryption customer_key, and must be left out with aws_key."
  }
}

variable "existing_vault" {
  description = "A vault that exists already, as { arn }, in the same account and Region. The module then makes no vault, and vault settings do not work here."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.existing_vault == null ? true : can(regex("^arn:aws[a-z-]*:backup:[a-z0-9-]+:[0-9]{12}:backup-vault:[A-Za-z0-9_-]{2,50}$", var.existing_vault.arn))
    error_message = "existing_vault.arn must be the ARN of a backup vault. Got \"${try(coalesce(var.existing_vault.arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.existing_vault == null || var.lock == null && length(var.accept_copies_from) == 0 && !var.force_delete
    error_message = "With existing_vault, leave out lock, accept_copies_from and force_delete. They belong to the call that makes the vault."
  }
}

variable "plans" {
  description = "What to back up and when, by a name. schedules: every day (default), hour, week, month or year, at a time such as 03:00 (default), keep_days (35), and cold_after_days for cheap storage, at least 90 days before the end. on_weekday (SUN), on_day (1) and in_month (1) choose the day, or cron sets everything. Two schedules of a plan must not overlap between at and at + start_within_minutes (480), or AWS makes only the backup with the longer keep_days. continuous lets you go back to any second, for at most 35 days. With include_s3 it is on for one schedule of each plan, the one with the longest keep_days that can do it, because buckets have no other way; false turns it off. AWS Backup then owns the automatic backups of RDS and Aurora in this plan: give them a plan of their own. copy_to makes copies in other vaults, by a label: vault_arn, keep_days and cold_after_days. resources: tags, which must all match, and arns, or both together. tags_like is the same with * in the value, such as { Backup = \"daily*\" }. except leaves out ARNs, and except_tags and except_tags_like those with one of these values."
  type = map(object({
    schedules = optional(map(object({
      every                 = optional(string, "day")
      at                    = optional(string, "03:00")
      on_weekday            = optional(string, "SUN")
      on_day                = optional(number, 1)
      in_month              = optional(number, 1)
      cron                  = optional(string, null)
      keep_days             = optional(number, 35)
      cold_after_days       = optional(number, null)
      continuous            = optional(bool, null)
      air_gapped            = optional(bool, false)
      start_within_minutes  = optional(number, 480)
      finish_within_minutes = optional(number, 10080)
      tags                  = optional(map(string), {})
      copy_to = optional(map(object({
        vault_arn       = string
        keep_days       = optional(number, null)
        cold_after_days = optional(number, null)
      })), {})
    })), { daily = {} })
    resources = object({
      tags             = optional(map(string), {})
      tags_like        = optional(map(string), {})
      arns             = optional(list(string), [])
      except           = optional(list(string), [])
      except_tags      = optional(map(string), {})
      except_tags_like = optional(map(string), {})
    })
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.plans : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length(value.schedules) == 0 || length([for name in keys(value.schedules) : name if !can(regex("^[a-z][a-z0-9_-]{0,49}$", name))]) > 0]) == 0
    error_message = "plans and schedules names must start with a lowercase letter and have only lowercase letters, digits, _ and -, and a plan needs a schedule. Invalid keys: ${join(", ", [for key, value in var.plans : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length(value.schedules) == 0 || length([for name in keys(value.schedules) : name if !can(regex("^[a-z][a-z0-9_-]{0,49}$", name))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.plans : key if length(value.resources.tags) + length(value.resources.tags_like) + length(value.resources.arns) == 0]) == 0
    error_message = "plans[*].resources needs tags, tags_like or arns. Invalid keys: ${join(", ", [for key, value in var.plans : key if length(value.resources.tags) + length(value.resources.tags_like) + length(value.resources.arns) == 0])}."
  }

  validation {
    condition     = length([for key, value in var.plans : key if !alltrue(flatten([for tags in [value.resources.tags_like, value.resources.except_tags_like] : [for text in values(tags) : try(strcontains(text, "*"), false)]]))]) == 0
    error_message = "plans[*].resources.tags_like and except_tags_like need a * in each value, such as daily*. For an exact value use tags or except_tags. Invalid keys: ${join(", ", [for key, value in var.plans : key if !alltrue(flatten([for tags in [value.resources.tags_like, value.resources.except_tags_like] : [for text in values(tags) : try(strcontains(text, "*"), false)]]))])}."
  }

  validation {
    condition     = length([for key, value in var.plans : key if length([for arn in concat(value.resources.arns, value.resources.except) : arn if !can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:.+$", arn))]) > 0 || contains(value.resources.arns, "*")]) == 0
    error_message = "plans[*].resources.arns and except must be ARNs. * is allowed at the end of an ARN. For everything use a tag. Invalid keys: ${join(", ", [for key, value in var.plans : key if length([for arn in concat(value.resources.arns, value.resources.except) : arn if !can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:.+$", arn))]) > 0 || contains(value.resources.arns, "*")])}."
  }

  validation {
    condition     = length([for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if !contains(["hour", "day", "week", "month", "year"], schedule.every) || !can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", schedule.at)) || !contains(["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"], schedule.on_weekday) || schedule.on_day < 1 || schedule.on_day > 28 || schedule.in_month < 1 || schedule.in_month > 12]) > 0]) == 0
    error_message = "plans[*].schedules: every must be hour, day, week, month or year, at a time such as 03:00, on_weekday MON to SUN, on_day from 1 to 28, and in_month from 1 to 12. Invalid keys: ${join(", ", [for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if !contains(["hour", "day", "week", "month", "year"], schedule.every) || !can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", schedule.at)) || !contains(["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"], schedule.on_weekday) || schedule.on_day < 1 || schedule.on_day > 28 || schedule.in_month < 1 || schedule.in_month > 12]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if schedule.cron == null ? false : !can(regex("^cron[(].+[)]$", schedule.cron))]) > 0]) == 0
    error_message = "plans[*].schedules[*].cron must be cron(...), such as cron(0 5 ? * * *). Invalid keys: ${join(", ", [for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if schedule.cron == null ? false : !can(regex("^cron[(].+[)]$", schedule.cron))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if schedule.keep_days < 1 || schedule.keep_days > 36500 || floor(schedule.keep_days) != schedule.keep_days || (schedule.cold_after_days == null ? false : schedule.cold_after_days < 1 || schedule.keep_days < schedule.cold_after_days + 90)]) > 0]) == 0
    error_message = "plans[*].schedules[*].keep_days must be from 1 to 36500, and at least 90 more than cold_after_days. Invalid keys: ${join(", ", [for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if schedule.keep_days < 1 || schedule.keep_days > 36500 || floor(schedule.keep_days) != schedule.keep_days || (schedule.cold_after_days == null ? false : schedule.cold_after_days < 1 || schedule.keep_days < schedule.cold_after_days + 90)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if coalesce(schedule.continuous, false) && (schedule.keep_days > 35 || schedule.cold_after_days != null)]) > 0]) == 0
    error_message = "plans[*].schedules with continuous can keep at most 35 days, and have no cold_after_days. Invalid keys: ${join(", ", [for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if coalesce(schedule.continuous, false) && (schedule.keep_days > 35 || schedule.cold_after_days != null)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if schedule.air_gapped && var.air_gapped_vault == null]) > 0]) == 0
    error_message = "plans[*].schedules with air_gapped need air_gapped_vault. Invalid keys: ${join(", ", [for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if schedule.air_gapped && var.air_gapped_vault == null]) > 0])}."
  }

  validation {
    condition     = var.air_gapped_vault == null ? true : length([for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if schedule.air_gapped && (schedule.keep_days < var.air_gapped_vault.min_days || schedule.keep_days > var.air_gapped_vault.max_days)]) > 0]) == 0
    error_message = "plans[*].schedules[*].keep_days does not fit air_gapped_vault: AWS would copy nothing there. Invalid keys: ${var.air_gapped_vault == null ? "" : join(", ", [for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if schedule.air_gapped && (schedule.keep_days < var.air_gapped_vault.min_days || schedule.keep_days > var.air_gapped_vault.max_days)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if schedule.start_within_minutes < 60 || schedule.finish_within_minutes < schedule.start_within_minutes + 60]) > 0]) == 0
    error_message = "plans[*].schedules[*].start_within_minutes must be 60 or more, and finish_within_minutes at least 60 more. Invalid keys: ${join(", ", [for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if schedule.start_within_minutes < 60 || schedule.finish_within_minutes < schedule.start_within_minutes + 60]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.plans : key if length(flatten([for schedule in values(value.schedules) : [for copy in values(schedule.copy_to) : copy if !can(regex("^arn:aws[a-z-]*:backup:[a-z0-9-]+:[0-9]{12}:backup-vault:[A-Za-z0-9_-]{2,50}$", copy.vault_arn)) || !try(copy.cold_after_days == null ? true : (copy.keep_days == null ? schedule.keep_days : copy.keep_days) >= copy.cold_after_days + 90, false)]])) > 0]) == 0
    error_message = "plans[*].schedules[*].copy_to needs the ARN of a vault, and keep_days at least 90 more than cold_after_days. Invalid keys: ${join(", ", [for key, value in var.plans : key if length(flatten([for schedule in values(value.schedules) : [for copy in values(schedule.copy_to) : copy if !can(regex("^arn:aws[a-z-]*:backup:[a-z0-9-]+:[0-9]{12}:backup-vault:[A-Za-z0-9_-]{2,50}$", copy.vault_arn)) || !try(copy.cold_after_days == null ? true : (copy.keep_days == null ? schedule.keep_days : copy.keep_days) >= copy.cold_after_days + 90, false)]])) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.plans : key if var.lock == null ? false : length([for schedule in values(value.schedules) : schedule if try(schedule.keep_days < var.lock.min_days, false) || try(schedule.keep_days > var.lock.max_days, false)]) > 0]) == 0
    error_message = "plans[*].schedules[*].keep_days does not fit lock: every backup would fail. Invalid keys: ${join(", ", [for key, value in var.plans : key if var.lock == null ? false : length([for schedule in values(value.schedules) : schedule if try(schedule.keep_days < var.lock.min_days, false) || try(schedule.keep_days > var.lock.max_days, false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if length(schedule.tags) > 6]) > 0]) == 0
    error_message = "plans[*].schedules[*].tags allows at most 6 entries (AWS takes 10 for a backup and the module adds 4). Invalid keys: ${join(", ", [for key, value in var.plans : key if length([for schedule in values(value.schedules) : schedule if length(schedule.tags) > 6]) > 0])}."
  }

  validation {
    condition     = var.include_s3 || var.role != null || length(var.managed_policy_arns) > 0 || length([for key, value in var.plans : key if length([for arn in value.resources.arns : arn if can(regex("^arn:aws[a-z-]*:s3:", arn))]) > 0]) == 0
    error_message = "plans[*].resources.arns with buckets need include_s3 = true: without it the role has no right on buckets, and every backup fails. Keys with buckets: ${join(", ", [for key, value in var.plans : key if length([for arn in value.resources.arns : arn if can(regex("^arn:aws[a-z-]*:s3:", arn))]) > 0])}."
  }
}

variable "timezone" {
  description = "Time zone of every at, such as Europe/Berlin."
  type        = string
  default     = "Etc/UTC"
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z_]+(/[A-Za-z0-9_+-]+)*$", var.timezone))
    error_message = "timezone must be a name such as Etc/UTC or Europe/Berlin. Got \"${var.timezone}\"."
  }
}

variable "lock" {
  description = "Nobody can delete a backup of the vault before its end, also not an administrator. mode governance (default) can be removed by a person with the right to do so. mode compliance can NEVER be removed after grace_days, also not by AWS, and needs cannot_be_undone = true. min_days and max_days limit how long backups may be kept."
  type = object({
    mode             = optional(string, "governance")
    min_days         = optional(number, null)
    max_days         = optional(number, null)
    grace_days       = optional(number, 3)
    cannot_be_undone = optional(bool, false)
  })
  default = null

  validation {
    condition     = try(var.lock == null ? true : contains(["governance", "compliance"], var.lock.mode) && var.lock.grace_days >= 3 && var.lock.grace_days <= 36500, false)
    error_message = "lock.mode must be governance or compliance, and grace_days from 3 to 36500."
  }

  validation {
    condition     = try(var.lock == null ? true : var.lock.mode == "governance" || var.lock.cannot_be_undone, false)
    error_message = "lock with mode compliance can never be removed after grace_days, and the backups cost money until their end. Set cannot_be_undone = true if you want that."
  }

  validation {
    condition     = try(var.lock == null ? true : (var.lock.min_days == null ? true : var.lock.min_days >= 1) && (var.lock.max_days == null ? true : var.lock.max_days >= (var.lock.min_days == null ? 1 : var.lock.min_days)), false)
    error_message = "lock.min_days must be 1 or more, and max_days not less than min_days."
  }
}

variable "stop_manual_deletion" {
  description = "A policy of the vault that stops people from deleting backups or making them end earlier. AWS Backup still deletes them at their end. may_delete names exceptions."
  type        = bool
  default     = true
  nullable    = false
}

variable "may_delete" {
  description = "ARNs of roles that may delete backups by hand while stop_manual_deletion is on."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.may_delete : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/.+$", arn))])
    error_message = "may_delete must be ARNs of IAM roles or users."
  }
}

variable "accept_copies_from" {
  description = "Who may copy backups into this vault from another account, by a label: account_id, or organization_id for all accounts of the organization. Copies between accounts need cross_account_backup of account-settings/backup."
  type = map(object({
    account_id      = optional(string, null)
    organization_id = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.accept_copies_from : key if(value.account_id == null) == (value.organization_id == null) || !try(value.account_id == null ? true : can(regex("^[0-9]{12}$", value.account_id)), false) || !try(value.organization_id == null ? true : can(regex("^o-[a-z0-9]{10,32}$", value.organization_id)), false) || !can(regex("^[a-z][a-z0-9-]*$", key))]) == 0
    error_message = "accept_copies_from needs exactly one of account_id (12 digits) and organization_id (o-...). Invalid keys: ${join(", ", [for key, value in var.accept_copies_from : key if(value.account_id == null) == (value.organization_id == null) || !try(value.account_id == null ? true : can(regex("^[0-9]{12}$", value.account_id)), false) || !try(value.organization_id == null ? true : can(regex("^o-[a-z0-9]{10,32}$", value.organization_id)), false) || !can(regex("^[a-z][a-z0-9-]*$", key))])}."
  }
}

variable "air_gapped_vault" {
  description = "A second vault that is always locked and separate from your account, against ransomware, for schedules with air_gapped = true. min_days (7) and max_days (35) are the limits for keep_days there. It cannot be deleted while it has backups. kms_key = { arn } encrypts it with your key, best one of another account; null uses a key that AWS owns, which AWS recommends. The key can never be changed: another one makes a new vault."
  type = object({
    min_days = optional(number, 7)
    max_days = optional(number, 35)
    kms_key  = optional(object({ arn = string }))
  })
  default = null

  validation {
    condition     = try(var.air_gapped_vault == null ? true : var.air_gapped_vault.min_days >= 7 && var.air_gapped_vault.max_days >= var.air_gapped_vault.min_days && var.air_gapped_vault.max_days <= 36500, false)
    error_message = "air_gapped_vault.min_days must be 7 or more, and max_days not less, at most 36500."
  }

  validation {
    condition     = try(var.air_gapped_vault.kms_key, null) == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.air_gapped_vault.kms_key.arn))
    error_message = "air_gapped_vault.kms_key.arn must be the ARN of a KMS key, not an alias."
  }
}

variable "legal_holds" {
  description = "Legal holds, by a label: nobody can delete the backups that exist now, and they do not end, until the entry is taken away. description says why, title is the name of the hold. By default a hold takes all backups of the vault. vault_names chooses other vaults, resource_arns the backups of these resources in every vault, and made_between = { from, to } only backups from these days (UTC), such as 2026-01-31, today not included. A later backup and a continuous one are never held. A change makes a new hold, and then releases the old one."
  type = map(object({
    description   = string
    title         = optional(string, null)
    vault_names   = optional(set(string), [])
    resource_arns = optional(set(string), [])
    made_between  = optional(object({ from = string, to = string }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.legal_holds : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length(value.description) < 1 || length(value.description) > 280 || (value.title == null ? false : length(trimspace(value.title)) == 0)]) == 0
    error_message = "legal_holds keys must start with a lowercase letter and have only lowercase letters, digits and -, description must have 1 to 280 characters, and title must not be empty. Invalid keys: ${join(", ", [for key, value in var.legal_holds : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length(value.description) < 1 || length(value.description) > 280 || (value.title == null ? false : length(trimspace(value.title)) == 0)])}."
  }

  validation {
    condition     = length([for key, value in var.legal_holds : key if length(value.vault_names) > 0 && length(value.resource_arns) > 0]) == 0
    error_message = "legal_holds take vault_names or resource_arns, not both. Invalid keys: ${join(", ", [for key, value in var.legal_holds : key if length(value.vault_names) > 0 && length(value.resource_arns) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.legal_holds : key if !alltrue([for name in value.vault_names : can(regex("^[A-Za-z0-9_-]{2,50}$", name))]) || !alltrue([for arn in value.resource_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[^*]+$", arn))])]) == 0
    error_message = "legal_holds[*].vault_names must be names of vaults, not ARNs, and resource_arns ARNs of resources without *. Invalid keys: ${join(", ", [for key, value in var.legal_holds : key if !alltrue([for name in value.vault_names : can(regex("^[A-Za-z0-9_-]{2,50}$", name))]) || !alltrue([for arn in value.resource_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[^*]+$", arn))])])}."
  }

  validation {
    condition     = length([for key, value in var.legal_holds : key if value.made_between == null ? false : !can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", value.made_between.from)) || !can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", value.made_between.to)) || try(timecmp("${value.made_between.from}T00:00:00Z", "${value.made_between.to}T23:59:59Z") >= 0, true)]) == 0
    error_message = "legal_holds[*].made_between needs from and to as real days such as 2026-01-31, and from not after to. Invalid keys: ${join(", ", [for key, value in var.legal_holds : key if value.made_between == null ? false : !can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", value.made_between.from)) || !can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", value.made_between.to)) || try(timecmp("${value.made_between.from}T00:00:00Z", "${value.made_between.to}T23:59:59Z") >= 0, true)])}."
  }

  validation {
    condition     = length([for key, value in var.legal_holds : key if value.made_between == null ? false : try(timecmp("${value.made_between.to}T23:59:59Z", plantimestamp()) >= 0, false)]) == 0
    error_message = "legal_holds[*].made_between.to must be yesterday or earlier (UTC): AWS takes no time in the future. Invalid keys: ${join(", ", [for key, value in var.legal_holds : key if value.made_between == null ? false : try(timecmp("${value.made_between.to}T23:59:59Z", plantimestamp()) >= 0, false)])}."
  }

  validation {
    condition     = length(var.legal_holds) <= 50
    error_message = "legal_holds has ${length(var.legal_holds)} entries. AWS allows 50 active holds for each account."
  }
}

variable "restore_tests" {
  description = "Tests that restore a backup by themselves, check it and delete the copy, by a name. PAID for each resource that is tested, for the restored GB, and like the real resource while the copy runs. resource_type such as Aurora, DynamoDB, EBS, EC2, EFS, RDS or S3; every week (default), day or month, at, on_weekday and on_day; arns (all by default), or tags, which must all match, and except_tags; from_last_days (30); keep_hours (1) before it is deleted; continuous (true), which also takes continuous backups; and settings, such as the subnet group of a database."
  type = map(object({
    resource_type  = string
    every          = optional(string, "week")
    at             = optional(string, "05:00")
    on_weekday     = optional(string, "SUN")
    on_day         = optional(number, 1)
    arns           = optional(list(string), ["*"])
    tags           = optional(map(string), {})
    except_tags    = optional(map(string), {})
    from_last_days = optional(number, 30)
    keep_hours     = optional(number, 1)
    continuous     = optional(bool, true)
    settings       = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.restore_tests : key if !can(regex("^[a-z][a-z0-9_]*$", key)) || !contains(["Aurora", "DocumentDB", "DynamoDB", "EBS", "EC2", "EFS", "FSx", "Neptune", "RDS", "S3"], value.resource_type)]) == 0
    error_message = "restore_tests names must have only lowercase letters, digits and _, and resource_type must be Aurora, DocumentDB, DynamoDB, EBS, EC2, EFS, FSx, Neptune, RDS or S3. Invalid keys: ${join(", ", [for key, value in var.restore_tests : key if !can(regex("^[a-z][a-z0-9_]*$", key)) || !contains(["Aurora", "DocumentDB", "DynamoDB", "EBS", "EC2", "EFS", "FSx", "Neptune", "RDS", "S3"], value.resource_type)])}."
  }

  validation {
    condition     = length([for key, value in var.restore_tests : key if !contains(["day", "week", "month"], value.every) || !can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", value.at)) || !contains(["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"], value.on_weekday) || value.on_day < 1 || value.on_day > 28 || value.from_last_days < 1 || value.from_last_days > 365 || value.keep_hours < 0 || value.keep_hours > 168 || length(value.arns) == 0]) == 0
    error_message = "restore_tests: every must be day, week or month, at a time such as 05:00, on_day from 1 to 28, from_last_days from 1 to 365, keep_hours from 0 to 168, and arns not empty. Invalid keys: ${join(", ", [for key, value in var.restore_tests : key if !contains(["day", "week", "month"], value.every) || !can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", value.at)) || !contains(["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"], value.on_weekday) || value.on_day < 1 || value.on_day > 28 || value.from_last_days < 1 || value.from_last_days > 365 || value.keep_hours < 0 || value.keep_hours > 168 || length(value.arns) == 0])}."
  }

  validation {
    condition     = length([for key, value in var.restore_tests : key if length(value.arns) > 30 || (length(value.tags) + length(value.except_tags) > 0 && (length(value.arns) != 1 || !contains(value.arns, "*")))]) == 0
    error_message = "restore_tests take either arns, at most 30, or tags and except_tags. Invalid keys: ${join(", ", [for key, value in var.restore_tests : key if length(value.arns) > 30 || (length(value.tags) + length(value.except_tags) > 0 && (length(value.arns) != 1 || !contains(value.arns, "*")))])}."
  }

  validation {
    condition     = var.include_s3 || var.role != null || length(var.managed_policy_arns) > 0 || length([for key, value in var.restore_tests : key if value.resource_type == "S3"]) == 0
    error_message = "restore_tests with resource_type S3 need include_s3 = true: without it the role has no right on buckets, and every test fails. Keys with S3: ${join(", ", [for key, value in var.restore_tests : key if value.resource_type == "S3"])}."
  }
}

variable "reports" {
  description = "Daily reports in a bucket: bucket_name (this bucket needs a policy for reports_role_arn, see the README), prefix, formats CSV or JSON, and about: backups, copies, restores, and with audit also compliance. In the management account of the organization, or one with delegated rights, accounts (IDs, or ROOT for all) and organization_units add other accounts. regions adds other Regions, * for all. compliance is always about this account and Region only."
  type = object({
    bucket_name = string
    prefix      = optional(string, null)
    formats     = optional(set(string), ["CSV"])
    about       = optional(set(string), ["backups", "copies", "restores"])

    accounts           = optional(set(string), [])
    organization_units = optional(set(string), [])
    regions            = optional(set(string), [])
  })
  default = null

  validation {
    condition     = try(var.reports == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.reports.bucket_name)) && length(var.reports.formats) > 0 && length(setsubtract(var.reports.formats, ["CSV", "JSON"])) == 0 && length(var.reports.about) > 0 && length(setsubtract(var.reports.about, ["backups", "copies", "restores", "compliance"])) == 0, false)
    error_message = "reports needs bucket_name, formats CSV or JSON, and about backups, copies, restores or compliance."
  }

  validation {
    condition     = try(var.reports == null ? true : !contains(var.reports.about, "compliance"), false) || var.audit != null
    error_message = "reports about compliance need audit."
  }

  validation {
    condition     = try(var.reports == null ? true : alltrue([for account in var.reports.accounts : can(regex("^([0-9]{12}|ROOT)$", account))]) && alltrue([for unit in var.reports.organization_units : can(regex("^ou-[0-9a-z]{4,32}-[a-z0-9]{8,32}$", unit))]) && alltrue([for region in var.reports.regions : can(regex("^([a-z]{2}(-[a-z]+)+-[0-9]|[*])$", region))]), false)
    error_message = "reports.accounts must be IDs with 12 digits or ROOT, organization_units look like ou-ab12-c3d4e5f6, and regions are names such as eu-west-1, or *."
  }

  validation {
    condition     = try(var.reports == null ? true : !contains(var.reports.formats, "JSON") || (length(var.reports.regions) <= 1 && !contains(var.reports.regions, "*")), false)
    error_message = "reports about more than one Region can only be CSV."
  }
}

variable "audit" {
  description = "Checks every day if your backups follow the rules. Needs AWS Config in the Region, and is PAID for each check. keep_days (35) is the shortest time, last_backup_hours (24) the oldest age of the newest backup. in_a_plan, encrypted, no_manual_deletion, locked, other_region and other_account turn on single checks. By default they look at every resource of the account: only_tags, one tag, or only_types, such as [\"RDS\", \"S3\"], limits last_backup_hours, in_a_plan, locked, other_region and other_account."
  type = object({
    keep_days          = optional(number, 35)
    last_backup_hours  = optional(number, 24)
    in_a_plan          = optional(bool, true)
    encrypted          = optional(bool, true)
    no_manual_deletion = optional(bool, true)
    locked             = optional(bool, false)
    other_region       = optional(bool, false)
    other_account      = optional(bool, false)
    only_tags          = optional(map(string), {})
    only_types         = optional(set(string), [])
  })
  default = null

  validation {
    condition     = try(var.audit == null ? true : var.audit.keep_days >= 1 && var.audit.last_backup_hours >= 1 && var.audit.last_backup_hours <= 744, false)
    error_message = "audit.keep_days must be 1 or more, and last_backup_hours from 1 to 744."
  }

  validation {
    condition     = try(var.audit == null ? true : length(var.audit.only_tags) <= 1 && (length(var.audit.only_tags) == 0 || length(var.audit.only_types) == 0) && alltrue([for value in values(var.audit.only_tags) : length(value) > 0]) && alltrue([for type in var.audit.only_types : can(regex("^[A-Za-z][A-Za-z0-9 ]+$", type))]), false)
    error_message = "audit takes one tag with a value in only_tags, or only_types such as RDS and S3, and not both."
  }
}

variable "role" {
  description = "Your own role for the backups, as { arn }. It must trust backup.amazonaws.com. By default the module makes one with the policies of AWS for backups."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role. Got \"${try(coalesce(var.role.arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.role == null || length(var.managed_policy_arns) == 0 && var.permissions_boundary_arn == null && !var.include_s3
    error_message = "managed_policy_arns, permissions_boundary_arn and include_s3 belong to the role of the module. Leave them out together with role."
  }
}

variable "include_s3" {
  description = "Let the role of the module back up S3 buckets, and restore them with restore_tests. It also turns on continuous backups in each plan, see plans. Needed as soon as a plan has a bucket, also by a tag, by backup of storage/s3/standard or inside an EKS cluster. The role may then read every bucket of the account. Buckets also need versioning."
  type        = bool
  default     = false
  nullable    = false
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
  description = "ARN of a policy that limits the role of the module. Null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "windows_vss" {
  description = "Consistent backups of Windows servers on EC2, with their applications. Each server needs the SSM agent, the VSS components and the policy AWSEC2VssSnapshotPolicy in its role. Without them AWS makes a normal backup and does not fail."
  type        = bool
  default     = false
  nullable    = false
}

variable "malware_scan" {
  description = "Let GuardDuty look for malware in new backups. PAID by size. scanner_role_arn is a role for GuardDuty, resource_types EBS, EC2, S3 or ALL, and full = true scans everything each time in place of only what changed."
  type = object({
    scanner_role_arn = string
    resource_types   = optional(set(string), ["ALL"])
    full             = optional(bool, false)
  })
  default = null

  validation {
    condition     = try(var.malware_scan == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.malware_scan.scanner_role_arn)) && length(var.malware_scan.resource_types) > 0 && length(setsubtract(var.malware_scan.resource_types, ["EBS", "EC2", "S3", "ALL"])) == 0, false)
    error_message = "malware_scan needs the ARN of a role in scanner_role_arn, and resource_types EBS, EC2, S3 or ALL."
  }
}

variable "force_delete" {
  description = "Delete the vault with all its backups when it is destroyed. With false, AWS refuses while it has any."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.force_delete || var.lock == null
    error_message = "force_delete does not work with lock."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: failed_backups, late_backups, failed_deletions and incomplete_backups, failed_copies_<plan>_<schedule>_<label> for each copy_to, and failed_restore_<name> for each restore test. Each fires at 1 in an hour."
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
    error_message = "alarms.sns_topic_arn must be null or the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds have unknown keys: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys))}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = length([for key, value in var.alarms.thresholds : key if try(value <= 0, true)]) == 0
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if try(value <= 0, true)])}."
  }
}

variable "alerts" {
  description = "Messages to an SNS topic, by a label, off by default. events: backup_failed, copy_failed and vault_changed, when somebody changes or deletes the vault. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["backup_failed", "copy_failed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-backup-${key}") > 64]) == 0
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-backup-<key> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-backup-${key}") > 64])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))]) == 0
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["backup_failed", "copy_failed", "vault_changed"])) > 0]) == 0
    error_message = "alerts[*].events must be backup_failed, copy_failed or vault_changed. Invalid keys: ${join(", ", [for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["backup_failed", "copy_failed", "vault_changed"])) > 0])}."
  }
}
