variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. AWS shows it in the lists of associations and baselines."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -."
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
  description = "Additional tags of the associations, baselines and alert rules. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "patching" {
  description = "Patches nodes of this account and Region with AWS-RunPatchBaseline. targets is one of all_nodes, node_ids, tags and resource_group. scan_schedule only reports what is missing (default every day at 01:00 UTC). install_schedule, such as cron(0 2 ? * SUN *), also installs, and restarts the nodes when needed: reboot = false leaves that to you. hooks are Command documents (name or ARN) that run before, after and at the end of an installation. calendars are Change Calendars (name or ARN) that must be open. baseline_override = { file } is a file in S3 with the rules, in place of the default baselines. output keeps the full output in S3. kms_key_arn there is the key of the bucket."
  type = object({
    targets = object({
      all_nodes      = optional(bool, false)
      node_ids       = optional(list(string), [])
      tags           = optional(map(list(string)), {})
      resource_group = optional(string, null)
    })
    scan_schedule    = optional(string, "cron(0 1 ? * * *)")
    install_schedule = optional(string, null)
    reboot           = optional(bool, true)
    max_concurrency  = optional(string, "10%")
    max_errors       = optional(string, "10%")
    severity         = optional(string, "UNSPECIFIED")
    calendars        = optional(set(string), null)
    baseline_override = optional(object({
      file        = string
      kms_key_arn = optional(string, null)
    }), null)
    hooks = optional(object({
      before_install = optional(string, null)
      after_install  = optional(string, null)
      at_the_end     = optional(string, null)
    }), null)
    output = optional(object({
      bucket_name = string
      prefix      = optional(string, null)
      region      = optional(string, null)
      kms_key_arn = optional(string, null)
    }), null)
  })
  default = null

  validation {
    condition     = var.patching == null ? true : try(((var.patching.targets.all_nodes ? 1 : 0) + (length(var.patching.targets.node_ids) > 0 ? 1 : 0) + (length(var.patching.targets.tags) > 0 ? 1 : 0) + (var.patching.targets.resource_group != null ? 1 : 0) == 1), false)
    error_message = "patching.targets needs exactly one of all_nodes = true, node_ids, tags and resource_group."
  }

  validation {
    condition     = var.patching == null ? true : try(length(var.patching.targets.tags) <= 5 && alltrue([for values in values(var.patching.targets.tags) : length(values) > 0 && length(values) <= 50]) && length(var.patching.targets.node_ids) <= 50 && alltrue([for id in var.patching.targets.node_ids : can(regex("^m?i-([0-9a-f]{8}|[0-9a-f]{17})$", id))]), false)
    error_message = "patching.targets takes at most 5 tags with 1 to 50 values each, and at most 50 node_ids such as i-0123456789abcdef0 or mi-0123456789abcdef0."
  }

  validation {
    condition     = var.patching == null ? true : try(can(regex("^(rate\\(((3[0-9]|[4-9][0-9]|[1-9][0-9]{2,}) minutes|1 hour|([2-9]|[1-9][0-9]+) hours|1 day|([2-9]|[12][0-9]|30) days)\\)|cron\\((0 )?[0-5]?[0-9] [0-9*/]+ [0-9*?LW]+ \\* [0-9A-Z*?L#]+ [0-9*]+\\)|cron\\((0 )?(0|\\*)/30 [0-9*/]+ [0-9*?LW]+ \\* [0-9A-Z*?L#]+ [0-9*]+\\)|at\\([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\\))$", var.patching.scan_schedule)), false)
    error_message = "patching.scan_schedule must be rate(...) from 30 minutes to 30 days, or cron(<minute> <hour> <day> * <weekday> <year>) with one weekday. Got \"${try(coalesce(var.patching.scan_schedule, "null"), "null")}\"."
  }

  validation {
    condition     = var.patching == null ? true : try(var.patching.install_schedule == null || startswith(var.patching.install_schedule, "cron") && can(regex("^(rate\\(((3[0-9]|[4-9][0-9]|[1-9][0-9]{2,}) minutes|1 hour|([2-9]|[1-9][0-9]+) hours|1 day|([2-9]|[12][0-9]|30) days)\\)|cron\\((0 )?[0-5]?[0-9] [0-9*/]+ [0-9*?LW]+ \\* [0-9A-Z*?L#]+ [0-9*]+\\)|cron\\((0 )?(0|\\*)/30 [0-9*/]+ [0-9*?LW]+ \\* [0-9A-Z*?L#]+ [0-9*]+\\)|at\\([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\\))$", var.patching.install_schedule)), false)
    error_message = "patching.install_schedule must be cron(<minute> <hour> <day> * <weekday> <year>) with one weekday, so that a change in Terraform never starts an installation. Got \"${try(coalesce(var.patching.install_schedule, "null"), "null")}\"."
  }

  validation {
    condition     = var.patching == null ? true : try(var.patching.install_schedule != null || var.patching.hooks == null && var.patching.calendars == null && var.patching.reboot, false)
    error_message = "patching.hooks, calendars and reboot belong to an installation: set install_schedule too."
  }

  validation {
    condition     = var.patching == null ? true : try(can(regex("^([1-9][0-9]*|[1-9][0-9]?%|100%)$", var.patching.max_concurrency)) && can(regex("^([0-9]|[1-9][0-9]+|[0-9]%|[1-9][0-9]%|100%)$", var.patching.max_errors)), false)
    error_message = "patching.max_concurrency and max_errors must be a number such as 5 or a percentage such as 10%."
  }

  validation {
    condition     = var.patching == null ? true : try(contains(["CRITICAL", "HIGH", "MEDIUM", "LOW", "UNSPECIFIED"], var.patching.severity), false)
    error_message = "patching.severity must be CRITICAL, HIGH, MEDIUM, LOW or UNSPECIFIED. Got \"${try(coalesce(var.patching.severity, "null"), "null")}\"."
  }

  validation {
    condition     = var.patching == null ? true : try(var.patching.hooks == null || var.patching.baseline_override == null, false)
    error_message = "patching.hooks and baseline_override cannot be combined: AWS-RunPatchBaselineWithHooks always uses the default baselines."
  }

  validation {
    condition     = var.patching == null ? true : try(var.patching.output == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.patching.output.bucket_name)) && can(regex("^[A-Za-z0-9!_.*'()/-]{0,500}$", var.patching.output.prefix == null ? "" : var.patching.output.prefix)) && can(regex("^([a-z]{2,}(-[a-z]+)+-[0-9]+)?$", var.patching.output.region == null ? "" : var.patching.output.region)) && (var.patching.output.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.patching.output.kms_key_arn))), false)
    error_message = "patching.output needs a valid bucket_name, and optional a prefix of at most 500 characters, a Region and the ARN of a KMS key."
  }

  validation {
    condition     = var.patching == null ? true : try(var.patching.baseline_override == null ? true : can(regex("^s3://[a-z0-9.-]{3,63}/[A-Za-z0-9!_.*()/-]+$", var.patching.baseline_override.file)) && (var.patching.baseline_override.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.patching.baseline_override.kms_key_arn))), false)
    error_message = "patching.baseline_override.file must be a file in S3 such as s3://my-bucket/baselines.json, and kms_key_arn the ARN of the key of the bucket."
  }

  validation {
    condition     = var.patching == null ? true : try(var.patching.hooks == null ? true : anytrue([for ref in values(var.patching.hooks) : ref != null]) && alltrue([for ref in values(var.patching.hooks) : ref == null || can(regex("^([A-Za-z0-9_.-]{3,128}|arn:aws[a-z-]*:ssm:[a-z0-9-]+:([0-9]{12})?:document/[A-Za-z0-9_.-]+)$", ref))]), false)
    error_message = "patching.hooks needs at least one of before_install, after_install and at_the_end, each the name or ARN of a Command document."
  }

  validation {
    condition     = var.patching == null ? true : try(var.patching.calendars == null ? true : length(var.patching.calendars) > 0 && alltrue([for ref in var.patching.calendars : can(regex("^([A-Za-z0-9_.-]{3,128}|arn:aws[a-z-]*:ssm:[a-z0-9-]+:([0-9]{12})?:document/[A-Za-z0-9_.-]+)$", ref))]), false)
    error_message = "patching.calendars must be names or ARNs of documents with type ChangeCalendar, at least one."
  }
}

variable "patch_baselines" {
  description = "Your own rules which patches are approved, by label, each for one operating system. rules has filters, such as { CLASSIFICATION = [\"Security\"] }, and approve_after_days (0 to 360, default 7; not used for Debian and Ubuntu) or approve_until (yyyy-mm-dd). default = true makes it count for every node of this account and Region with this system, also those of other teams. Without it, it counts only through patching.baseline_override or a patch policy. Without a baseline AWS has a good one for each system."
  type = map(object({
    operating_system = string
    description      = optional(string, null)
    default          = optional(bool, false)
    rules = optional(list(object({
      filters            = map(list(string))
      approve_after_days = optional(number, 7)
      approve_until      = optional(string, null)
      severity           = optional(string, "UNSPECIFIED")
      non_security       = optional(bool, false)
    })), [])
    approved_patches              = optional(set(string), [])
    approved_patches_severity     = optional(string, "UNSPECIFIED")
    approved_patches_non_security = optional(bool, false)
    rejected_patches              = optional(set(string), [])
    block_rejected_dependencies   = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, baseline in var.patch_baselines : baseline != null && can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,59}$", key))])
    error_message = "patch_baselines must not be null, and their names are 1 to 60 letters, digits, _ . and -, starting with a letter or digit. Got ${join(", ", keys(var.patch_baselines))}."
  }

  validation {
    condition     = alltrue([for baseline in values(var.patch_baselines) : try(contains(["ALMA_LINUX", "AMAZON_LINUX_2023", "CENTOS", "DEBIAN", "MACOS", "ORACLE_LINUX", "RASPBIAN", "REDHAT_ENTERPRISE_LINUX", "ROCKY_LINUX", "SUSE", "UBUNTU", "WINDOWS"], baseline.operating_system), false)])
    error_message = "patch_baselines[*].operating_system must be ALMA_LINUX, AMAZON_LINUX_2023, CENTOS, DEBIAN, MACOS, ORACLE_LINUX, RASPBIAN, REDHAT_ENTERPRISE_LINUX, ROCKY_LINUX, SUSE, UBUNTU or WINDOWS. Amazon Linux 1, 2 and 2022 have no support any more. Invalid: ${join(", ", [for key, baseline in var.patch_baselines : key if !try(contains(["ALMA_LINUX", "AMAZON_LINUX_2023", "CENTOS", "DEBIAN", "MACOS", "ORACLE_LINUX", "RASPBIAN", "REDHAT_ENTERPRISE_LINUX", "ROCKY_LINUX", "SUSE", "UBUNTU", "WINDOWS"], baseline.operating_system), false)])}."
  }

  validation {
    condition     = length(distinct([for baseline in values(var.patch_baselines) : baseline.operating_system if try(baseline.default, false)])) == length([for baseline in values(var.patch_baselines) : baseline if try(baseline.default, false)])
    error_message = "patch_baselines can have only one default for each operating system. Set it only once. Got ${jsonencode({ for key, baseline in var.patch_baselines : key => baseline.operating_system if try(baseline.default, false) })}."
  }

  validation {
    condition     = alltrue([for baseline in values(var.patch_baselines) : try(length(baseline.rules) + length(baseline.approved_patches) > 0, false)])
    error_message = "patch_baselines[*] need rules or approved_patches. Without them no patch is approved. Invalid: ${join(", ", [for key, baseline in var.patch_baselines : key if !try(length(baseline.rules) + length(baseline.approved_patches) > 0, false)])}."
  }

  validation {
    condition     = alltrue([for baseline in values(var.patch_baselines) : try(alltrue([for rule in baseline.rules : length(rule.filters) >= 1 && length(rule.filters) <= 10 && length(setsubtract(keys(rule.filters), ["ARCH", "ADVISORY_ID", "BUGZILLA_ID", "PATCH_SET", "PRODUCT", "PRODUCT_FAMILY", "CLASSIFICATION", "CVE_ID", "EPOCH", "MSRC_SEVERITY", "NAME", "PATCH_ID", "SECTION", "PRIORITY", "REPOSITORY", "RELEASE", "SEVERITY", "SECURITY", "VERSION"])) == 0 && alltrue([for values in values(rule.filters) : length(values) >= 1 && length(values) <= 20])]), false)])
    error_message = "patch_baselines[*].rules[*].filters needs 1 to 10 filters of AWS in capital letters, such as CLASSIFICATION, SEVERITY, MSRC_SEVERITY, PRIORITY, SECTION or PRODUCT, with 1 to 20 values each. Invalid: ${join(", ", [for key, baseline in var.patch_baselines : key if !try(alltrue([for rule in baseline.rules : length(rule.filters) >= 1 && length(rule.filters) <= 10 && length(setsubtract(keys(rule.filters), ["ARCH", "ADVISORY_ID", "BUGZILLA_ID", "PATCH_SET", "PRODUCT", "PRODUCT_FAMILY", "CLASSIFICATION", "CVE_ID", "EPOCH", "MSRC_SEVERITY", "NAME", "PATCH_ID", "SECTION", "PRIORITY", "REPOSITORY", "RELEASE", "SEVERITY", "SECURITY", "VERSION"])) == 0 && alltrue([for values in values(rule.filters) : length(values) >= 1 && length(values) <= 20])]), false)])}."
  }

  validation {
    condition     = alltrue([for baseline in values(var.patch_baselines) : try(alltrue([for rule in baseline.rules : contains(range(0, 361), rule.approve_after_days)]), false)])
    error_message = "patch_baselines[*].rules[*].approve_after_days must be a whole number from 0 to 360. Invalid: ${join(", ", [for key, baseline in var.patch_baselines : key if !try(alltrue([for rule in baseline.rules : contains(range(0, 361), rule.approve_after_days)]), false)])}."
  }

  validation {
    condition     = alltrue([for baseline in values(var.patch_baselines) : try(alltrue([for rule in baseline.rules : rule.approve_until == null || can(formatdate("YYYY", "${rule.approve_until}T00:00:00Z")) && !contains(["DEBIAN", "UBUNTU"], baseline.operating_system)]), false)])
    error_message = "patch_baselines[*].rules[*].approve_until must be a day such as 2026-12-31, and does not work for Debian and Ubuntu, which have no release dates. Invalid: ${join(", ", [for key, baseline in var.patch_baselines : key if !try(alltrue([for rule in baseline.rules : rule.approve_until == null || can(formatdate("YYYY", "${rule.approve_until}T00:00:00Z")) && !contains(["DEBIAN", "UBUNTU"], baseline.operating_system)]), false)])}."
  }

  validation {
    condition     = alltrue([for baseline in values(var.patch_baselines) : try(contains(["CRITICAL", "HIGH", "MEDIUM", "LOW", "INFORMATIONAL", "UNSPECIFIED"], baseline.approved_patches_severity) && alltrue([for rule in baseline.rules : contains(["CRITICAL", "HIGH", "MEDIUM", "LOW", "INFORMATIONAL", "UNSPECIFIED"], rule.severity)]), false)])
    error_message = "patch_baselines[*].approved_patches_severity and rules[*].severity must be CRITICAL, HIGH, MEDIUM, LOW, INFORMATIONAL or UNSPECIFIED. Invalid: ${join(", ", [for key, baseline in var.patch_baselines : key if !try(contains(["CRITICAL", "HIGH", "MEDIUM", "LOW", "INFORMATIONAL", "UNSPECIFIED"], baseline.approved_patches_severity) && alltrue([for rule in baseline.rules : contains(["CRITICAL", "HIGH", "MEDIUM", "LOW", "INFORMATIONAL", "UNSPECIFIED"], rule.severity)]), false)])}."
  }

  validation {
    condition     = alltrue([for baseline in values(var.patch_baselines) : try(baseline.operating_system != "WINDOWS" || !baseline.approved_patches_non_security && !anytrue([for rule in baseline.rules : rule.non_security]), false)])
    error_message = "patch_baselines[*].approved_patches_non_security and rules[*].non_security are only for Linux and macOS. Invalid: ${join(", ", [for key, baseline in var.patch_baselines : key if !try(baseline.operating_system != "WINDOWS" || !baseline.approved_patches_non_security && !anytrue([for rule in baseline.rules : rule.non_security]), false)])}."
  }

  validation {
    condition     = alltrue([for baseline in values(var.patch_baselines) : try(length(baseline.approved_patches) <= 50 && length(baseline.rejected_patches) <= 50, false)])
    error_message = "patch_baselines[*].approved_patches and rejected_patches have at most 50 entries each. Invalid: ${join(", ", [for key, baseline in var.patch_baselines : key if !try(length(baseline.approved_patches) <= 50 && length(baseline.rejected_patches) <= 50, false)])}."
  }

  validation {
    condition     = alltrue([for baseline in values(var.patch_baselines) : try(length(baseline.description == null ? "" : baseline.description) <= 1024, false)])
    error_message = "patch_baselines[*].description has at most 1,024 characters. Invalid: ${join(", ", [for key, baseline in var.patch_baselines : key if !try(length(baseline.description == null ? "" : baseline.description) <= 1024, false)])}."
  }
}

variable "alerts" {
  description = "Messages about failed scans and installations of this module to an SNS topic, by your own label, off by default. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-patching-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-patching-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = length(var.alerts) == 0 || var.patching != null
    error_message = "alerts needs patching: there is nothing else to watch."
  }
}
