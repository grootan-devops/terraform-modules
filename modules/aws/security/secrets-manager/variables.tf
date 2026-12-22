variable "application" {
  description = "Application label. First part of the secret name <application>-<environment>-<name> and the Application tag. Letters, digits and / _ + = . @ - only."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9A-Za-z/_+=.@-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and / _ + = . @ - (the secret name character set). Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Component name. Last part of the secret name <application>-<environment>-<name>. Letters, digits and / _ + = . @ - only. The rendered name is at most 256 characters (it is also the Name tag value). Changing it replaces the secret."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9A-Za-z/_+=.@-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and / _ + = . @ - (the secret name character set). Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 256
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 256 (the Name tag value limit; the secret name limit is 512)."
  }
}

variable "tags" {
  description = "Additional tags for the secret. At most 46 distinct keys counting the 4 governance tags; keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -; keys must not start with aws:. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} distinct keys with the 4 governance tags. Allowed: at most 46 (AWS allows 50 tags per secret; leave room for the stack's default_tags)."
  }

  validation {
    condition = alltrue([
      for key, value in var.tags :
      can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)) && !startswith(lower(key), "aws:")
    ])
    error_message = "tags keys must be 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -, and keys must not start with aws:. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)) && !startswith(lower(key), "aws:"))])}."
  }
}

variable "kms_key_arn" {
  description = "ARN (or key ID) of the customer managed KMS key that encrypts every version of the secret. Required. Must be enabled, symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT) and in the caller's account. The secret's kms_key_id is set to the key ARN read back from KMS. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "secret" {
  description = "Secret settings. description: at most 2048 characters (null sets none). recovery_window_in_days: days Secrets Manager waits before deleting the secret, 0 (delete at once, no recovery) or 7 to 30; default 30."
  type = object({
    description             = optional(string, null)
    recovery_window_in_days = optional(number, 30)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.secret.description == null ? true : length(var.secret.description) <= 2048
    error_message = "secret.description is ${var.secret.description == null ? 0 : length(var.secret.description)} characters. Allowed: at most 2048."
  }

  validation {
    condition     = var.secret.recovery_window_in_days == 0 || (var.secret.recovery_window_in_days >= 7 && var.secret.recovery_window_in_days <= 30 && floor(var.secret.recovery_window_in_days) == var.secret.recovery_window_in_days)
    error_message = "secret.recovery_window_in_days is ${var.secret.recovery_window_in_days}. Allowed: 0 (delete without recovery) or a whole number from 7 to 30."
  }
}

variable "secret_string_wo" {
  description = "Secret value, write-only: sent to Secrets Manager and never stored in plan or state. Ephemeral and sensitive. Pass it from an ephemeral source (an ephemeral resource or ephemeral variable), never from a resource attribute, a tfvars file or a plain variable. At least 1 character and at most 65,536 bytes in UTF-8 (a character outside ASCII takes 2 to 4 bytes). Set together with secret_string_wo_version, and pass it on every plan while the counter is set. null writes no value."
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true

  # The byte length is read from the Base64 form: 3 bytes per 4 characters, less one per = pad.
  validation {
    condition     = var.secret_string_wo == null ? true : length(var.secret_string_wo) >= 1 && length(base64encode(var.secret_string_wo)) / 4 * 3 - length(regexall("=", base64encode(var.secret_string_wo))) <= 65536
    error_message = "secret_string_wo must be at least 1 character and at most 65,536 bytes in UTF-8 (the Secrets Manager secret value limit). The value is not shown."
  }
}

variable "secret_string_wo_version" {
  description = "Integer counter for secret_string_wo. Set if and only if secret_string_wo is set. Terraform cannot see the write-only value, so bump the counter to write a new value: a change replaces the version resource and makes the new value AWSCURRENT. Use a literal or another value known at plan. With rotation on, keep it fixed after the first apply; a bump overwrites the rotated value."
  type        = number
  default     = null

  validation {
    condition     = (var.secret_string_wo == null) == (var.secret_string_wo_version == null)
    error_message = "secret_string_wo and secret_string_wo_version must be set together: both null, or both set. Got secret_string_wo_version = ${var.secret_string_wo_version == null ? "null" : var.secret_string_wo_version}; the value is not shown."
  }

  validation {
    condition     = var.secret_string_wo_version == null ? true : floor(var.secret_string_wo_version) == var.secret_string_wo_version
    error_message = "secret_string_wo_version must be a whole number. Got ${var.secret_string_wo_version == null ? "null" : var.secret_string_wo_version}."
  }
}

variable "reader_role_arns" {
  description = "Map of stable label to IAM role ARN in this account and partition. Non-empty: the module writes a resource policy (block_public_policy = true) that allows these roles secretsmanager:GetSecretValue on this secret. Cross-account roles are rejected at plan. Readers also need kms:Decrypt on kms_key_arn (see the README). Empty: no resource policy."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.reader_role_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", arn))])
    error_message = "reader_role_arns values must be IAM role ARNs (arn:<partition>:iam::<account>:role/<path><name>). Invalid keys: ${join(", ", [for key, arn in var.reader_role_arns : key if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", arn))])}."
  }
}

variable "rotation" {
  description = "Lambda rotation, off by default. create = true needs lambda_arn (a caller-owned function with its resource policy and role) and exactly one of automatically_after_days (1 to 1000) or schedule_expression (rate(N hours) with N >= 4, rate(N days) with N 1 to 999, or cron(0 <hours> <day-of-month> <month> <day-of-week> *) with exactly one of day-of-month or day-of-week as ? and fire hours at least 4 hours apart, counting across midnight). duration: window length 1h to 24h; with an hourly rate, at most N hours. rotate_immediately: false (default) runs only the function's testSecret step at apply; true rotates at apply. Schedules are UTC."
  type = object({
    create                   = optional(bool, false)
    lambda_arn               = optional(string, null)
    automatically_after_days = optional(number, null)
    schedule_expression      = optional(string, null)
    duration                 = optional(string, null)
    rotate_immediately       = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.rotation.lambda_arn == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_.-]{1,64}(:(\\$LATEST|[A-Za-z0-9_-]{1,128}))?$", var.rotation.lambda_arn))
    error_message = "rotation.lambda_arn must be a Lambda function ARN (arn:<partition>:lambda:<region>:<account>:function:<name>[:<version or alias>]). Got \"${coalesce(var.rotation.lambda_arn, "null")}\"."
  }

  validation {
    condition     = !var.rotation.create || var.rotation.lambda_arn != null
    error_message = "rotation.create = true needs rotation.lambda_arn."
  }

  validation {
    condition     = !var.rotation.create || ((var.rotation.automatically_after_days == null) != (var.rotation.schedule_expression == null))
    error_message = "rotation.create = true needs exactly one of rotation.automatically_after_days or rotation.schedule_expression. Got automatically_after_days = ${var.rotation.automatically_after_days == null ? "null" : var.rotation.automatically_after_days}, schedule_expression = ${coalesce(var.rotation.schedule_expression, "null")}."
  }

  validation {
    condition     = var.rotation.automatically_after_days == null ? true : var.rotation.automatically_after_days >= 1 && var.rotation.automatically_after_days <= 1000 && floor(var.rotation.automatically_after_days) == var.rotation.automatically_after_days
    error_message = "rotation.automatically_after_days is ${var.rotation.automatically_after_days == null ? "null" : var.rotation.automatically_after_days}. Allowed: a whole number from 1 to 1000."
  }

  validation {
    condition     = var.rotation.schedule_expression == null ? true : can(regex("^rate\\([1-9][0-9]* (hour|hours|day|days)\\)$", var.rotation.schedule_expression)) || can(regex("^cron\\(0 [0-9,/*-]+ [0-9,/*?L-]+ [0-9A-Za-z,/*-]+ [0-9A-Za-z,/*?#L-]+ \\*\\)$", var.rotation.schedule_expression))
    error_message = "rotation.schedule_expression is \"${coalesce(var.rotation.schedule_expression, "null")}\". Allowed: rate(<N> hours|days) or cron(0 <hours> <day-of-month> <month> <day-of-week> *): minutes must be 0 and year must be *."
  }

  validation {
    condition     = try(tonumber(regex("^rate\\(([0-9]+) hours?\\)$", var.rotation.schedule_expression)[0]) >= 4, true)
    error_message = "rotation.schedule_expression ${coalesce(var.rotation.schedule_expression, "null")} rotates more often than every 4 hours. Allowed: rate(<N> hours) with N >= 4."
  }

  validation {
    condition     = try(tonumber(regex("^rate\\(([0-9]+) days?\\)$", var.rotation.schedule_expression)[0]) <= 999, true)
    error_message = "rotation.schedule_expression ${coalesce(var.rotation.schedule_expression, "null")} is longer than the maximum rotation period. Allowed: rate(<N> days) with N from 1 to 999."
  }

  validation {
    condition     = try((regex("^cron\\(0 [^ ]+ ([^ ]+) [^ ]+ ([^ ]+) \\*\\)$", var.rotation.schedule_expression)[0] == "?") != (regex("^cron\\(0 [^ ]+ ([^ ]+) [^ ]+ ([^ ]+) \\*\\)$", var.rotation.schedule_expression)[1] == "?"), true)
    error_message = "rotation.schedule_expression ${coalesce(var.rotation.schedule_expression, "null")} must set exactly one of day-of-month or day-of-week to ?."
  }

  # The hours field is expanded to the sorted UTC fire hours: each comma part is a number, a range
  # or *, with an optional /step. An unreadable field fails the try and the check.
  validation {
    condition = !can(regex("^cron\\(0 [^ ]+ ", coalesce(var.rotation.schedule_expression, "none"))) || try([
      for hours in [[
        for padded in sort(distinct(flatten([
          for part in split(",", regex("^cron\\(0 ([^ ]+) ", var.rotation.schedule_expression)[0]) : [
            for match in [regex("^([*]|[0-9]{1,2})(?:-([0-9]{1,2}))?(?:/([0-9]{1,2}))?$", part)] : [
              for hour in range(
                match[0] == "*" ? 0 : tonumber(match[0]),
                (match[0] == "*" || (match[1] == null && match[2] != null) ? 23 : tonumber(coalesce(match[1], match[0]))) + 1,
                match[2] == null ? 1 : tonumber(match[2])
              ) : format("%02d", hour)
            ]
          ]
        ]))) : tonumber(padded)
      ]] :
      alltrue([for hour in hours : hour <= 23]) &&
      alltrue([for index in range(1, length(hours)) : hours[index] - hours[index - 1] >= 4]) &&
      hours[0] + 24 - hours[length(hours) - 1] >= 4
    ][0], false)
    error_message = "rotation.schedule_expression ${coalesce(var.rotation.schedule_expression, "null")} has fire hours less than 4 hours apart (counting from the last hour to the first hour of the next day), or an hours field that is not a valid hour list. Allowed: hours 0 to 23 as a number, list, range or step (* or a range only with a step of 4 or more), every fire time at least 4 hours after the previous one (a secret rotates at most every 4 hours)."
  }

  validation {
    condition     = var.rotation.duration == null ? true : can(regex("^[0-9]{1,2}h$", var.rotation.duration)) && try(tonumber(trimsuffix(var.rotation.duration, "h")) >= 1 && tonumber(trimsuffix(var.rotation.duration, "h")) <= 24, false)
    error_message = "rotation.duration is \"${coalesce(var.rotation.duration, "null")}\". Allowed: <N>h with N from 1 to 24, for example 3h."
  }

  validation {
    condition     = try(tonumber(trimsuffix(var.rotation.duration, "h")) <= tonumber(regex("^rate\\(([0-9]+) hours?\\)$", var.rotation.schedule_expression)[0]), true)
    error_message = "rotation.duration ${coalesce(var.rotation.duration, "null")} is longer than the rate interval of ${coalesce(var.rotation.schedule_expression, "null")}. The window must not reach the next rotation."
  }
}
