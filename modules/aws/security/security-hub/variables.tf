variable "application" {
  description = "First part of the rule names and Name tags <application>-<environment>-<name>-<key>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ . -. Got \"${var.application}\"."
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
  description = "Last part of the rule names and Name tags <application>-<environment>-<name>-<key>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 191
    error_message = "The rendered name <application>-<environment>-<name> must be at most 191 characters, which leaves room for the key in the Name tag. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9+=._:/-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits and + = . _ : / -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9+=._:/-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "enabled" {
  description = "Turns Security Hub on in this account and Region. Set false where an organization policy already does it."
  type        = bool
  default     = true
  nullable    = false
}

variable "plan" {
  description = "Security Hub plan: free, or essentials, which AWS bills for each resource. essentials allows network_scanning. With enabled = false this changes nothing in AWS; set it to the plan that the organization policy gives this account."
  type        = string
  default     = "free"
  nullable    = false

  validation {
    condition     = contains(["free", "essentials"], var.plan)
    error_message = "plan must be free or essentials. Got \"${var.plan}\"."
  }
}

variable "network_scanning" {
  description = "Network scanning, which checks what the internet can reach. Needs plan = essentials. true or false sets it; null leaves it alone, also when an organization policy controls it."
  type        = bool
  default     = null

  validation {
    condition     = var.network_scanning == null || var.plan == "essentials"
    error_message = "network_scanning needs plan = \"essentials\", which is paid. Got plan \"${var.plan}\"."
  }
}

variable "aggregation" {
  description = "Collects findings of other Regions in this Region. mode is required: ALL_REGIONS, ALL_REGIONS_EXCEPT_SPECIFIED or SPECIFIED_REGIONS; regions is the list for the last two. Needed for automation_rules. null turns it off."
  type = object({
    mode    = string
    regions = optional(set(string), [])
  })
  default = null

  validation {
    condition     = var.aggregation == null || try(contains(["ALL_REGIONS", "ALL_REGIONS_EXCEPT_SPECIFIED", "SPECIFIED_REGIONS"], var.aggregation.mode), false)
    error_message = "aggregation.mode must be ALL_REGIONS, ALL_REGIONS_EXCEPT_SPECIFIED or SPECIFIED_REGIONS. Got \"${try(coalesce(var.aggregation.mode, "null"), "null")}\"."
  }

  validation {
    condition     = var.aggregation == null || try((var.aggregation.mode == "ALL_REGIONS") == (length(var.aggregation.regions) == 0), false)
    error_message = "aggregation.regions must be empty with ALL_REGIONS, and set with the other modes. Got ${try(length(var.aggregation.regions), 0)} Regions."
  }

  validation {
    condition     = var.aggregation == null || try(alltrue([for region in var.aggregation.regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))]), false)
    error_message = "aggregation.regions must be Region names such as eu-west-1. Got: ${try(join(", ", [for region in var.aggregation.regions : coalesce(region, "null")]), "null")}."
  }
}

variable "automation_rules" {
  description = "Rules that change findings as they arrive. Per label: order, lowest first; criteria_json, the OCSF filter; and either update, the new severity_id, status_id and comment, or ticket_connector_arn, a connector of Security Hub to Jira Cloud or ServiceNow, which then opens a ticket."
  type = map(object({
    description   = string
    order         = number
    enabled       = optional(bool, true)
    criteria_json = string
    update = optional(object({
      severity_id = optional(number, null)
      status_id   = optional(number, null)
      comment     = optional(string, null)
    }), null)
    ticket_connector_arn = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.automation_rules) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "automation_rules keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.automation_rules) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.automation_rules) : rule != null])
    error_message = "automation_rules entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, rule in var.automation_rules : key if rule == null])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.automation_rules : rule == null || try(length(trimspace(rule.description)) > 0, false)])
    error_message = "automation_rules[*].description must not be empty. Invalid keys: ${join(", ", [for key, rule in var.automation_rules : key if !(rule == null || try(length(trimspace(rule.description)) > 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.automation_rules : rule == null || try(rule.order >= 1 && rule.order <= 1000, false)])
    error_message = "automation_rules[*].order must be from 1 to 1000. Invalid keys: ${join(", ", [for key, rule in var.automation_rules : key if !(rule == null || try(rule.order >= 1 && rule.order <= 1000, false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.automation_rules : rule == null || try(can(keys(jsondecode(rule.criteria_json))), false)])
    error_message = "automation_rules[*].criteria_json must be a JSON object. Use jsonencode. Invalid keys: ${join(", ", [for key, rule in var.automation_rules : key if !(rule == null || try(can(keys(jsondecode(rule.criteria_json))), false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.automation_rules : rule == null || try(rule.update == null && rule.ticket_connector_arn != null, false) || try(try(length([for value in values(rule.update) : value if value != null]) > 0 && (rule.update.severity_id == null || contains([0, 1, 2, 3, 4, 5, 6, 99], rule.update.severity_id)) && (rule.update.status_id == null || contains([0, 1, 2, 3, 4, 5, 6, 99], rule.update.status_id)), false), false)])
    error_message = "automation_rules[*].update needs severity_id, status_id or comment, or use ticket_connector_arn in its place. The IDs are 0 to 6 or 99. Invalid keys: ${join(", ", [for key, rule in var.automation_rules : key if !(rule == null || try(rule.update == null && rule.ticket_connector_arn != null, false) || try(try(length([for value in values(rule.update) : value if value != null]) > 0 && (rule.update.severity_id == null || contains([0, 1, 2, 3, 4, 5, 6, 99], rule.update.severity_id)) && (rule.update.status_id == null || contains([0, 1, 2, 3, 4, 5, 6, 99], rule.update.status_id)), false), false))])}."
  }

  validation {
    condition     = length([for key, rule in var.automation_rules : key if rule == null ? false : rule.ticket_connector_arn == null ? false : rule.update != null || !can(regex("^arn:aws[a-z-]*:securityhub:[a-z0-9-]+:[0-9]{12}:.+$", rule.ticket_connector_arn))]) == 0
    error_message = "automation_rules[*].ticket_connector_arn must be the ARN of a connector of Security Hub, and cannot be used with update, because AWS allows one action for each rule. Invalid keys: ${join(", ", [for key, rule in var.automation_rules : key if rule == null ? false : rule.ticket_connector_arn == null ? false : rule.update != null || !can(regex("^arn:aws[a-z-]*:securityhub:[a-z0-9-]+:[0-9]{12}:.+$", rule.ticket_connector_arn))])}."
  }

  validation {
    condition     = length(var.automation_rules) == 0 || var.aggregation != null
    error_message = "automation_rules need aggregation: AWS accepts them only in the aggregation Region."
  }
}

variable "alerts" {
  description = "Messages about findings, by label. Each sends the findings that match all its filters to an SNS topic: severities, and account_ids and products if set. enabled = false pauses it. The topic must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    severities    = optional(set(string), ["Critical"])
    account_ids   = optional(set(string), [])
    products      = optional(set(string), [])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.alerts) : can(regex("^[a-z][a-z0-9_-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-security-hub-${key}") <= 64])
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, and <application>-<environment>-<name>-security-hub-<key> must be at most 64 characters. Invalid keys: ${join(", ", [for key in keys(var.alerts) : key if !(can(regex("^[a-z][a-z0-9_-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-security-hub-${key}") <= 64)])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, alert in var.alerts : key if !try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : alert == null || try(length(alert.severities) > 0 && length(setsubtract(alert.severities, ["Unknown", "Informational", "Low", "Medium", "High", "Critical", "Fatal", "Other"])) == 0, false)])
    error_message = "alerts severities needs at least one of Unknown, Informational, Low, Medium, High, Critical, Fatal and Other, written like this. Invalid keys: ${join(", ", [for key, alert in var.alerts : key if !(alert == null || try(length(alert.severities) > 0 && length(setsubtract(alert.severities, ["Unknown", "Informational", "Low", "Medium", "High", "Critical", "Fatal", "Other"])) == 0, false))])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : alert == null || try(alltrue([for id in alert.account_ids : can(regex("^[0-9]{12}$", id))]), false)])
    error_message = "alerts account_ids must be account IDs of 12 digits. Invalid keys: ${join(", ", [for key, alert in var.alerts : key if !(alert == null || try(alltrue([for id in alert.account_ids : can(regex("^[0-9]{12}$", id))]), false))])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : alert == null || try(alltrue([for product in alert.products : length(trimspace(product)) > 0]), false)])
    error_message = "alerts products must not have empty names. Invalid keys: ${join(", ", [for key, alert in var.alerts : key if !(alert == null || try(alltrue([for product in alert.products : length(trimspace(product)) > 0]), false))])}."
  }
}

variable "finding_logs" {
  description = "Copies every finding, in every status and severity, to a CloudWatch log group. Off by default, because AWS charges for each GB. Turn it on in the aggregation Region only."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.finding_logs.retention_in_days)
    error_message = "finding_logs.retention_in_days must be a number of days that CloudWatch Logs allows, such as 7, 30, 90 or 365. Got ${var.finding_logs.retention_in_days}."
  }

  validation {
    condition     = !var.finding_logs.create || can(regex("^[A-Za-z0-9_-]{1,51}$", "${var.application}-${var.environment}-${var.name}"))
    error_message = "With finding_logs the name <application>-<environment>-<name> must be at most 51 characters, without a dot. Got \"${var.application}-${var.environment}-${var.name}\"."
  }
}

variable "encryption" {
  description = "Encryption of the log group of finding_logs: customer_key uses kms_key_arn, aws_key uses a key that AWS owns."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your key for the log group. Needed only when finding_logs.create is true and encryption is customer_key. Its policy must allow CloudWatch Logs. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.finding_logs.create && var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when finding_logs.create is true and encryption is customer_key."
  }
}
