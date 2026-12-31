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
  description = "Main name of the certificate, such as example.com or *.example.com, in lowercase. Null makes no certificate, for a call that has only acme. A change makes a new certificate."
  type        = string
  default     = null

  validation {
    condition     = var.domain_name == null ? true : can(regex("^([*][.])?([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?[.])+[a-z0-9-]{2,63}$", var.domain_name)) && length(var.domain_name) <= 253
    error_message = "domain_name must be a domain in lowercase, such as example.com or *.example.com. Got \"${coalesce(var.domain_name, "null")}\"."
  }

  validation {
    condition     = var.private_ca != null || try(length(var.domain_name), 0) <= 64
    error_message = "domain_name can have at most 64 characters, because it is the common name. Put longer names in other_names. Got ${try(length(var.domain_name), 0)}."
  }

  validation {
    condition     = var.domain_name != null || var.acme != null
    error_message = "Set domain_name for a certificate, acme for an ACME endpoint, or both."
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
    condition     = length(distinct(concat(var.domain_name[*], var.other_names))) == length(concat(var.domain_name[*], var.other_names))
    error_message = "other_names has a name twice, or repeats domain_name."
  }

  validation {
    condition     = length(var.other_names) == 0 || var.domain_name != null
    error_message = "other_names are more names of the certificate and need domain_name."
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
    condition     = (var.zone_id != null) == (var.validation == "dns" && var.private_ca == null && var.domain_name != null)
    error_message = "zone_id is needed with validation dns, and must be left out with dns_elsewhere, email, private_ca, and without domain_name."
  }
}

variable "other_zone_ids" {
  description = "Zones of names that are not in zone_id, by name of other_names, such as { \"example.net\" = module.net_zone.id }."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length([for key, value in var.other_zone_ids : key if !contains(concat(var.domain_name[*], var.other_names), key) || !can(regex("^Z[A-Z0-9]{1,31}$", value)) || var.validation != "dns"]) == 0
    error_message = "other_zone_ids keys must be names of this certificate, and values IDs of hosted zones. It works only with validation dns. Invalid keys: ${join(", ", [for key, value in var.other_zone_ids : key if !contains(concat(var.domain_name[*], var.other_names), key) || !can(regex("^Z[A-Z0-9]{1,31}$", value)) || var.validation != "dns"])}."
  }
}

variable "email_domain" {
  description = "Domain that gets the mail with validation email, such as example.com for shop.example.com. Without it, each name itself."
  type        = string
  default     = null

  validation {
    condition     = var.email_domain == null ? true : var.validation == "email" && alltrue([for name in concat(var.domain_name[*], var.other_names) : trimprefix(name, "*.") == var.email_domain || endswith(name, ".${var.email_domain}")])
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
  description = "Allow the download of the certificate with its private key, for a server outside AWS. Free, up to 10,000 downloads in a month. A change makes a new certificate."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.exportable || var.private_ca == null
    error_message = "exportable is for public certificates. One of a private_ca can always be exported."
  }

  validation {
    condition     = var.domain_name != null || var.validation == "dns" && !var.exportable && var.private_ca == null
    error_message = "validation, exportable and private_ca are settings of the certificate and need domain_name."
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

variable "acme" {
  description = "An ACME endpoint: programs such as Certbot and cert-manager get public certificates for servers outside AWS from it, and renew them. Works with or without domain_name. domains: a domain to zone_id, where AWS writes the proof, and what is allowed: exact (default), subdomains and wildcards. clients: a label for each program or team. names limits it to some names, such as *.shop.example.com. can_revoke lets it revoke certificates of ACME. Its credentials end after expires_after_days when nobody uses them, 7 by default, 0 for never, and a higher credential_version makes new ones. role = { arn } is your own role, managed_policy_arns more policies for the role of the module. key_algorithms, contact_required for a mail address, and certificate_tags for each certificate. A change of certificate_tags makes a new endpoint with a new address."
  type = object({
    domains = map(object({
      zone_id    = optional(string, null)
      exact      = optional(bool, true)
      subdomains = optional(bool, false)
      wildcards  = optional(bool, false)
    }))
    clients = optional(map(object({
      names               = optional(set(string), null)
      can_revoke          = optional(bool, false)
      expires_after_days  = optional(number, 7)
      credential_version  = optional(number, 1)
      role                = optional(object({ arn = string }), null)
      managed_policy_arns = optional(list(string), [])
    })), {})
    key_algorithms   = optional(set(string), ["RSA_2048", "EC_secp384r1"])
    contact_required = optional(bool, false)
    certificate_tags = optional(map(string), {})
  })
  default = null

  validation {
    condition     = var.acme == null ? true : try(length(var.acme.domains) >= 1 && length(var.acme.domains) <= 1500 && length(var.acme.clients) <= 1000, false)
    error_message = "acme needs 1 to 1,500 domains and at most 1,000 clients. Got ${try(length(var.acme.domains), 0)} domains and ${try(length(var.acme.clients), 0)} clients."
  }

  validation {
    condition     = length([for key, value in try(var.acme.domains, {}) : key if !can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?[.])+[a-z0-9-]{2,63}$", key)) || length(key) > 253]) == 0
    error_message = "acme.domains keys must be domains in lowercase without *, such as example.com. Use wildcards for *.example.com. Invalid keys: ${join(", ", [for key, value in try(var.acme.domains, {}) : key if !can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?[.])+[a-z0-9-]{2,63}$", key)) || length(key) > 253])}."
  }

  validation {
    condition     = length([for key, value in try(var.acme.domains, {}) : key if !(value.zone_id == null ? true : can(regex("^Z[A-Z0-9]{1,31}$", value.zone_id)))]) == 0
    error_message = "acme.domains[*].zone_id must be the ID of a hosted zone, such as Z0123456789ABCDEFGHIJ. Invalid keys: ${join(", ", [for key, value in try(var.acme.domains, {}) : key if !(value.zone_id == null ? true : can(regex("^Z[A-Z0-9]{1,31}$", value.zone_id)))])}."
  }

  validation {
    condition     = length([for key, value in try(var.acme.domains, {}) : key if !try(value.exact || value.subdomains || value.wildcards, false)]) == 0
    error_message = "acme.domains[*] need at least one of exact, subdomains and wildcards. Invalid keys: ${join(", ", [for key, value in try(var.acme.domains, {}) : key if !try(value.exact || value.subdomains || value.wildcards, false)])}."
  }

  validation {
    condition     = length([for key, value in try(var.acme.clients, {}) : key if !can(regex("^[a-z][a-z0-9-]{0,39}$", key))]) == 0
    error_message = "acme.clients keys must start with a lowercase letter and have only lowercase letters, digits and -, at most 40. Invalid keys: ${join(", ", [for key, value in try(var.acme.clients, {}) : key if !can(regex("^[a-z][a-z0-9-]{0,39}$", key))])}."
  }

  validation {
    condition     = length([for key, value in try(var.acme.clients, {}) : key if !(value.names == null ? true : try(length(value.names) > 0 && alltrue([for name in value.names : can(regex("^([*][.])?([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?[.])+[a-z0-9-]{2,63}$", name)) && anytrue([for domain, scope in var.acme.domains : name == domain && scope.exact || endswith(name, ".${domain}") && (scope.subdomains || scope.wildcards && name == "*.${domain}")])]), false))]) == 0
    error_message = "acme.clients[*].names must be names such as www.example.com or *.example.com that acme.domains allows. Invalid keys: ${join(", ", [for key, value in try(var.acme.clients, {}) : key if !(value.names == null ? true : try(length(value.names) > 0 && alltrue([for name in value.names : can(regex("^([*][.])?([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?[.])+[a-z0-9-]{2,63}$", name)) && anytrue([for domain, scope in var.acme.domains : name == domain && scope.exact || endswith(name, ".${domain}") && (scope.subdomains || scope.wildcards && name == "*.${domain}")])]), false))])}."
  }

  validation {
    condition     = length([for key, value in try(var.acme.clients, {}) : key if !try(value.expires_after_days >= 0 && floor(value.expires_after_days) == value.expires_after_days && value.credential_version >= 1 && floor(value.credential_version) == value.credential_version, false)]) == 0
    error_message = "acme.clients[*].expires_after_days must be a whole number from 0, and credential_version one from 1. Invalid keys: ${join(", ", [for key, value in try(var.acme.clients, {}) : key if !try(value.expires_after_days >= 0 && floor(value.expires_after_days) == value.expires_after_days && value.credential_version >= 1 && floor(value.credential_version) == value.credential_version, false)])}."
  }

  validation {
    condition     = length([for key, value in try(var.acme.clients, {}) : key if !try(value.role == null ? alltrue([for arn in value.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", value.role.arn)) && value.names == null && !value.can_revoke && length(value.managed_policy_arns) == 0, false)]) == 0
    error_message = "acme.clients[*].role.arn must be the ARN of a role and managed_policy_arns ARNs of policies. With your own role leave out names, can_revoke and managed_policy_arns: your role decides. Invalid keys: ${join(", ", [for key, value in try(var.acme.clients, {}) : key if !try(value.role == null ? alltrue([for arn in value.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", value.role.arn)) && value.names == null && !value.can_revoke && length(value.managed_policy_arns) == 0, false)])}."
  }

  validation {
    condition     = var.acme == null ? true : try(length(var.acme.key_algorithms) > 0 && length(setsubtract(var.acme.key_algorithms, ["RSA_2048", "EC_secp384r1"])) == 0, false)
    error_message = "acme.key_algorithms must be RSA_2048, EC_secp384r1 or both. AWS refuses EC_prime256v1 from January 6, 2027. Got ${try(join(", ", var.acme.key_algorithms), "null")}."
  }

  validation {
    condition     = var.acme == null ? true : try(length(var.acme.certificate_tags) <= 50 && alltrue([for key, value in var.acme.certificate_tags : length(key) >= 1 && length(key) <= 128 && !startswith(lower(key), "aws:") && length(value) <= 256]), false)
    error_message = "acme.certificate_tags allows at most 50 tags, with keys of 1 to 128 characters that do not start with aws:, and values of at most 256."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of a policy that limits the roles that the module makes for acme.clients. Null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. issuance_failed fires when the endpoint of acme refuses 1 certificate or more in 5 minutes. days_to_expiry fires when fewer than 30 days are left. AWS renews a public certificate 45 days before the end and a private one 60 days, so an alarm means that the renewal does not work. thresholds changes both: keep the days below 45. disabled turns one off."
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
  description = "Messages to an SNS topic, by a label, off by default. events: expiring (each day from 30 days before the end, 45 for private and imported ones), expired, action_required, when AWS cannot renew by itself, and available, when it is issued or renewed. They are for the certificate and for all certificates of acme, where action_required does not exist. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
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
