variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag. Letters, digits, . _ - only."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: a non-empty string of letters, digits and . _ -."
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
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>, which is the certificate's Name tag and the alarm name prefix. Letters, digits, . _ - only. The rendered name is at most 256 characters (the tag value limit)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: a non-empty string of letters, digits and . _ -."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 256
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 256 (the ACM tag value limit for the Name tag)."
  }
}

variable "tags" {
  description = "Additional tags for the certificate and the alarm. At most 46 distinct keys counting the 4 governance tags; keys 1 to 128 characters and not starting with aws:; values at most 256 characters. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} distinct keys with the 4 governance tags. Allowed: at most 46 (AWS allows 50 tags per resource; leave room for the stack's default_tags)."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : length(key) >= 1 && length(key) <= 128 && length(value) <= 256 && !startswith(lower(key), "aws:")])
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:; values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(length(key) >= 1 && length(key) <= 128 && length(value) <= 256 && !startswith(lower(key), "aws:"))])}."
  }
}

variable "certificate" {
  description = "The public certificate to request. domain_name (required, at most 64 characters, the certificate's common name); subject_alternative_names (set, default []; each at most 253 characters); key_algorithm (RSA_2048 default, EC_prime256v1 or EC_secp384r1); require_us_east_1 (default false; true fails the plan unless the provider's Region is us-east-1, as CloudFront needs). Names are DNS names: * only as the whole leftmost label, labels of letters, digits and inner hyphens up to 63 characters, no trailing period; at most 100 distinct names. Names are lowercased. Changing domain_name, subject_alternative_names or key_algorithm replaces the certificate."
  type = object({
    domain_name               = string
    subject_alternative_names = optional(set(string), [])
    key_algorithm             = optional(string, "RSA_2048")
    require_us_east_1         = optional(bool, false)
  })
  nullable = false

  validation {
    condition     = var.certificate.domain_name != null
    error_message = "certificate.domain_name is null. Allowed: a DNS name such as example.com or *.example.com."
  }

  validation {
    condition     = var.certificate.domain_name == null ? true : length(var.certificate.domain_name) <= 64
    error_message = "certificate.domain_name \"${coalesce(var.certificate.domain_name, "null")}\" is ${var.certificate.domain_name == null ? 0 : length(var.certificate.domain_name)} characters. Allowed: at most 64 (the certificate's common name limit). Put a longer name in subject_alternative_names and use a shorter domain_name."
  }

  validation {
    condition     = alltrue([for san in var.certificate.subject_alternative_names : length(san) <= 253])
    error_message = "certificate.subject_alternative_names longer than 253 characters: ${jsonencode([for san in var.certificate.subject_alternative_names : san if length(san) > 253])}. Allowed: each name at most 253 characters."
  }

  validation {
    condition     = alltrue([for name in concat([var.certificate.domain_name], tolist(var.certificate.subject_alternative_names)) : !endswith(name, ".") if name != null])
    error_message = "certificate names end with a period: ${jsonencode([for name in concat([var.certificate.domain_name], tolist(var.certificate.subject_alternative_names)) : name if name != null && endswith(coalesce(name, "-"), ".")])}. Allowed: names without a trailing period (example.com, not example.com.)."
  }

  validation {
    condition = alltrue([
      for name in concat([var.certificate.domain_name], tolist(var.certificate.subject_alternative_names)) :
      can(regex("^(\\*\\.)?([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", lower(name))) if name != null
    ])
    error_message = "certificate names are not valid DNS names: ${jsonencode([
      for name in concat([var.certificate.domain_name], tolist(var.certificate.subject_alternative_names)) : name
      if name != null && !can(regex("^(\\*\\.)?([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", lower(coalesce(name, "-"))))
    ])}. Allowed: two or more labels separated by periods; each label 1 to 63 letters, digits or inner hyphens; * only as the whole leftmost label (*.example.com)."
  }

  validation {
    condition     = length(distinct([for name in concat([var.certificate.domain_name], tolist(var.certificate.subject_alternative_names)) : lower(name) if name != null])) <= 100
    error_message = "certificate has ${length(distinct([for name in concat([var.certificate.domain_name], tolist(var.certificate.subject_alternative_names)) : lower(name) if name != null]))} distinct names (domain_name plus subject_alternative_names). Allowed: at most 100 (the ACM maximum; the default account quota is 10)."
  }

  validation {
    condition     = contains(["RSA_2048", "EC_prime256v1", "EC_secp384r1"], var.certificate.key_algorithm)
    error_message = "certificate.key_algorithm is \"${var.certificate.key_algorithm}\". Allowed for requested public certificates: RSA_2048, EC_prime256v1, EC_secp384r1."
  }
}

variable "validation" {
  description = "DNS validation. create_dns_records (default true) writes the validation CNAMEs into the public Route 53 hosted zone zone_id (required when create_dns_records is true); false leaves the records to the caller, who creates them from the domain_validation_options output. timeout (default 75m) is how long the apply waits for the certificate to be issued, as a duration such as 75m or 2h."
  type = object({
    create_dns_records = optional(bool, true)
    zone_id            = optional(string, null)
    timeout            = optional(string, "75m")
  })
  nullable = false

  validation {
    condition     = !var.validation.create_dns_records || var.validation.zone_id != null
    error_message = "validation.create_dns_records is true and validation.zone_id is null. Allowed: set zone_id to the public hosted zone that holds the names, or set create_dns_records = false and create the records yourself."
  }

  validation {
    condition     = var.validation.zone_id == null ? true : length(var.validation.zone_id) >= 1 && length(var.validation.zone_id) <= 32
    error_message = "validation.zone_id \"${var.validation.zone_id == null ? "null" : var.validation.zone_id}\" is ${var.validation.zone_id == null ? 0 : length(var.validation.zone_id)} characters. Allowed: a Route 53 hosted zone ID of 1 to 32 characters, or null."
  }

  validation {
    condition     = can(regex("^([0-9]+(ms|s|m|h))+$", var.validation.timeout))
    error_message = "validation.timeout is \"${var.validation.timeout}\". Allowed: a duration of whole numbers with units ms, s, m or h, such as 75m, 2h or 1h30m."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. Key: days_to_expiry (default threshold 30 days). thresholds overrides a default threshold by key; each threshold is greater than 0."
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
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN (arn:<partition>:sns:<region>:<12-digit account>:<topic>)."
  }

  validation {
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["days_to_expiry"])) == 0
    error_message = "alarms.thresholds and alarms.disabled name unknown keys: ${jsonencode(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["days_to_expiry"]))}. Allowed keys: days_to_expiry."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : value > 0])
    error_message = "alarms.thresholds has values that are not greater than 0: ${jsonencode({ for key, value in var.alarms.thresholds : key => value if value <= 0 })}. Allowed: a number of days greater than 0."
  }
}
