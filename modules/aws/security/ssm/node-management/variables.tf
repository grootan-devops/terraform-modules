variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. It must not start with aws, amazon or amzn, which AWS reserves for documents. A change replaces the documents and roles."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application)) && !can(regex("^(aws|amazon|amzn)", var.application))
    error_message = "application must start with a lowercase letter or digit, have only lowercase letters, digits and -, and not start with aws, amazon or amzn. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces the documents and roles."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the documents and roles."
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
  description = "Additional tags of everything that takes tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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
  description = "Encryption of the log group of task_logs: customer_key uses kms_key_arn, aws_key uses the key of AWS. Nothing else in this module stores data."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed for task_logs with customer_key, not allowed with aws_key. The key must allow CloudWatch Logs."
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
    condition     = var.encryption != "customer_key" || !var.task_logs.create || var.kms_key_arn != null
    error_message = "task_logs needs kms_key_arn, the ARN of your KMS key. For the key of AWS, set encryption = \"aws_key\"."
  }
}

variable "documents" {
  description = "Your own SSM documents, by the last part of their name. type is Command (runs on nodes, default), Automation (a runbook that calls AWS), Policy, Session or ChangeCalendar. content is JSON or YAML, and iCalendar text for ChangeCalendar. public = true shows it to every AWS account. Never write a secret into a document. For another type use a new name."
  type = map(object({
    content      = string
    type         = optional(string, "Command")
    target_type  = optional(string, null)
    version_name = optional(string, null)
    public       = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, document in var.documents : document != null && can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,59}$", key))])
    error_message = "documents must not be null, and their names are 1 to 60 letters, digits, _ . and -, starting with a letter or digit. Got ${join(", ", keys(var.documents))}."
  }

  validation {
    condition     = alltrue([for document in values(var.documents) : try(contains(["Command", "Automation", "Policy", "Session", "ChangeCalendar"], document.type), false)])
    error_message = "documents[*].type must be Command, Automation, Policy, Session or ChangeCalendar. Types for Change Manager and Incident Manager are closed to new customers, and those for AppConfig belong to management/appconfig. Got ${jsonencode({ for key, document in var.documents : key => try(document.type, null) })}."
  }

  validation {
    condition     = alltrue([for document in values(var.documents) : try(document.type == "ChangeCalendar" ? startswith(document.content, "BEGIN:VCALENDAR") : can(keys(yamldecode(document.content))), false)])
    error_message = "documents[*].content must be a JSON or YAML object, or start with BEGIN:VCALENDAR for ChangeCalendar. Invalid: ${join(", ", [for key, document in var.documents : key if !try(document.type == "ChangeCalendar" ? startswith(document.content, "BEGIN:VCALENDAR") : can(keys(yamldecode(document.content))), false)])}."
  }

  validation {
    condition     = alltrue([for document in values(var.documents) : try(document.target_type == null || can(regex("^/[A-Za-z0-9_.:/-]{0,199}$", document.target_type)), false)])
    error_message = "documents[*].target_type must be / or a type such as /AWS::EC2::Instance. Got ${jsonencode({ for key, document in var.documents : key => try(document.target_type, null) })}."
  }

  validation {
    condition     = alltrue([for document in values(var.documents) : try(document.version_name == null || can(regex("^[A-Za-z0-9_.-]{3,128}$", document.version_name)), false)])
    error_message = "documents[*].version_name must be 3 to 128 letters, digits, _ . and -. Got ${jsonencode({ for key, document in var.documents : key => try(document.version_name, null) })}."
  }

  validation {
    condition     = alltrue([for document in values(var.documents) : try(length(base64encode(document.content)) <= 87384, false)])
    error_message = "documents[*].content has at most 64 KB. Invalid: ${join(", ", [for key, document in var.documents : key if !try(length(base64encode(document.content)) <= 87384, false)])}."
  }
}

variable "associations" {
  description = "State Manager: keeps something in place on the nodes, a document also on new ones, and reports compliance. By label: document (Command or Policy) or runbook (Automation), as a key of documents, a name such as AWS-UpdateSSMAgent, or an ARN. targets is one of all_nodes, node_ids, tags and resource_group. schedule is in UTC: rate(30 minutes) or longer, cron without months, or at(). run_now = false waits for the schedule, also after a change. calendars are Change Calendars that must be open: keys of documents, or ARNs. A runbook needs roles.automation, and with targets also target_parameter."
  type = map(object({
    document         = optional(string, null)
    runbook          = optional(string, null)
    document_version = optional(string, "$DEFAULT")
    parameters       = optional(map(string), {})
    targets = optional(object({
      all_nodes      = optional(bool, false)
      node_ids       = optional(list(string), [])
      tags           = optional(map(list(string)), {})
      resource_group = optional(string, null)
    }), null)
    target_parameter = optional(string, null)
    schedule         = optional(string, null)
    run_now          = optional(bool, true)
    max_concurrency  = optional(string, "10%")
    max_errors       = optional(string, "10%")
    severity         = optional(string, "UNSPECIFIED")
    calendars        = optional(set(string), null)
    output = optional(object({
      bucket_name = string
      prefix      = optional(string, null)
      region      = optional(string, null)
      kms_key_arn = optional(string, null)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, association in var.associations : association != null && can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,59}$", key))])
    error_message = "associations must not be null, and their names are 1 to 60 letters, digits, _ . and -, starting with a letter or digit. Got ${join(", ", keys(var.associations))}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try((association.document == null) != (association.runbook == null), false)])
    error_message = "associations[*] need exactly one of document and runbook. Invalid: ${join(", ", [for key, association in var.associations : key if !try((association.document == null) != (association.runbook == null), false)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(association.document == null || (contains(keys(var.documents), association.document) ? contains(["Command", "Policy"], var.documents[association.document].type) : can(regex("^((AWS|Amazon)[A-Za-z0-9_.-]+|arn:aws[a-z-]*:ssm:[a-z0-9-]+:([0-9]{12})?:document/[A-Za-z0-9_.-]+)$", association.document))), false)])
    error_message = "associations[*].document must be a key of documents with type Command or Policy, a name that starts with AWS or Amazon, or an ARN. Invalid: ${join(", ", [for key, association in var.associations : key if !try(association.document == null || (contains(keys(var.documents), association.document) ? contains(["Command", "Policy"], var.documents[association.document].type) : can(regex("^((AWS|Amazon)[A-Za-z0-9_.-]+|arn:aws[a-z-]*:ssm:[a-z0-9-]+:([0-9]{12})?:document/[A-Za-z0-9_.-]+)$", association.document))), false)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(association.runbook == null || (contains(keys(var.documents), association.runbook) ? var.documents[association.runbook].type == "Automation" : can(regex("^((AWS|Amazon)[A-Za-z0-9_.-]+|arn:aws[a-z-]*:ssm:[a-z0-9-]+:([0-9]{12})?:document/[A-Za-z0-9_.-]+)$", association.runbook))), false)])
    error_message = "associations[*].runbook must be a key of documents with type Automation, a name that starts with AWS or Amazon, or an ARN. Invalid: ${join(", ", [for key, association in var.associations : key if !try(association.runbook == null || (contains(keys(var.documents), association.runbook) ? var.documents[association.runbook].type == "Automation" : can(regex("^((AWS|Amazon)[A-Za-z0-9_.-]+|arn:aws[a-z-]*:ssm:[a-z0-9-]+:([0-9]{12})?:document/[A-Za-z0-9_.-]+)$", association.runbook))), false)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(can(regex("^([$]DEFAULT|[$]LATEST|[1-9][0-9]*)$", association.document_version)), false)])
    error_message = "associations[*].document_version must be $DEFAULT, $LATEST or a number. Invalid: ${join(", ", [for key, association in var.associations : key if !try(can(regex("^([$]DEFAULT|[$]LATEST|[1-9][0-9]*)$", association.document_version)), false)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(association.targets == null ? association.document == null : ((association.targets.all_nodes ? 1 : 0) + (length(association.targets.node_ids) > 0 ? 1 : 0) + (length(association.targets.tags) > 0 ? 1 : 0) + (association.targets.resource_group != null ? 1 : 0) == 1), false)])
    error_message = "associations[*].targets needs exactly one of all_nodes = true, node_ids, tags and resource_group. Only a runbook can be without targets. Invalid: ${join(", ", [for key, association in var.associations : key if !try(association.targets == null ? association.document == null : ((association.targets.all_nodes ? 1 : 0) + (length(association.targets.node_ids) > 0 ? 1 : 0) + (length(association.targets.tags) > 0 ? 1 : 0) + (association.targets.resource_group != null ? 1 : 0) == 1), false)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(association.targets == null ? true : length(association.targets.tags) <= 5 && alltrue([for values in values(association.targets.tags) : length(values) > 0 && length(values) <= 50]) && length(association.targets.node_ids) <= 50 && alltrue([for id in association.targets.node_ids : can(regex("^m?i-([0-9a-f]{8}|[0-9a-f]{17})$", id))]), false)])
    error_message = "associations[*].targets takes at most 5 tags with 1 to 50 values each, and at most 50 node_ids such as i-0123456789abcdef0 or mi-0123456789abcdef0. Invalid: ${join(", ", [for key, association in var.associations : key if !try(association.targets == null ? true : length(association.targets.tags) <= 5 && alltrue([for values in values(association.targets.tags) : length(values) > 0 && length(values) <= 50]) && length(association.targets.node_ids) <= 50 && alltrue([for id in association.targets.node_ids : can(regex("^m?i-([0-9a-f]{8}|[0-9a-f]{17})$", id))]), false)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try((association.runbook != null && association.targets != null) == (association.target_parameter != null), false)])
    error_message = "associations[*].target_parameter, such as InstanceId, is needed exactly when a runbook has targets. Invalid: ${join(", ", [for key, association in var.associations : key if !try((association.runbook != null && association.targets != null) == (association.target_parameter != null), false)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(association.schedule == null || can(regex("^(rate\\(((3[0-9]|[4-9][0-9]|[1-9][0-9]{2,}) minutes|1 hour|([2-9]|[1-9][0-9]+) hours|1 day|([2-9]|[12][0-9]|30) days)\\)|cron\\((0 )?[0-5]?[0-9] [0-9*/]+ [0-9*?LW]+ \\* [0-9A-Z*?L#]+ [0-9*]+\\)|cron\\((0 )?(0|\\*)/30 [0-9*/]+ [0-9*?LW]+ \\* [0-9A-Z*?L#]+ [0-9*]+\\)|at\\([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\\))$", association.schedule)), false)])
    error_message = "associations[*].schedule must be rate(...) from 30 minutes to 30 days, cron(<minute> <hour> <day> * <weekday> <year>) with one weekday and at least 30 minutes between two runs, or at(yyyy-mm-ddThh:mm:ss). Invalid: ${join(", ", [for key, association in var.associations : key if !try(association.schedule == null || can(regex("^(rate\\(((3[0-9]|[4-9][0-9]|[1-9][0-9]{2,}) minutes|1 hour|([2-9]|[1-9][0-9]+) hours|1 day|([2-9]|[12][0-9]|30) days)\\)|cron\\((0 )?[0-5]?[0-9] [0-9*/]+ [0-9*?LW]+ \\* [0-9A-Z*?L#]+ [0-9*]+\\)|cron\\((0 )?(0|\\*)/30 [0-9*/]+ [0-9*?LW]+ \\* [0-9A-Z*?L#]+ [0-9*]+\\)|at\\([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\\))$", association.schedule)), false)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(association.run_now || can(regex("^cron", association.schedule)), false)])
    error_message = "associations[*].run_now = false works only with a cron schedule. Invalid: ${join(", ", [for key, association in var.associations : key if !try(association.run_now || can(regex("^cron", association.schedule)), false)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(can(regex("^([1-9][0-9]*|[1-9][0-9]?%|100%)$", association.max_concurrency)) && can(regex("^([0-9]|[1-9][0-9]+|[0-9]%|[1-9][0-9]%|100%)$", association.max_errors)), false)])
    error_message = "associations[*].max_concurrency and max_errors must be a number such as 5 or a percentage such as 10%. Invalid: ${join(", ", [for key, association in var.associations : key if !try(can(regex("^([1-9][0-9]*|[1-9][0-9]?%|100%)$", association.max_concurrency)) && can(regex("^([0-9]|[1-9][0-9]+|[0-9]%|[1-9][0-9]%|100%)$", association.max_errors)), false)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(contains(["CRITICAL", "HIGH", "MEDIUM", "LOW", "UNSPECIFIED"], association.severity), false)])
    error_message = "associations[*].severity must be CRITICAL, HIGH, MEDIUM, LOW or UNSPECIFIED. Invalid: ${join(", ", [for key, association in var.associations : key if !try(contains(["CRITICAL", "HIGH", "MEDIUM", "LOW", "UNSPECIFIED"], association.severity), false)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(association.output == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", association.output.bucket_name)) && can(regex("^[A-Za-z0-9!_.*'()/-]{0,500}$", association.output.prefix == null ? "" : association.output.prefix)) && can(regex("^([a-z]{2,}(-[a-z]+)+-[0-9]+)?$", association.output.region == null ? "" : association.output.region)) && (association.output.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", association.output.kms_key_arn))), false)])
    error_message = "associations[*].output needs a valid bucket_name, and optional a prefix of at most 500 characters, a Region and the ARN of a KMS key. Invalid: ${join(", ", [for key, association in var.associations : key if !try(association.output == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", association.output.bucket_name)) && can(regex("^[A-Za-z0-9!_.*'()/-]{0,500}$", association.output.prefix == null ? "" : association.output.prefix)) && can(regex("^([a-z]{2,}(-[a-z]+)+-[0-9]+)?$", association.output.region == null ? "" : association.output.region)) && (association.output.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", association.output.kms_key_arn))), false)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(association.calendars == null ? true : length(association.calendars) > 0 && alltrue([for ref in association.calendars : contains(keys(var.documents), ref) ? var.documents[ref].type == "ChangeCalendar" : can(regex("^arn:aws[a-z-]*:ssm:[a-z0-9-]+:[0-9]{12}:document/[A-Za-z0-9_.-]+$", ref))]), false)])
    error_message = "associations[*].calendars must be keys of documents with type ChangeCalendar, or ARNs of such documents. Invalid: ${join(", ", [for key, association in var.associations : key if !try(association.calendars == null ? true : length(association.calendars) > 0 && alltrue([for ref in association.calendars : contains(keys(var.documents), ref) ? var.documents[ref].type == "ChangeCalendar" : can(regex("^arn:aws[a-z-]*:ssm:[a-z0-9-]+:[0-9]{12}:document/[A-Za-z0-9_.-]+$", ref))]), false)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(association.document == null || !contains(["AWS-ApplyPatchBaseline", "AWS-FindWindowsUpdates", "AWS-InstallMissingWindowsUpdates", "AWS-InstallSpecificWindowsUpdates", "AWS-ListWindowsInventory", "AWS-RunAnsiblePlaybook"], association.document), false)])
    error_message = "associations[*].document is a document that AWS no longer supports. Use AWS-RunPatchBaseline, AWS-InstallWindowsUpdates, AWS-GatherSoftwareInventory or AWS-ApplyAnsiblePlaybooks. Invalid: ${join(", ", [for key, association in var.associations : key if !try(association.document == null || !contains(["AWS-ApplyPatchBaseline", "AWS-FindWindowsUpdates", "AWS-InstallMissingWindowsUpdates", "AWS-InstallSpecificWindowsUpdates", "AWS-ListWindowsInventory", "AWS-RunAnsiblePlaybook"], association.document), false)])}."
  }
}

variable "maintenance_windows" {
  description = "Times in which work may happen, with a hard end, by label. schedule is cron with six fields, rate or at, in timezone (default UTC). In the last cutoff_hours no new task starts. tasks run in the order of priority (1 first), the same number at the same time. A task is a document (Command) or a runbook (Automation), and runs for each node in targets. run_once = true runs a runbook one time. For a Lambda function or a state machine use integration/eventbridge/scheduler."
  type = map(object({
    schedule       = string
    timezone       = optional(string, "Etc/UTC")
    duration_hours = optional(number, 3)
    cutoff_hours   = optional(number, 1)
    offset_days    = optional(number, null)
    start_date     = optional(string, null)
    end_date       = optional(string, null)
    description    = optional(string, null)
    enabled        = optional(bool, true)
    targets = optional(object({
      node_ids       = optional(list(string), [])
      tags           = optional(map(list(string)), {})
      resource_group = optional(string, null)
    }), null)
    tasks = map(object({
      document         = optional(string, null)
      runbook          = optional(string, null)
      document_version = optional(string, "$DEFAULT")
      parameters       = optional(map(list(string)), {})
      run_once         = optional(bool, false)
      priority         = optional(number, 1)
      max_concurrency  = optional(string, "10%")
      max_errors       = optional(string, "10%")
      timeout_seconds  = optional(number, 3600)
      cancel_at_cutoff = optional(bool, false)
      description      = optional(string, null)
      output = optional(object({
        bucket_name = string
        prefix      = optional(string, null)
        kms_key_arn = optional(string, null)
      }), null)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, window in var.maintenance_windows : window != null && can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,59}$", key))])
    error_message = "maintenance_windows must not be null, and their names are 1 to 60 letters, digits, _ . and -, starting with a letter or digit. Got ${join(", ", keys(var.maintenance_windows))}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(can(regex("^(cron\\(([^ ]+ ){5,6}[^ ]+\\)|rate\\([1-9][0-9]* (minutes?|hours?|days?)\\)|at\\([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}(:[0-9]{2})?\\))$", window.schedule)), false)])
    error_message = "maintenance_windows[*].schedule must be cron(<minute> <hour> <day> <month> <weekday> <year>), rate(7 days) or at(2030-01-31T22:00:00). Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(can(regex("^(cron\\(([^ ]+ ){5,6}[^ ]+\\)|rate\\([1-9][0-9]* (minutes?|hours?|days?)\\)|at\\([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}(:[0-9]{2})?\\))$", window.schedule)), false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(contains(range(1, 25), window.duration_hours) && contains(range(0, 24), window.cutoff_hours) && window.cutoff_hours < window.duration_hours, false)])
    error_message = "maintenance_windows[*].duration_hours must be 1 to 24, and cutoff_hours 0 to 23 and shorter. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(contains(range(1, 25), window.duration_hours) && contains(range(0, 24), window.cutoff_hours) && window.cutoff_hours < window.duration_hours, false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(window.offset_days == null ? true : contains(range(1, 7), window.offset_days) && startswith(window.schedule, "cron"), false)])
    error_message = "maintenance_windows[*].offset_days must be 1 to 6, and works only with a cron schedule. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(window.offset_days == null ? true : contains(range(1, 7), window.offset_days) && startswith(window.schedule, "cron"), false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(alltrue([for date in [window.start_date, window.end_date] : date == null || can(timeadd(date, "0s"))]), false)])
    error_message = "maintenance_windows[*].start_date and end_date must be times such as 2030-01-31T22:00:00Z. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(alltrue([for date in [window.start_date, window.end_date] : date == null || can(timeadd(date, "0s"))]), false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(window.targets == null ? true : ((false ? 1 : 0) + (length(window.targets.node_ids) > 0 ? 1 : 0) + (length(window.targets.tags) > 0 ? 1 : 0) + (window.targets.resource_group != null ? 1 : 0) == 1), false)])
    error_message = "maintenance_windows[*].targets needs exactly one of node_ids, tags and resource_group. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(window.targets == null ? true : ((false ? 1 : 0) + (length(window.targets.node_ids) > 0 ? 1 : 0) + (length(window.targets.tags) > 0 ? 1 : 0) + (window.targets.resource_group != null ? 1 : 0) == 1), false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(window.targets == null ? true : length(window.targets.tags) <= 5 && alltrue([for values in values(window.targets.tags) : length(values) > 0 && length(values) <= 50]) && length(window.targets.node_ids) <= 50 && alltrue([for id in window.targets.node_ids : can(regex("^m?i-([0-9a-f]{8}|[0-9a-f]{17})$", id))]), false)])
    error_message = "maintenance_windows[*].targets takes at most 5 tags with 1 to 50 values each, and at most 50 node_ids such as i-0123456789abcdef0 or mi-0123456789abcdef0. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(window.targets == null ? true : length(window.targets.tags) <= 5 && alltrue([for values in values(window.targets.tags) : length(values) > 0 && length(values) <= 50]) && length(window.targets.node_ids) <= 50 && alltrue([for id in window.targets.node_ids : can(regex("^m?i-([0-9a-f]{8}|[0-9a-f]{17})$", id))]), false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(length(window.description == null ? "xxx" : window.description) <= 128 && alltrue([for task in values(window.tasks) : length(task.description == null ? "x" : task.description) >= 1 && length(task.description == null ? "x" : task.description) <= 128]), false)])
    error_message = "maintenance_windows[*].description and the description of a task have at most 128 characters. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(length(window.description == null ? "xxx" : window.description) <= 128 && alltrue([for task in values(window.tasks) : length(task.description == null ? "x" : task.description) >= 1 && length(task.description == null ? "x" : task.description) <= 128]), false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(length(window.tasks) > 0 && alltrue([for key in keys(window.tasks) : can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,59}$", key))]), false)])
    error_message = "maintenance_windows[*].tasks needs at least one task, with a name of 1 to 60 letters, digits, _ . and -. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(length(window.tasks) > 0 && alltrue([for key in keys(window.tasks) : can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,59}$", key))]), false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(alltrue([for task in values(window.tasks) : (task.document == null) != (task.runbook == null)]), false)])
    error_message = "maintenance_windows[*].tasks[*] need exactly one of document and runbook. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(alltrue([for task in values(window.tasks) : (task.document == null) != (task.runbook == null)]), false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(alltrue([for task in values(window.tasks) : (task.document == null ? true : contains(keys(var.documents), task.document) ? var.documents[task.document].type == "Command" : can(regex("^((AWS|Amazon)[A-Za-z0-9_.-]+|arn:aws[a-z-]*:ssm:[a-z0-9-]+:([0-9]{12})?:document/[A-Za-z0-9_.-]+)$", task.document))) && (task.runbook == null ? true : contains(keys(var.documents), task.runbook) ? var.documents[task.runbook].type == "Automation" : can(regex("^((AWS|Amazon)[A-Za-z0-9_.-]+|arn:aws[a-z-]*:ssm:[a-z0-9-]+:([0-9]{12})?:document/[A-Za-z0-9_.-]+)$", task.runbook)))]), false)])
    error_message = "maintenance_windows[*].tasks[*].document must be a key of documents with type Command, and runbook one with type Automation. Both also take a name that starts with AWS or Amazon, or an ARN. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(alltrue([for task in values(window.tasks) : (task.document == null ? true : contains(keys(var.documents), task.document) ? var.documents[task.document].type == "Command" : can(regex("^((AWS|Amazon)[A-Za-z0-9_.-]+|arn:aws[a-z-]*:ssm:[a-z0-9-]+:([0-9]{12})?:document/[A-Za-z0-9_.-]+)$", task.document))) && (task.runbook == null ? true : contains(keys(var.documents), task.runbook) ? var.documents[task.runbook].type == "Automation" : can(regex("^((AWS|Amazon)[A-Za-z0-9_.-]+|arn:aws[a-z-]*:ssm:[a-z0-9-]+:([0-9]{12})?:document/[A-Za-z0-9_.-]+)$", task.runbook)))]), false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(alltrue([for task in values(window.tasks) : task.document == null || window.targets != null && !task.run_once]), false)])
    error_message = "maintenance_windows[*].tasks[*] with a document need targets in the window, and cannot have run_once. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(alltrue([for task in values(window.tasks) : task.document == null || window.targets != null && !task.run_once]), false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(alltrue([for task in values(window.tasks) : window.targets == null || task.run_once || task.runbook == null || anytrue([for values in values(task.parameters) : anytrue([for value in values : can(regex("\\{\\{ ?(RESOURCE_ID|TARGET_ID) ?\\}\\}", value))])])]), false)])
    error_message = "maintenance_windows[*].tasks[*] with a runbook run for each node, so one of the parameters must be {{RESOURCE_ID}}, such as InstanceId = [\"{{RESOURCE_ID}}\"]. Set run_once = true to run it one time. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(alltrue([for task in values(window.tasks) : window.targets == null || task.run_once || task.runbook == null || anytrue([for values in values(task.parameters) : anytrue([for value in values : can(regex("\\{\\{ ?(RESOURCE_ID|TARGET_ID) ?\\}\\}", value))])])]), false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(alltrue([for task in values(window.tasks) : task.priority >= 1 && floor(task.priority) == task.priority && task.timeout_seconds >= 30 && task.timeout_seconds <= 2592000 && floor(task.timeout_seconds) == task.timeout_seconds]), false)])
    error_message = "maintenance_windows[*].tasks[*].priority must be a whole number from 1, and timeout_seconds one from 30 to 2,592,000. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(alltrue([for task in values(window.tasks) : task.priority >= 1 && floor(task.priority) == task.priority && task.timeout_seconds >= 30 && task.timeout_seconds <= 2592000 && floor(task.timeout_seconds) == task.timeout_seconds]), false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(alltrue([for task in values(window.tasks) : can(regex("^([1-9][0-9]*|[1-9][0-9]?%|100%)$", task.max_concurrency)) && can(regex("^([0-9]|[1-9][0-9]+|[0-9]%|[1-9][0-9]%|100%)$", task.max_errors)) && can(regex("^([$]DEFAULT|[$]LATEST|[1-9][0-9]*)$", task.document_version))]), false)])
    error_message = "maintenance_windows[*].tasks[*].max_concurrency and max_errors must be a number such as 5 or a percentage such as 10%, and document_version $DEFAULT, $LATEST or a number. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(alltrue([for task in values(window.tasks) : can(regex("^([1-9][0-9]*|[1-9][0-9]?%|100%)$", task.max_concurrency)) && can(regex("^([0-9]|[1-9][0-9]+|[0-9]%|[1-9][0-9]%|100%)$", task.max_errors)) && can(regex("^([$]DEFAULT|[$]LATEST|[1-9][0-9]*)$", task.document_version))]), false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(alltrue([for task in values(window.tasks) : task.output == null ? true : task.document != null && can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", task.output.bucket_name)) && can(regex("^[A-Za-z0-9!_.*'()/-]{0,500}$", task.output.prefix == null ? "" : task.output.prefix)) && (task.output.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", task.output.kms_key_arn)))]), false)])
    error_message = "maintenance_windows[*].tasks[*].output is for a document, and needs a valid bucket_name, and optional a prefix of at most 500 characters and the ARN of a KMS key. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(alltrue([for task in values(window.tasks) : task.output == null ? true : task.document != null && can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", task.output.bucket_name)) && can(regex("^[A-Za-z0-9!_.*'()/-]{0,500}$", task.output.prefix == null ? "" : task.output.prefix)) && (task.output.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", task.output.kms_key_arn)))]), false)])}."
  }

  validation {
    condition     = alltrue([for window in values(var.maintenance_windows) : try(alltrue([for task in values(window.tasks) : task.document == null || !contains(["AWS-ApplyPatchBaseline", "AWS-FindWindowsUpdates", "AWS-InstallMissingWindowsUpdates", "AWS-InstallSpecificWindowsUpdates", "AWS-ListWindowsInventory", "AWS-RunAnsiblePlaybook"], task.document)]), false)])
    error_message = "maintenance_windows[*].tasks[*].document is a document that AWS no longer supports. Use AWS-RunPatchBaseline, AWS-InstallWindowsUpdates, AWS-GatherSoftwareInventory or AWS-ApplyAnsiblePlaybooks. Invalid: ${join(", ", [for key, window in var.maintenance_windows : key if !try(alltrue([for task in values(window.tasks) : task.document == null || !contains(["AWS-ApplyPatchBaseline", "AWS-FindWindowsUpdates", "AWS-InstallMissingWindowsUpdates", "AWS-InstallSpecificWindowsUpdates", "AWS-ListWindowsInventory", "AWS-RunAnsiblePlaybook"], task.document)]), false)])}."
  }
}

variable "roles" {
  description = "The two roles of this module. maintenance_window runs the tasks of maintenance_windows and gets only the rights for them. automation is what your runbooks may do: write its statements here, because AWS cannot derive them from a runbook. managed_policy_arns and permissions_boundary_arn extend a role; role = { arn } uses your own. Both must trust ssm.amazonaws.com."
  type = object({
    maintenance_window = optional(object({
      role                     = optional(object({ arn = string }), null)
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string, null)
    }), {})
    automation = optional(object({
      role = optional(object({ arn = string }), null)
      statements = optional(map(object({
        effect    = optional(string, "Allow")
        actions   = list(string)
        resources = list(string)
        conditions = optional(list(object({
          test     = string
          variable = string
          values   = list(string)
        })), [])
      })), {})
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string, null)
    }), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for settings in [var.roles.maintenance_window.role, var.roles.automation.role] : settings == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", settings.arn))])
    error_message = "roles[*].role.arn must be the ARN of an IAM role."
  }

  validation {
    condition = (
      (var.roles.maintenance_window.role == null || length(var.roles.maintenance_window.managed_policy_arns) == 0 && var.roles.maintenance_window.permissions_boundary_arn == null) &&
      (var.roles.automation.role == null || length(var.roles.automation.managed_policy_arns) + length(var.roles.automation.statements) == 0 && var.roles.automation.permissions_boundary_arn == null)
    )
    error_message = "roles[*].statements, managed_policy_arns and permissions_boundary_arn belong to the role of the module. Leave them out together with role."
  }

  validation {
    condition = (
      var.roles.automation.role != null || length(var.roles.automation.statements) + length(var.roles.automation.managed_policy_arns) > 0 ||
      alltrue(concat(
        [for association in values(var.associations) : association.runbook == null || contains(keys(association.parameters), "AutomationAssumeRole")],
        flatten([for window in values(var.maintenance_windows) : [for task in values(window.tasks) : task.runbook == null || contains(keys(task.parameters), "AutomationAssumeRole")]]),
      ))
    )
    error_message = "A runbook needs to know what it may do: set roles.automation.statements, managed_policy_arns or role, or the parameter AutomationAssumeRole of the runbook."
  }
}

variable "task_logs" {
  description = "Log group with the output of the document tasks of maintenance_windows, off by default. Kept for 3 days, encrypted as encryption says. Associations can write only to S3, see output."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.task_logs.retention_in_days)
    error_message = "task_logs.retention_in_days must be a retention of CloudWatch Logs, such as 1, 3, 7, 30, 90 or 365, or 0 for never expire. Got ${var.task_logs.retention_in_days}."
  }

  validation {
    condition     = !var.task_logs.create || length(flatten([for window in values(var.maintenance_windows) : [for task in values(window.tasks) : task if task.document != null]])) > 0
    error_message = "task_logs needs a task with a document in maintenance_windows."
  }
}

variable "data_syncs" {
  description = "Resource data syncs: copy the inventory and the patch state of all nodes of this account and Region to an S3 bucket, by label. Off by default. region is the Region of the bucket (default this one), kms_key_arn the key of the bucket. share_with_organization = true is for a bucket of the whole organization: call the module in each account and Region, see the README for the bucket policy. The policies of the bucket and of its key must allow ssm.amazonaws.com. A change replaces the sync."
  type = map(object({
    bucket_name             = string
    region                  = optional(string, null)
    prefix                  = optional(string, null)
    kms_key_arn             = optional(string, null)
    share_with_organization = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, sync in var.data_syncs : sync != null && can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 64])
    error_message = "data_syncs must not be null, their names have letters, digits, _ . and -, and <application>-<environment>-<name>-<key> is at most 64 characters. Got ${join(", ", keys(var.data_syncs))}."
  }

  validation {
    condition     = alltrue([for sync in values(var.data_syncs) : try(can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", sync.bucket_name)) && can(regex("^[A-Za-z0-9!_.*'()/-]{0,256}$", sync.prefix == null ? "" : sync.prefix)) && can(regex("^([a-z]{2,}(-[a-z]+)+-[0-9]+)?$", sync.region == null ? "" : sync.region)), false)])
    error_message = "data_syncs[*] need a valid bucket_name, and optional a Region and a prefix of at most 256 characters. Invalid: ${join(", ", [for key, sync in var.data_syncs : key if !try(can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", sync.bucket_name)) && can(regex("^[A-Za-z0-9!_.*'()/-]{0,256}$", sync.prefix == null ? "" : sync.prefix)) && can(regex("^([a-z]{2,}(-[a-z]+)+-[0-9]+)?$", sync.region == null ? "" : sync.region)), false)])}."
  }

  validation {
    condition     = alltrue([for sync in values(var.data_syncs) : try(sync.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", sync.kms_key_arn)), false)])
    error_message = "data_syncs[*].kms_key_arn must be the ARN of a KMS key, not an alias. Invalid: ${join(", ", [for key, sync in var.data_syncs : key if !try(sync.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", sync.kms_key_arn)), false)])}."
  }
}

variable "alerts" {
  description = "Messages about failed runs of this module to an SNS topic, by your own label, off by default. events: association_failed and window_failed; default both. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["association_failed", "window_failed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-node-management-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-node-management-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["association_failed", "window_failed"])) == 0, false)])
    error_message = "alerts[*].events takes association_failed and window_failed, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }
}
