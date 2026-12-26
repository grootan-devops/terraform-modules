variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. It names the role and the log groups; the settings themselves have no name. A change replaces them."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces the role and the log groups."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the role and the log groups."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 60
    error_message = "The name <application>-<environment>-<name> must be at most 60 characters, because it is also part of other names. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the role, the log groups and the session document. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && can(regex("^[a-zA-Z0-9 +=._:/@-]{0,256}$", value))])
    error_message = "tags keys must be 1 to 128 and values at most 256 letters, digits, spaces and + = . _ : / @ -. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && can(regex("^[a-zA-Z0-9 +=._:/@-]{0,256}$", value)))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "encryption" {
  description = "Encryption of sessions and log groups: customer_key uses kms_key_arn, aws_key uses TLS and the key of AWS only. The other settings store no data."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key as soon as session_manager or automation_logs is on, not allowed with aws_key. The key must allow CloudWatch Logs when there are logs."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = var.encryption == "customer_key" || var.kms_key_arn == null
    error_message = "kms_key_arn is not allowed with encryption aws_key. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = var.encryption != "customer_key" || var.session_manager == null && !var.automation_logs.create || var.kms_key_arn != null
    error_message = "session_manager and automation_logs need kms_key_arn, the ARN of your KMS key. For the key of AWS, set encryption = \"aws_key\"."
  }
}

variable "public_document_sharing" {
  description = "Public sharing of SSM documents: block (default) refuses to share a document with every AWS account, allow permits it. Documents that are public now stay public. Null leaves the setting alone."
  type        = string
  default     = "block"

  validation {
    condition     = var.public_document_sharing == null || can(regex("^(block|allow)$", var.public_document_sharing))
    error_message = "public_document_sharing must be null, block or allow. Got \"${coalesce(var.public_document_sharing, "null")}\"."
  }
}

variable "default_host_management" {
  description = "Default Host Management Configuration: AWS manages every EC2 instance of this account and Region with one role, without an instance profile. Off by default, because everybody who may start sessions can then reach all of them. {} turns it on with a role that has the policy of AWS for it. managed_policy_arns and permissions_boundary_arn extend the role; role = { arn } uses your own, which must trust ssm.amazonaws.com."
  type = object({
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default = null

  validation {
    condition     = var.default_host_management == null ? true : var.default_host_management.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.default_host_management.role.arn))
    error_message = "default_host_management.role.arn must be the ARN of an IAM role."
  }

  validation {
    condition     = var.default_host_management == null ? true : var.default_host_management.role == null || length(var.default_host_management.managed_policy_arns) == 0 && var.default_host_management.permissions_boundary_arn == null
    error_message = "default_host_management.managed_policy_arns and permissions_boundary_arn belong to the role of the module. Leave them out together with role."
  }
}

variable "parameter_store_default_tier" {
  description = "Tier of a new parameter when nobody names one: Standard (free), Advanced (paid) or Intelligent-Tiering (paid when needed). security/ssm/parameter-store always names one. Null (default) leaves the setting alone, which is Standard in a new account."
  type        = string
  default     = null

  validation {
    condition     = var.parameter_store_default_tier == null || can(regex("^(Standard|Advanced|Intelligent-Tiering)$", var.parameter_store_default_tier))
    error_message = "parameter_store_default_tier must be null, Standard, Advanced or Intelligent-Tiering. Got \"${coalesce(var.parameter_store_default_tier, "null")}\"."
  }
}

variable "parameter_store_higher_throughput" {
  description = "true allows many more reads a second: 10,000 GetParameter, 1,000 GetParameters and 500 GetParametersByPath, in place of 40 for all three. AWS then charges for every read. false turns it off, and apps with many reads get errors. Null (default) leaves the setting alone, which is off in a new account."
  type        = bool
  default     = null
}

variable "automation_adaptive_concurrency" {
  description = "true lets AWS raise the number of runbooks that run at the same time when you need more. Null (default) leaves the setting alone, which is off in a new account."
  type        = bool
  default     = null
}

variable "session_manager" {
  description = "Settings of Session Manager for every session of this account and Region, off by default. A session ends after idle_minutes without input (1 to 60) and after max_minutes (1 to 1440, 0 for no limit). run_as_user is a user of the system, for Linux and macOS, in place of ssm-user. output also keeps each session as a file in S3; kms_key_arn there is the key of the bucket. If somebody opened these settings in the console before, import the document SSM-SessionManagerRunShell first."
  type = object({
    idle_minutes = optional(number, 20)
    max_minutes  = optional(number, 60)
    run_as_user  = optional(string, null)
    output = optional(object({
      bucket_name = string
      prefix      = optional(string, null)
      kms_key_arn = optional(string, null)
    }), null)
  })
  default = null

  validation {
    condition     = var.session_manager == null ? true : try(contains(range(1, 61), var.session_manager.idle_minutes) && var.session_manager.max_minutes >= 0 && var.session_manager.max_minutes <= 1440 && floor(var.session_manager.max_minutes) == var.session_manager.max_minutes, false)
    error_message = "session_manager.idle_minutes must be a whole number from 1 to 60, and max_minutes one from 0 (no limit) to 1,440."
  }

  validation {
    condition     = var.session_manager == null ? true : try(var.session_manager.run_as_user == null || can(regex("^[a-z_][a-z0-9_-]{0,31}$", var.session_manager.run_as_user)), false)
    error_message = "session_manager.run_as_user must be the name of a user on Linux or macOS. Got \"${try(coalesce(var.session_manager.run_as_user, "null"), "null")}\"."
  }

  validation {
    condition     = var.session_manager == null ? true : try(var.session_manager.output == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.session_manager.output.bucket_name)) && can(regex("^[A-Za-z0-9!_.*'()/-]{0,500}$", var.session_manager.output.prefix == null ? "" : var.session_manager.output.prefix)) && (var.session_manager.output.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.session_manager.output.kms_key_arn))), false)
    error_message = "session_manager.output needs a valid bucket_name, and optional a prefix of at most 500 characters and the ARN of a KMS key."
  }
}

variable "session_access" {
  description = "Who may start sessions where, by your own label, such as the name of a team: the tags that a node must have, all of them. The output session_user_policies_json has one IAM policy for each label. Needs session_manager."
  type        = map(map(string))
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for label, tags in var.session_access : can(regex("^[A-Za-z0-9_-]{1,64}$", label)) && try(length(tags) > 0 && alltrue([for tag, value in tags : tag != "" && value != ""]), false)])
    error_message = "session_access needs labels of 1 to 64 letters, digits, _ and -, and at least one tag of the nodes for each, such as { orders = { Application = \"shop\" } }. Invalid: ${join(", ", [for label, tags in var.session_access : label if !(can(regex("^[A-Za-z0-9_-]{1,64}$", label)) && try(length(tags) > 0 && alltrue([for tag, value in tags : tag != "" && value != ""]), false))])}."
  }

  validation {
    condition     = length(var.session_access) == 0 || var.session_manager != null
    error_message = "session_access needs session_manager. Set session_manager = {} for its defaults."
  }
}

variable "session_logs" {
  description = "Log group with everything that is typed and shown in the sessions, off by default. Kept for 3 days, encrypted as encryption says. Passwords that somebody shows on the screen are in it too."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.session_logs.retention_in_days)
    error_message = "session_logs.retention_in_days must be a retention of CloudWatch Logs, such as 1, 3, 7, 30, 90 or 365, or 0 for never expire. Got ${var.session_logs.retention_in_days}."
  }

  validation {
    condition     = !var.session_logs.create || var.session_manager != null
    error_message = "session_logs needs session_manager. Set session_manager = {} for its defaults."
  }
}

variable "automation_logs" {
  description = "Log group for the output of scripts in all runbooks (aws:executeScript) of this account and Region, off by default. Kept for 3 days, encrypted as encryption says. Without it AWS keeps no log, or uses a group without your key and without an end date when somebody turns it on by hand."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.automation_logs.retention_in_days)
    error_message = "automation_logs.retention_in_days must be a retention of CloudWatch Logs, such as 1, 3, 7, 30, 90 or 365, or 0 for never expire. Got ${var.automation_logs.retention_in_days}."
  }
}

variable "default_patch_baselines" {
  description = "Which patches are approved for every node of this account and Region, also those of other teams: operating system, such as AMAZON_LINUX_2023, to the ID of a patch baseline. Take the ID from patch_baseline_ids of security/ssm/patching. A system without an entry keeps the baseline of AWS. Removing an entry brings the baseline of AWS back."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setsubtract(keys(var.default_patch_baselines), ["ALMA_LINUX", "AMAZON_LINUX_2023", "CENTOS", "DEBIAN", "MACOS", "ORACLE_LINUX", "RASPBIAN", "REDHAT_ENTERPRISE_LINUX", "ROCKY_LINUX", "SUSE", "UBUNTU", "WINDOWS"])) == 0
    error_message = "default_patch_baselines keys must be ALMA_LINUX, AMAZON_LINUX_2023, CENTOS, DEBIAN, MACOS, ORACLE_LINUX, RASPBIAN, REDHAT_ENTERPRISE_LINUX, ROCKY_LINUX, SUSE, UBUNTU or WINDOWS. Invalid: ${join(", ", setsubtract(keys(var.default_patch_baselines), ["ALMA_LINUX", "AMAZON_LINUX_2023", "CENTOS", "DEBIAN", "MACOS", "ORACLE_LINUX", "RASPBIAN", "REDHAT_ENTERPRISE_LINUX", "ROCKY_LINUX", "SUSE", "UBUNTU", "WINDOWS"]))}."
  }

  validation {
    condition     = length([for system, id in var.default_patch_baselines : system if !can(regex("^(arn:aws[a-z-]*:ssm:[a-z0-9-]+:[0-9]{12}:patchbaseline/)?pb-[0-9a-f]{17}$", id))]) == 0
    error_message = "default_patch_baselines must be IDs such as pb-0123456789abcdef0, or ARNs of patch baselines. Invalid keys: ${join(", ", [for system, id in var.default_patch_baselines : system if !can(regex("^(arn:aws[a-z-]*:ssm:[a-z0-9-]+:[0-9]{12}:patchbaseline/)?pb-[0-9a-f]{17}$", id))])}."
  }
}
