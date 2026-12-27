variable "application" {
  description = "First part of the name <application>-<environment>-<name>."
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
  description = "Last part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 191
    error_message = "The rendered name <application>-<environment>-<name> must be at most 191 characters, which leaves room for the key. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "licenses" {
  description = "Licenses that you own (BYOL), by label. counting_type is vCPU, Instance, Core or Socket. count is how many you have; hard_limit stops new instances when they are used up. rules maps a rule to its value, such as minimumVcpus = \"4\". resource_arns maps a label to the ARN of an AMI, instance or host that uses the license."
  type = map(object({
    counting_type = string
    count         = optional(number, null)
    hard_limit    = optional(bool, false)
    description   = optional(string, null)
    rules         = optional(map(string), {})
    resource_arns = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.licenses) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "licenses keys start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.licenses) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for item in values(var.licenses) : item != null])
    error_message = "licenses entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, item in var.licenses : key if item == null])}."
  }

  validation {
    condition     = alltrue([for key, item in var.licenses : item == null || try(contains(["vCPU", "Instance", "Core", "Socket"], item.counting_type), false)])
    error_message = "licenses counting_type must be vCPU, Instance, Core or Socket. Invalid keys: ${join(", ", [for key, item in var.licenses : key if !(item == null || try(contains(["vCPU", "Instance", "Core", "Socket"], item.counting_type), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.licenses : item == null || try(item.count == null || (item.count >= 1 && floor(item.count) == item.count), false)])
    error_message = "licenses count must be a whole number of 1 or more, because the provider does not send 0 to AWS. Invalid keys: ${join(", ", [for key, item in var.licenses : key if !(item == null || try(item.count == null || (item.count >= 1 && floor(item.count) == item.count), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.licenses : item == null || try(!item.hard_limit || item.count != null, false)])
    error_message = "licenses hard_limit needs count. Invalid keys: ${join(", ", [for key, item in var.licenses : key if !(item == null || try(!item.hard_limit || item.count != null, false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.licenses : item == null || try(alltrue([for rule, value in item.rules : contains(local.rule_names[item.counting_type], rule) && can(regex(local.rule_values[rule], value))]), false)])
    error_message = "licenses rules must be rules that AWS has for the counting_type, with a value that fits. See the README. Invalid keys: ${join(", ", [for key, item in var.licenses : key if !(item == null || try(alltrue([for rule, value in item.rules : contains(local.rule_names[item.counting_type], rule) && can(regex(local.rule_values[rule], value))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.licenses : item == null || try(!contains(["Core", "Socket"], item.counting_type) || lookup(item.rules, "allowedTenancy", "EC2-DedicatedHost") == "EC2-DedicatedHost", false)])
    error_message = "licenses rules allowedTenancy must be EC2-DedicatedHost for counting_type Core and Socket: AWS wants Dedicated Hosts for them. Invalid keys: ${join(", ", [for key, item in var.licenses : key if !(item == null || try(!contains(["Core", "Socket"], item.counting_type) || lookup(item.rules, "allowedTenancy", "EC2-DedicatedHost") == "EC2-DedicatedHost", false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.licenses : item == null || try(item.description == null || length(trimspace(item.description)) > 0, false)])
    error_message = "licenses description must not be empty. Leave it out instead. Invalid keys: ${join(", ", [for key, item in var.licenses : key if !(item == null || try(item.description == null || length(trimspace(item.description)) > 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.licenses : item == null || try(length(distinct(values(item.resource_arns))) == length(item.resource_arns) && alltrue([for arn in values(item.resource_arns) : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:([0-9]{12})?:.+$", arn))]), false)])
    error_message = "licenses resource_arns must be ARNs, each only once. Invalid keys: ${join(", ", [for key, item in var.licenses : key if !(item == null || try(length(distinct(values(item.resource_arns))) == length(item.resource_arns) && alltrue([for arn in values(item.resource_arns) : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:([0-9]{12})?:.+$", arn))]), false))])}."
  }
}

variable "grants" {
  description = "Shares licenses that a seller or AWS Marketplace gave you, by label. license_arn is the license. share_with is an account ID, or the ARN of the organization or an OU. allowed_operations is what they may do, and must be part of what the license allows you. Works only in us-east-1."
  type = map(object({
    license_arn        = string
    share_with         = string
    allowed_operations = set(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.grants) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "grants keys start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.grants) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for item in values(var.grants) : item != null])
    error_message = "grants entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, item in var.grants : key if item == null])}."
  }

  validation {
    condition     = alltrue([for key, item in var.grants : item == null || try(can(regex("^arn:aws[a-z-]*:license-manager::[0-9]{12}:license:l-[0-9a-f]+$", item.license_arn)), false)])
    error_message = "grants license_arn must be the ARN of a license, arn:aws:license-manager::<account>:license:l-... Invalid keys: ${join(", ", [for key, item in var.grants : key if !(item == null || try(can(regex("^arn:aws[a-z-]*:license-manager::[0-9]{12}:license:l-[0-9a-f]+$", item.license_arn)), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.grants : item == null || try(can(regex("^([0-9]{12}|arn:aws[a-z-]*:organizations::[0-9]{12}:(organization/o-[a-z0-9]{10,32}|ou/o-[a-z0-9]{10,32}/ou-[a-z0-9]{4,32}-[a-z0-9]{8,32}))$", item.share_with)), false)])
    error_message = "grants share_with must be a 12-digit account ID, or the ARN of the organization or an OU. Invalid keys: ${join(", ", [for key, item in var.grants : key if !(item == null || try(can(regex("^([0-9]{12}|arn:aws[a-z-]*:organizations::[0-9]{12}:(organization/o-[a-z0-9]{10,32}|ou/o-[a-z0-9]{10,32}/ou-[a-z0-9]{4,32}-[a-z0-9]{8,32}))$", item.share_with)), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.grants : item == null || try(length(item.allowed_operations) > 0 && length(setsubtract(item.allowed_operations, ["CheckInLicense", "CheckoutBorrowLicense", "CheckoutLicense", "CreateGrant", "CreateToken", "ExtendConsumptionLicense", "ListPurchasedLicenses", "ListReceivedLicenses"])) == 0, false)])
    error_message = "grants allowed_operations needs at least one of CheckInLicense, CheckoutBorrowLicense, CheckoutLicense, CreateGrant, CreateToken, ExtendConsumptionLicense, ListPurchasedLicenses and ListReceivedLicenses. Invalid keys: ${join(", ", [for key, item in var.grants : key if !(item == null || try(length(item.allowed_operations) > 0 && length(setsubtract(item.allowed_operations, ["CheckInLicense", "CheckoutBorrowLicense", "CheckoutLicense", "CreateGrant", "CreateToken", "ExtendConsumptionLicense", "ListPurchasedLicenses", "ListReceivedLicenses"])) == 0, false))])}."
  }
}

variable "accept_grants" {
  description = "In the account that receives a license: label to the ARN of the grant. Not needed when the organization accepts grants by itself."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.accept_grants) : try(can(regex("^arn:aws[a-z-]*:license-manager::[0-9]{12}:grant:g-[0-9a-f]+$", arn)), false)])
    error_message = "accept_grants must be ARNs of grants, arn:aws:license-manager::<account>:grant:g-... Invalid keys: ${join(", ", [for key, arn in var.accept_grants : key if !try(can(regex("^arn:aws[a-z-]*:license-manager::[0-9]{12}:grant:g-[0-9a-f]+$", arn)), false)])}."
  }
}

variable "alarms" {
  description = "Alarms on licenses with a count, off by default: set create = true. disabled and thresholds use the alarm keys <license>_usage. A threshold is the used share in percent, 90 by default."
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
    condition     = alltrue([for key in var.alarms.disabled : contains(local.alarm_keys, key)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for key in var.alarms.disabled : key if !contains(local.alarm_keys, key)])}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(local.alarm_keys, key)])
    error_message = "alarms.thresholds has unknown keys: ${join(", ", [for key in keys(var.alarms.thresholds) : key if !contains(local.alarm_keys, key)])}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : try(value > 0 && value <= 100, false)])
    error_message = "alarms.thresholds must be above 0 and at most 100 percent. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if !try(value > 0 && value <= 100, false)])}."
  }
}

variable "alerts" {
  description = "Messages about events, by label. Each sends the events in events to an SNS topic. enabled = false pauses it. The topic must allow events.amazonaws.com. expired: a license ran out. token: a token expires within 15 days. grant: a shared license waits for acceptance. AWS sends these only for licenses from a seller, in the home Region of the license."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["expired", "token", "grant"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.alerts) : can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-license-manager-${key}") <= 56])
    error_message = "alerts keys start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-license-manager-<key> must be at most 56 characters. Invalid keys: ${join(", ", [for key in keys(var.alerts) : key if !(can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-license-manager-${key}") <= 56)])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, alert in var.alerts : key if !try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : alert == null || try(length(alert.events) > 0 && length(setsubtract(alert.events, ["expired", "token", "grant"])) == 0, false)])
    error_message = "alerts events needs at least one of expired, token, grant. Invalid keys: ${join(", ", [for key, alert in var.alerts : key if !(alert == null || try(length(alert.events) > 0 && length(setsubtract(alert.events, ["expired", "token", "grant"])) == 0, false))])}."
  }
}
