variable "application" {
  description = "First part of the names of everything that this module creates."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits, _ and -. Got \"${var.application}\"."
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
  description = "Last part of the names of everything that this module creates."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 194
    error_message = "The rendered name <application>-<environment>-<name> must be at most 194 characters, which leaves room for the key. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and _ . : / = + @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "canaries" {
  description = "Canaries by key. Each is a script that runs on a schedule, every 15 minutes when schedule is left out, and needs zip_file, or s3_bucket and s3_key. See the README for every field."
  type = map(object({
    handler               = optional(string, "index.handler")
    zip_file              = optional(string)
    s3_bucket             = optional(string)
    s3_key                = optional(string)
    s3_version            = optional(string)
    runtime               = optional(string, "playwright")
    schedule              = optional(string, "rate(15 minutes)")
    duration_in_seconds   = optional(number, 0)
    timeout_in_seconds    = optional(number)
    max_retries           = optional(number, 0)
    memory_in_mb          = optional(number)
    ephemeral_storage     = optional(number)
    tracing               = optional(bool, false)
    environment_variables = optional(map(string), {})
    success_retention     = optional(number, 31)
    failure_retention     = optional(number, 31)
    enabled               = optional(bool, true)
    vpc = optional(object({
      subnet_ids         = set(string)
      security_group_ids = set(string)
      ipv6               = optional(bool, false)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.canaries) : can(regex("^[a-z][a-z0-9_]{0,49}$", key))])
    error_message = "canaries keys must start with a lowercase letter and have only lowercase letters, digits and _, at most 50. Invalid keys: ${join(", ", [for key in keys(var.canaries) : key if !can(regex("^[a-z][a-z0-9_]{0,49}$", key))])}."
  }

  validation {
    condition     = alltrue([for canary in values(var.canaries) : canary != null])
    error_message = "canaries entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, canary in var.canaries : key if canary == null])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try((canary.zip_file != null) != (canary.s3_bucket != null && canary.s3_key != null) && (canary.s3_bucket == null) == (canary.s3_key == null) && (canary.s3_version == null || canary.s3_key != null), false)])
    error_message = "canaries need exactly one script: zip_file, or s3_bucket with s3_key (and optionally s3_version). Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try((canary.zip_file != null) != (canary.s3_bucket != null && canary.s3_key != null) && (canary.s3_bucket == null) == (canary.s3_key == null) && (canary.s3_version == null || canary.s3_key != null), false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(canary.zip_file == null || endswith(canary.zip_file, ".zip"), false)])
    error_message = "canaries[*].zip_file must be the path of a .zip file. Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(canary.zip_file == null || endswith(canary.zip_file, ".zip"), false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(length(canary.handler) <= 128 && can(regex("^([0-9a-zA-Z_-]+(/|\\.))*[0-9A-Za-z_-]+(\\.|::)[A-Za-z_][A-Za-z0-9_]*$", canary.handler)), false)])
    error_message = "canaries[*].handler must be <file>.<function>, <folder>/<file>.<function> or <package>.<Class>::<method>, at most 128 characters. Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(length(canary.handler) <= 128 && can(regex("^([0-9a-zA-Z_-]+(/|\\.))*[0-9A-Za-z_-]+(\\.|::)[A-Za-z_][A-Za-z0-9_]*$", canary.handler)), false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(contains(["playwright", "puppeteer", "selenium", "java"], canary.runtime) || can(regex("^syn-[a-z-]+-[0-9]+\\.[0-9]+$", canary.runtime)), false)])
    error_message = "canaries[*].runtime must be playwright, puppeteer, selenium, java or a full version such as syn-nodejs-playwright-9.0. Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(contains(["playwright", "puppeteer", "selenium", "java"], canary.runtime) || can(regex("^syn-[a-z-]+-[0-9]+\\.[0-9]+$", canary.runtime)), false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(can(regex("^rate\\((0 (minutes?|hour)|1 (minute|hour)|([2-9]|[1-5][0-9]|60) minutes)\\)$", canary.schedule)) || can(regex("^cron\\([^ ]+ [^ ]+ [^ ]+ [^ ]+ [^ ]+ \\*\\)$", canary.schedule)), false)])
    error_message = "canaries[*].schedule must be rate(1 minute) to rate(60 minutes), rate(1 hour), rate(0 minute) to run once, or cron() with six fields and * as the year. Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(can(regex("^rate\\((0 (minutes?|hour)|1 (minute|hour)|([2-9]|[1-5][0-9]|60) minutes)\\)$", canary.schedule)) || can(regex("^cron\\([^ ]+ [^ ]+ [^ ]+ [^ ]+ [^ ]+ \\*\\)$", canary.schedule)), false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(canary.duration_in_seconds >= 0 && canary.duration_in_seconds <= 31622400 && floor(canary.duration_in_seconds) == canary.duration_in_seconds, false)])
    error_message = "canaries[*].duration_in_seconds must be a whole number from 0 (no end) to 31622400 (366 days). Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(canary.duration_in_seconds >= 0 && canary.duration_in_seconds <= 31622400 && floor(canary.duration_in_seconds) == canary.duration_in_seconds, false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(canary.timeout_in_seconds == null || (canary.timeout_in_seconds >= 3 && canary.timeout_in_seconds <= 840 && floor(canary.timeout_in_seconds) == canary.timeout_in_seconds), false)])
    error_message = "canaries[*].timeout_in_seconds must be a whole number from 3 to 840. Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(canary.timeout_in_seconds == null || (canary.timeout_in_seconds >= 3 && canary.timeout_in_seconds <= 840 && floor(canary.timeout_in_seconds) == canary.timeout_in_seconds), false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(canary.timeout_in_seconds == null || startswith(canary.schedule, "cron") || startswith(canary.schedule, "rate(0 ") || canary.timeout_in_seconds <= tonumber(regex("^rate\\(([0-9]+)", canary.schedule)[0]) * (strcontains(canary.schedule, "hour") ? 3600 : 60), false)])
    error_message = "canaries[*].timeout_in_seconds must not be longer than the time between two runs. Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(canary.timeout_in_seconds == null || startswith(canary.schedule, "cron") || startswith(canary.schedule, "rate(0 ") || canary.timeout_in_seconds <= tonumber(regex("^rate\\(([0-9]+)", canary.schedule)[0]) * (strcontains(canary.schedule, "hour") ? 3600 : 60), false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(contains([0, 1, 2], canary.max_retries), false)])
    error_message = "canaries[*].max_retries must be 0, 1 or 2. Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(contains([0, 1, 2], canary.max_retries), false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(canary.max_retries != 2 || canary.timeout_in_seconds == null || canary.timeout_in_seconds < 600, false)])
    error_message = "canaries[*].timeout_in_seconds must be below 600 with max_retries = 2. Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(canary.max_retries != 2 || canary.timeout_in_seconds == null || canary.timeout_in_seconds < 600, false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(canary.memory_in_mb == null || (canary.memory_in_mb >= 960 && canary.memory_in_mb <= 3008 && canary.memory_in_mb % 64 == 0), false)])
    error_message = "canaries[*].memory_in_mb must be a multiple of 64 from 960 to 3008. Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(canary.memory_in_mb == null || (canary.memory_in_mb >= 960 && canary.memory_in_mb <= 3008 && canary.memory_in_mb % 64 == 0), false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(canary.ephemeral_storage == null || (canary.ephemeral_storage >= 1024 && canary.ephemeral_storage <= 5120 && floor(canary.ephemeral_storage) == canary.ephemeral_storage), false)])
    error_message = "canaries[*].ephemeral_storage must be a whole number of MB from 1024 to 5120. Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(canary.ephemeral_storage == null || (canary.ephemeral_storage >= 1024 && canary.ephemeral_storage <= 5120 && floor(canary.ephemeral_storage) == canary.ephemeral_storage), false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(!canary.tracing || contains(["puppeteer", "java"], canary.runtime) || startswith(canary.runtime, "syn-nodejs-puppeteer-") || startswith(canary.runtime, "syn-java-"), false)])
    error_message = "canaries[*].tracing works only with a puppeteer or java runtime. Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(!canary.tracing || contains(["puppeteer", "java"], canary.runtime) || startswith(canary.runtime, "syn-nodejs-puppeteer-") || startswith(canary.runtime, "syn-java-"), false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(alltrue([for name in keys(canary.environment_variables) : can(regex("^[a-zA-Z][a-zA-Z0-9_]+$", name))]) && sum(concat([0], [for name, value in canary.environment_variables : length(name) + length(value)])) <= 4096, false)])
    error_message = "canaries[*].environment_variables names must start with a letter and have at least 2 letters, digits or _, and all names and values together at most 4 KB. Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(alltrue([for name in keys(canary.environment_variables) : can(regex("^[a-zA-Z][a-zA-Z0-9_]+$", name))]) && sum(concat([0], [for name, value in canary.environment_variables : length(name) + length(value)])) <= 4096, false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(canary.success_retention >= 1 && canary.success_retention <= 455 && floor(canary.success_retention) == canary.success_retention && canary.failure_retention >= 1 && canary.failure_retention <= 455 && floor(canary.failure_retention) == canary.failure_retention, false)])
    error_message = "canaries[*].success_retention and failure_retention must be whole numbers of days from 1 to 455. Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(canary.success_retention >= 1 && canary.success_retention <= 455 && floor(canary.success_retention) == canary.success_retention && canary.failure_retention >= 1 && canary.failure_retention <= 455 && floor(canary.failure_retention) == canary.failure_retention, false))])}."
  }

  validation {
    condition     = alltrue([for key, canary in var.canaries : canary == null || try(canary.vpc == null || (length(canary.vpc.subnet_ids) > 0 && length(canary.vpc.security_group_ids) > 0 && alltrue([for id in canary.vpc.subnet_ids : startswith(id, "subnet-")]) && alltrue([for id in canary.vpc.security_group_ids : startswith(id, "sg-")])), false)])
    error_message = "canaries[*].vpc needs at least one subnet ID (subnet-...) and one security group ID (sg-...). Invalid keys: ${join(", ", [for key, canary in var.canaries : key if !(canary == null || try(canary.vpc == null || (length(canary.vpc.subnet_ids) > 0 && length(canary.vpc.security_group_ids) > 0 && alltrue([for id in canary.vpc.subnet_ids : startswith(id, "subnet-")]) && alltrue([for id in canary.vpc.security_group_ids : startswith(id, "sg-")])), false))])}."
  }
}

variable "artifact_bucket" {
  description = "Name of an existing S3 bucket for the canary results: screenshots, logs and HAR files. No period in the name. Required with canaries."
  type        = string
  default     = null

  validation {
    condition     = var.artifact_bucket == null || can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.artifact_bucket))
    error_message = "artifact_bucket must be a bucket name of 3 to 63 lowercase letters, digits and -, without a period (CloudWatch Synthetics does not take one). Got \"${coalesce(var.artifact_bucket, "null")}\"."
  }

  validation {
    condition     = length(var.canaries) == 0 || var.artifact_bucket != null
    error_message = "artifact_bucket is needed when there are canaries."
  }
}

variable "encryption" {
  description = "Encryption of the canary results in S3: customer_key uses kms_key_arn, which also encrypts the environment variables. aws_key uses keys that AWS owns."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key. Required with canaries while encryption is customer_key. App monitors do not use it. It must be symmetric and in the same account and Region. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = var.encryption == "customer_key" ? length(var.canaries) == 0 || var.kms_key_arn != null : var.kms_key_arn == null
    error_message = "kms_key_arn is needed when there are canaries and encryption is customer_key, and not allowed with aws_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "create_canary_group" {
  description = "Create one group named <application>-<environment>-<name> with every canary of this call."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.create_canary_group || length(var.application) + length(var.environment) + length(var.name) + 2 <= 64
    error_message = "create_canary_group needs a rendered name of at most 64 characters. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }

  validation {
    condition     = !var.create_canary_group || length(var.canaries) <= 10
    error_message = "create_canary_group takes at most 10 canaries (the limit of a group). Got ${length(var.canaries)}."
  }
}

variable "canary_group_names" {
  description = "Names of existing groups that every canary of this call joins."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for name in var.canary_group_names : try(length(name) >= 1 && length(name) <= 64, false)])
    error_message = "canary_group_names must be 1 to 64 characters. Got: ${join(", ", [for name in var.canary_group_names : coalesce(name, "null")])}."
  }

  validation {
    condition     = length(var.canary_group_names) + (var.create_canary_group ? 1 : 0) <= 10
    error_message = "A canary can be in at most 10 groups, including the one from create_canary_group. Got ${length(var.canary_group_names) + (var.create_canary_group ? 1 : 0)}."
  }
}

variable "canary_role" {
  description = "Your own role for the canaries, instead of the one that the module creates. It needs the permissions in the README."
  type = object({
    arn = string
  })
  default = null

  validation {
    condition     = var.canary_role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.canary_role.arn))
    error_message = "canary_role.arn must be the ARN of an IAM role. Got \"${try(var.canary_role.arn, "null")}\"."
  }

  validation {
    condition     = var.canary_role == null || (length(var.canary_policy_arns) == 0 && var.permissions_boundary_arn == null)
    error_message = "canary_policy_arns and permissions_boundary_arn are for the role of the module. Leave them out with canary_role."
  }
}

variable "canary_policy_arns" {
  description = "ARNs of more IAM policies for the canary role, for example to read a secret."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.canary_policy_arns : try(can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn)), false)])
    error_message = "canary_policy_arns must be IAM policy ARNs. Invalid: ${join(", ", [for arn in var.canary_policy_arns : coalesce(arn, "null") if !try(can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn)), false)])}."
  }
}

variable "permissions_boundary_arn" {
  description = "Policy ARN that caps what the canary role can do. Null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be null or an IAM policy ARN. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "app_monitors" {
  description = "Websites whose real visitors you want to measure, by key. Each needs domains, 1 to 5 without https://. See the README for every field."
  type = map(object({
    domains             = list(string)
    identity_pool_id    = optional(string)
    guest_role_arn      = optional(string)
    session_sample_rate = optional(number, 0.1)
    telemetries         = optional(set(string), ["errors", "performance", "http"])
    allow_cookies       = optional(bool, false)
    tracing             = optional(bool, false)
    included_pages      = optional(set(string), [])
    excluded_pages      = optional(set(string), [])
    favorite_pages      = optional(set(string), [])
    custom_events       = optional(bool, false)
    copy_to_logs        = optional(bool, false)
    extended_metrics    = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.app_monitors) : can(regex("^[a-z][a-z0-9_]{0,49}$", key))])
    error_message = "app_monitors keys must start with a lowercase letter and have only lowercase letters, digits and _, at most 50. Invalid keys: ${join(", ", [for key in keys(var.app_monitors) : key if !can(regex("^[a-z][a-z0-9_]{0,49}$", key))])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.app_monitors) : monitor != null])
    error_message = "app_monitors entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, monitor in var.app_monitors : key if monitor == null])}."
  }

  validation {
    condition     = alltrue([for key, monitor in var.app_monitors : monitor == null || try(length(monitor.domains) >= 1 && length(monitor.domains) <= 5 && length(distinct(monitor.domains)) == length(monitor.domains), false)])
    error_message = "app_monitors[*].domains needs 1 to 5 different entries. Invalid keys: ${join(", ", [for key, monitor in var.app_monitors : key if !(monitor == null || try(length(monitor.domains) >= 1 && length(monitor.domains) <= 5 && length(distinct(monitor.domains)) == length(monitor.domains), false))])}."
  }

  validation {
    condition     = alltrue([for key, monitor in var.app_monitors : monitor == null || try(alltrue([for domain in monitor.domains : length(domain) <= 253 && can(regex("^(\\*\\.)?[A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)*(\\.\\*)?$", domain))]), false)])
    error_message = "app_monitors[*].domains must be names such as example.com, *.example.com or localhost, without https://, a port or a path, at most 253 characters. Invalid keys: ${join(", ", [for key, monitor in var.app_monitors : key if !(monitor == null || try(alltrue([for domain in monitor.domains : length(domain) <= 253 && can(regex("^(\\*\\.)?[A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)*(\\.\\*)?$", domain))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, monitor in var.app_monitors : monitor == null || try(monitor.identity_pool_id == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]:[0-9a-f-]{36}$", monitor.identity_pool_id)), false)])
    error_message = "app_monitors[*].identity_pool_id must be null or <region>:<uuid>. Invalid keys: ${join(", ", [for key, monitor in var.app_monitors : key if !(monitor == null || try(monitor.identity_pool_id == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]:[0-9a-f-]{36}$", monitor.identity_pool_id)), false))])}."
  }

  validation {
    condition     = alltrue([for key, monitor in var.app_monitors : monitor == null || try(monitor.guest_role_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", monitor.guest_role_arn)), false)])
    error_message = "app_monitors[*].guest_role_arn must be null or an IAM role ARN. Invalid keys: ${join(", ", [for key, monitor in var.app_monitors : key if !(monitor == null || try(monitor.guest_role_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", monitor.guest_role_arn)), false))])}."
  }

  validation {
    condition     = alltrue([for key, monitor in var.app_monitors : monitor == null || try(monitor.guest_role_arn == null || monitor.identity_pool_id != null, false)])
    error_message = "app_monitors[*].guest_role_arn needs identity_pool_id. Invalid keys: ${join(", ", [for key, monitor in var.app_monitors : key if !(monitor == null || try(monitor.guest_role_arn == null || monitor.identity_pool_id != null, false))])}."
  }

  validation {
    condition     = alltrue([for key, monitor in var.app_monitors : monitor == null || try(monitor.session_sample_rate >= 0 && monitor.session_sample_rate <= 1, false)])
    error_message = "app_monitors[*].session_sample_rate must be 0 to 1. Invalid keys: ${join(", ", [for key, monitor in var.app_monitors : key if !(monitor == null || try(monitor.session_sample_rate >= 0 && monitor.session_sample_rate <= 1, false))])}."
  }

  validation {
    condition     = alltrue([for key, monitor in var.app_monitors : monitor == null || try(length(setsubtract(monitor.telemetries, ["errors", "performance", "http"])) == 0, false)])
    error_message = "app_monitors[*].telemetries must be errors, performance or http. Invalid keys: ${join(", ", [for key, monitor in var.app_monitors : key if !(monitor == null || try(length(setsubtract(monitor.telemetries, ["errors", "performance", "http"])) == 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, monitor in var.app_monitors : monitor == null || try(!monitor.tracing || contains(monitor.telemetries, "http"), false)])
    error_message = "app_monitors[*].tracing needs http in telemetries. Invalid keys: ${join(", ", [for key, monitor in var.app_monitors : key if !(monitor == null || try(!monitor.tracing || contains(monitor.telemetries, "http"), false))])}."
  }

  validation {
    condition     = alltrue([for key, monitor in var.app_monitors : monitor == null || try(length(monitor.included_pages) <= 50 && alltrue([for page in monitor.included_pages : length(page) <= 1260 && can(regex("^https?://[^ ]+$", page))]), false)])
    error_message = "app_monitors[*].included_pages takes at most 50 full URLs (http:// or https://), each at most 1260 characters. Invalid keys: ${join(", ", [for key, monitor in var.app_monitors : key if !(monitor == null || try(length(monitor.included_pages) <= 50 && alltrue([for page in monitor.included_pages : length(page) <= 1260 && can(regex("^https?://[^ ]+$", page))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, monitor in var.app_monitors : monitor == null || try(length(monitor.excluded_pages) <= 50 && alltrue([for page in monitor.excluded_pages : length(page) <= 1260 && can(regex("^https?://[^ ]+$", page))]), false)])
    error_message = "app_monitors[*].excluded_pages takes at most 50 full URLs (http:// or https://), each at most 1260 characters. Invalid keys: ${join(", ", [for key, monitor in var.app_monitors : key if !(monitor == null || try(length(monitor.excluded_pages) <= 50 && alltrue([for page in monitor.excluded_pages : length(page) <= 1260 && can(regex("^https?://[^ ]+$", page))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, monitor in var.app_monitors : monitor == null || try(length(monitor.excluded_pages) == 0 || length(monitor.included_pages) == 0, false)])
    error_message = "app_monitors[*] takes included_pages or excluded_pages, not both. Invalid keys: ${join(", ", [for key, monitor in var.app_monitors : key if !(monitor == null || try(length(monitor.excluded_pages) == 0 || length(monitor.included_pages) == 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, monitor in var.app_monitors : monitor == null || try(length(monitor.favorite_pages) <= 50 && alltrue([for page in monitor.favorite_pages : length(page) <= 1260 && can(regex("^https?://[^ ]+$", page))]), false)])
    error_message = "app_monitors[*].favorite_pages takes at most 50 full URLs (http:// or https://), each at most 1260 characters. Invalid keys: ${join(", ", [for key, monitor in var.app_monitors : key if !(monitor == null || try(length(monitor.favorite_pages) <= 50 && alltrue([for page in monitor.favorite_pages : length(page) <= 1260 && can(regex("^https?://[^ ]+$", page))]), false))])}."
  }
}

variable "alarms" {
  description = "Alarms for both parts, off by default: set create = true. disabled and thresholds use the alarm keys <canary>_failing (lowest good success rate in percent, 90 by default), and <app monitor>_js_errors and <app monitor>_http_5xx (count in 5 minutes in the recorded visits, 10 by default). <canary>_duration and <app monitor>_page_speed, both in milliseconds, exist only with a threshold."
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
    condition     = alltrue([for key in var.alarms.disabled : contains(concat(local.canary_alarm_keys, local.visitor_alarm_keys), key)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for key in var.alarms.disabled : key if !contains(concat(local.canary_alarm_keys, local.visitor_alarm_keys), key)])}. Allowed: ${join(", ", concat(local.canary_alarm_keys, local.visitor_alarm_keys))}."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(concat(local.canary_alarm_keys, local.visitor_alarm_keys), key)])
    error_message = "alarms.thresholds has unknown keys: ${join(", ", [for key in keys(var.alarms.thresholds) : key if !contains(concat(local.canary_alarm_keys, local.visitor_alarm_keys), key)])}. Allowed: ${join(", ", concat(local.canary_alarm_keys, local.visitor_alarm_keys))}."
  }

  validation {
    condition     = alltrue([for key, value in var.alarms.thresholds : try(value > 0 && (value <= 100 || !endswith(key, "_failing")), false)])
    error_message = "alarms.thresholds must be above 0, and at most 100 (percent) for canaries. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if !try(value > 0 && (value <= 100 || !endswith(key, "_failing")), false)])}."
  }
}
