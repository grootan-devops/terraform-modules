variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. The certificate has no name in AWS, only tags."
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

variable "domain_name" {
  description = "Main name of the certificate, such as example.com or *.example.com, in lowercase. A change makes a new certificate."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^([*][.])?([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?[.])+[a-z0-9-]{2,63}$", var.domain_name)) && length(var.domain_name) <= 253
    error_message = "domain_name must be a domain in lowercase, such as example.com or *.example.com. Got \"${var.domain_name}\"."
  }

  validation {
    condition     = var.private_ca != null || length(var.domain_name) <= 64
    error_message = "domain_name can have at most 64 characters, because it is the common name. Put longer names in other_names. Got ${length(var.domain_name)}."
  }
}

variable "other_names" {
  description = "More names on the same certificate, such as www.example.com or *.example.com. A wildcard covers one level and not the domain itself. A change makes a new certificate."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for name in var.other_names : can(regex("^([*][.])?([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?[.])+[a-z0-9-]{2,63}$", name)) && length(name) <= 253])
    error_message = "other_names must be domains in lowercase, such as www.example.com."
  }

  validation {
    condition     = length(distinct(concat([var.domain_name], var.other_names))) == length(var.other_names) + 1
    error_message = "other_names has a name twice, or repeats domain_name."
  }

  validation {
    condition     = length(var.other_names) <= 99
    error_message = "other_names allows 99 names. AWS starts with a quota of 10 names for each certificate. Got ${length(var.other_names)}."
  }
}

variable "validation" {
  description = "How you prove that the names are yours. dns (default) writes the records in your Route 53 zone. dns_elsewhere gives you the records in validation_records, for another DNS service. email sends a mail to the owner of the domain; it does not renew by itself, and AWS ends it during 2027, also for renewals, so avoid it."
  type        = string
  default     = "dns"
  nullable    = false

  validation {
    condition     = contains(["dns", "dns_elsewhere", "email"], var.validation)
    error_message = "validation must be dns, dns_elsewhere or email. Got \"${var.validation}\"."
  }

  validation {
    condition     = var.private_ca == null || var.validation == "dns"
    error_message = "validation does not work with private_ca: a private authority asks for no proof. Leave it out."
  }
}

variable "zone_id" {
  description = "ID of the public Route 53 zone of the names, from network/route53/zone. Needed with validation dns."
  type        = string
  default     = null

  validation {
    condition     = var.zone_id == null ? true : can(regex("^Z[A-Z0-9]{1,31}$", var.zone_id))
    error_message = "zone_id must be the ID of a hosted zone, such as Z0123456789ABCDEFGHIJ. Got \"${coalesce(var.zone_id, "null")}\"."
  }

  validation {
    condition     = (var.zone_id != null) == (var.validation == "dns" && var.private_ca == null)
    error_message = "zone_id is needed with validation dns, and must be left out with dns_elsewhere, email and private_ca."
  }
}

variable "other_zone_ids" {
  description = "Zones of names that are not in zone_id, by name of other_names, such as { \"example.net\" = module.net_zone.id }."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length([for key, value in var.other_zone_ids : key if !contains(concat([var.domain_name], var.other_names), key) || !can(regex("^Z[A-Z0-9]{1,31}$", value)) || var.validation != "dns"]) == 0
    error_message = "other_zone_ids keys must be names of this certificate, and values IDs of hosted zones. It works only with validation dns. Invalid keys: ${join(", ", [for key, value in var.other_zone_ids : key if !contains(concat([var.domain_name], var.other_names), key) || !can(regex("^Z[A-Z0-9]{1,31}$", value)) || var.validation != "dns"])}."
  }
}

variable "email_domain" {
  description = "Domain that gets the mail with validation email, such as example.com for shop.example.com. Without it, each name itself."
  type        = string
  default     = null

  validation {
    condition     = var.email_domain == null ? true : var.validation == "email" && alltrue([for name in concat([var.domain_name], var.other_names) : trimprefix(name, "*.") == var.email_domain || endswith(name, ".${var.email_domain}")])
    error_message = "email_domain works only with validation email, and every name must be this domain or below it."
  }
}

variable "wait_minutes" {
  description = "How long an apply waits until AWS has issued the certificate. 0 does not wait: then other resources cannot use it yet. Use 0 for the first apply with dns_elsewhere."
  type        = number
  default     = 75
  nullable    = false

  validation {
    condition     = var.wait_minutes >= 0 && var.wait_minutes <= 4320 && floor(var.wait_minutes) == var.wait_minutes
    error_message = "wait_minutes must be a whole number from 0 to 4320. Got ${var.wait_minutes}."
  }
}

variable "key_algorithm" {
  description = "RSA_2048 (default) works everywhere. EC_prime256v1 and EC_secp384r1 are faster, but not every AWS service and old client takes them. With private_ca also RSA_3072, RSA_4096 and EC_secp521r1. A change makes a new certificate."
  type        = string
  default     = "RSA_2048"
  nullable    = false

  validation {
    condition     = contains(var.private_ca == null ? ["RSA_2048", "EC_prime256v1", "EC_secp384r1"] : ["RSA_2048", "RSA_3072", "RSA_4096", "EC_prime256v1", "EC_secp384r1", "EC_secp521r1"], var.key_algorithm)
    error_message = "key_algorithm must be RSA_2048, EC_prime256v1 or EC_secp384r1, and with private_ca also RSA_3072, RSA_4096 or EC_secp521r1. Got \"${var.key_algorithm}\"."
  }
}

variable "exportable" {
  description = "Allow the download of the certificate with its private key, for a server outside AWS. PAID for each name, at the start and at each renewal. A change makes a new certificate."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.exportable || var.private_ca == null
    error_message = "exportable is for public certificates. One of a private_ca can always be exported."
  }
}

variable "transparency_log" {
  description = "Write the certificate into the public list of all certificates. Browsers refuse a public certificate that is not there. false keeps an internal name secret."
  type        = bool
  default     = true
  nullable    = false
}

variable "private_ca" {
  description = "A certificate of your own AWS Private CA, for names that exist only inside your networks: arn, and renew_days_before, from 60 days, to renew earlier. Browsers trust it only when you install the CA. The CA has a high fixed price."
  type = object({
    arn               = string
    renew_days_before = optional(number, null)
  })
  default = null

  validation {
    condition     = var.private_ca == null ? true : can(regex("^arn:aws[a-z-]*:acm-pca:[a-z0-9-]+:[0-9]{12}:certificate-authority/.+$", var.private_ca.arn)) && try(var.private_ca.renew_days_before == null ? true : var.private_ca.renew_days_before >= 60, false)
    error_message = "private_ca.arn must be the ARN of a private certificate authority, and renew_days_before 60 or more."
  }
}

variable "alarms" {
  description = "CloudWatch alarm days_to_expiry, off by default: set create = true. It fires when fewer than 30 days are left. AWS renews a public certificate 45 days before the end and a private one 60 days, so an alarm means that the renewal does not work. thresholds changes the days: keep it below 45."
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
  description = "Messages to an SNS topic, by a label, off by default. events: expiring (each day from 30 days before the end, 45 for private and imported ones), expired, action_required, when AWS cannot renew by itself, and available, when it is issued or renewed. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["expiring", "expired", "action_required"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-acm-${key}") > 64]) == 0
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-acm-<key> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-acm-${key}") > 64])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))]) == 0
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["expiring", "expired", "action_required", "available"])) > 0]) == 0
    error_message = "alerts[*].events must be expiring, expired, action_required or available. Invalid keys: ${join(", ", [for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["expiring", "expired", "action_required", "available"])) > 0])}."
  }
}
