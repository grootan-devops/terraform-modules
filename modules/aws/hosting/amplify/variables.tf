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
    error_message = "The rendered name <application>-<environment>-<name> must be at most 191 characters, which leaves room for the name of a branch. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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

variable "description" {
  description = "What the app is for."
  type        = string
  default     = null

  validation {
    condition     = var.description == null || try(length(var.description) >= 1 && length(var.description) <= 1000, false)
    error_message = "description must have 1 to 1,000 characters."
  }
}

variable "custom_headers" {
  description = "HTTP headers of the answers, as YAML that starts with customHeaders."
  type        = string
  default     = null

  validation {
    condition     = var.custom_headers == null || try(length(var.custom_headers) <= 25000 && contains(keys(yamldecode(var.custom_headers)), "customHeaders"), false)
    error_message = "custom_headers must be YAML of at most 25,000 characters that starts with customHeaders."
  }
}

variable "redirects" {
  description = "Redirects and rewrites, in this order. status is 200 for a rewrite, 301 or 302 for a redirect, 404 or 404-200 for a missing page. condition is a country code such as <DE>."
  type = list(object({
    source    = string
    target    = string
    status    = optional(string, "302")
    condition = optional(string, null)
  }))
  default  = []
  nullable = false

  validation {
    condition     = alltrue([for rule in var.redirects : try(length(rule.source) >= 1 && length(rule.source) <= 2048 && length(rule.target) >= 1 && length(rule.target) <= 2048 && contains(["200", "301", "302", "404", "404-200"], rule.status), false)])
    error_message = "redirects need a source and target of 1 to 2,048 characters, and status 200, 301, 302, 404 or 404-200. Invalid entries, counted from 1: ${join(", ", [for index, rule in var.redirects : index + 1 if !try(length(rule.source) >= 1 && length(rule.source) <= 2048 && length(rule.target) >= 1 && length(rule.target) <= 2048 && contains(["200", "301", "302", "404", "404-200"], rule.status), false)])}."
  }

  validation {
    condition     = alltrue([for rule in var.redirects : try(!startswith(rule.source, "https://") || can(regex("^https://[^/]+$", rule.source)), false)])
    error_message = "redirects source with a domain takes no path, because Amplify does not support it: https://example.com, not https://example.com/page. The path is kept by itself. Invalid entries, counted from 1: ${join(", ", [for index, rule in var.redirects : index + 1 if !try(!startswith(rule.source, "https://") || can(regex("^https://[^/]+$", rule.source)), false)])}."
  }
}

variable "cache_by_cookies" {
  description = "true keeps a separate copy in the cache for each combination of cookies. false caches better, but is only for pages that look the same for everybody."
  type        = bool
  default     = true
  nullable    = false
}

variable "branches" {
  description = "Places that your CI/CD deploys to, by name. One for each version that is online at the same time; the default is main. stage is PRODUCTION, BETA, DEVELOPMENT or EXPERIMENTAL. skew_protection keeps an open page working during a deployment. performance_mode caches longer. ttl_seconds is how long browsers keep content."
  type = map(object({
    stage            = optional(string, null)
    description      = optional(string, null)
    display_name     = optional(string, null)
    performance_mode = optional(bool, false)
    skew_protection  = optional(bool, false)
    ttl_seconds      = optional(number, null)
  }))
  default  = { main = {} }
  nullable = false

  validation {
    condition     = length(var.branches) <= 50 && alltrue([for name in keys(var.branches) : can(regex("^[0-9A-Za-z/_.-]{1,255}$", name))])
    error_message = "branches allows at most 50, with names of 1 to 255 letters, digits and / _ . -. Got ${length(var.branches)}. Invalid names: ${join(", ", [for name in keys(var.branches) : name if !can(regex("^[0-9A-Za-z/_.-]{1,255}$", name))])}."
  }

  validation {
    condition     = alltrue([for item in values(var.branches) : item != null])
    error_message = "branches entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, item in var.branches : key if item == null])}."
  }

  validation {
    condition     = alltrue([for key, item in var.branches : item == null || try(item.stage == null || contains(["PRODUCTION", "BETA", "DEVELOPMENT", "EXPERIMENTAL"], item.stage), false)])
    error_message = "branches stage must be PRODUCTION, BETA, DEVELOPMENT or EXPERIMENTAL. Invalid keys: ${join(", ", [for key, item in var.branches : key if !(item == null || try(item.stage == null || contains(["PRODUCTION", "BETA", "DEVELOPMENT", "EXPERIMENTAL"], item.stage), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.branches : item == null || try(item.display_name == null || can(regex("^[0-9a-z-]{1,255}$", item.display_name)), false)])
    error_message = "branches display_name takes lowercase letters, digits and -. Invalid keys: ${join(", ", [for key, item in var.branches : key if !(item == null || try(item.display_name == null || can(regex("^[0-9a-z-]{1,255}$", item.display_name)), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.branches : item == null || try(item.ttl_seconds == null || (item.ttl_seconds >= 0 && floor(item.ttl_seconds) == item.ttl_seconds), false)])
    error_message = "branches ttl_seconds must be a whole number of 0 or more. Invalid keys: ${join(", ", [for key, item in var.branches : key if !(item == null || try(item.ttl_seconds == null || (item.ttl_seconds >= 0 && floor(item.ttl_seconds) == item.ttl_seconds), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.branches : item == null || try(item.description == null || (length(item.description) >= 1 && length(item.description) <= 1000), false)])
    error_message = "branches description must have 1 to 1,000 characters. Invalid keys: ${join(", ", [for key, item in var.branches : key if !(item == null || try(item.description == null || (length(item.description) >= 1 && length(item.description) <= 1000), false))])}."
  }

}

variable "domains" {
  description = "Your own domains, by name. subdomains maps a prefix to a branch of branches; an empty prefix is the domain itself. certificate_arn is your certificate in us-east-1, null uses a free one of Amplify. wait_for_verification waits until the DNS records work."
  type = map(object({
    subdomains            = map(string)
    certificate_arn       = optional(string, null)
    wait_for_verification = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.domains) : can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,63}$", name)) && length(name) <= 64])
    error_message = "domains must be lowercase domain names of at most 64 characters, such as example.com. Invalid: ${join(", ", [for name in keys(var.domains) : name if !(can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,63}$", name)) && length(name) <= 64)])}."
  }

  validation {
    condition     = alltrue([for item in values(var.domains) : item != null])
    error_message = "domains entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, item in var.domains : key if item == null])}."
  }

  validation {
    condition     = alltrue([for key, item in var.domains : item == null || try(length(item.subdomains) >= 1 && alltrue([for prefix, branch in item.subdomains : length(prefix) <= 255 && contains(keys(var.branches), branch)]), false)])
    error_message = "domains subdomains needs at least one entry, and each must name a branch of branches. Invalid keys: ${join(", ", [for key, item in var.domains : key if !(item == null || try(length(item.subdomains) >= 1 && alltrue([for prefix, branch in item.subdomains : length(prefix) <= 255 && contains(keys(var.branches), branch)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, item in var.domains : item == null || try(item.certificate_arn == null || can(regex("^arn:aws[a-z-]*:acm:us-east-1:[0-9]{12}:certificate/.+$", item.certificate_arn)), false)])
    error_message = "domains certificate_arn must be a certificate of Certificate Manager in us-east-1. Invalid keys: ${join(", ", [for key, item in var.domains : key if !(item == null || try(item.certificate_arn == null || can(regex("^arn:aws[a-z-]*:acm:us-east-1:[0-9]{12}:certificate/.+$", item.certificate_arn)), false))])}."
  }
}

variable "alarms" {
  description = "Alarms for the app, off by default: set create = true. disabled skips single alarms and thresholds changes them. The keys are server_errors (5xx in 5 minutes, 10 by default), client_errors (4xx in 5 minutes), latency (seconds) and requests (in 5 minutes). The last three exist only with a threshold."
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
    condition     = alltrue([for key in var.alarms.disabled : contains(keys(local.possible_alarms), key)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for key in var.alarms.disabled : key if !contains(keys(local.possible_alarms), key)])}. Allowed: ${join(", ", keys(local.possible_alarms))}."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(keys(local.possible_alarms), key)])
    error_message = "alarms.thresholds has unknown keys: ${join(", ", [for key in keys(var.alarms.thresholds) : key if !contains(keys(local.possible_alarms), key)])}. Allowed: ${join(", ", keys(local.possible_alarms))}."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : try(value > 0, false)])
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if !try(value > 0, false)])}."
  }
}
