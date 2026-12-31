variable "application" {
  description = "First part of the path /<application>/<environment>/<name>/. Lowercase letters, digits and -. It must not start with aws or ssm, which AWS reserves. A change replaces every parameter, and the values of the secrets are lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application)) && !can(regex("^(aws|ssm)", var.application))
    error_message = "application must start with a lowercase letter or digit, have only lowercase letters, digits and -, and not start with aws or ssm. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces every parameter, and the values of the secrets are lost."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the path /<application>/<environment>/<name>/, such as the name of the service. Lowercase letters, digits and -. A change replaces every parameter, and the values of the secrets are lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 90
    error_message = "The name <application>-<environment>-<name> must be at most 90 characters, because it is also part of other names. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the parameters and the alert rules. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "parameters" {
  description = "Settings that are not secret, by name below the path, such as log-level or database/host. value makes a String, values a StringList. data_type lets AWS check the value. tier is Standard (free), Advanced (paid) or Intelligent-Tiering (paid when needed). policies need a paid tier: expires_at deletes the parameter, the two notify lists (such as 15 days or 12 hours) send events. The values are in the Terraform state and in the plan, so never put a secret here."
  type = map(object({
    value           = optional(string, null)
    values          = optional(list(string), null)
    description     = optional(string, null)
    data_type       = optional(string, "text")
    allowed_pattern = optional(string, null)
    tier            = optional(string, "Standard")
    policies = optional(object({
      expires_at                = optional(string, null)
      notify_before_expiry      = optional(list(string), [])
      notify_when_unchanged_for = optional(list(string), [])
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, parameter in var.parameters : parameter != null && can(regex("^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+){0,11}$", key)) && length(key) <= 800])
    error_message = "parameters must not be null, and their names are letters, digits, . _ - in at most 12 parts with / between them, at most 800 characters. Invalid: ${join(", ", [for key, parameter in var.parameters : key if !(parameter != null && can(regex("^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+){0,11}$", key)) && length(key) <= 800)])}."
  }

  validation {
    condition     = alltrue([for parameter in values(var.parameters) : try((parameter.value == null) != (parameter.values == null), false)])
    error_message = "parameters need exactly one of value and values. Invalid: ${join(", ", [for key, parameter in var.parameters : key if !try((parameter.value == null) != (parameter.values == null), false)])}."
  }

  validation {
    condition     = alltrue([for parameter in values(var.parameters) : try(parameter.value == null ? true : length(parameter.value) > 0 && !can(regex("\\{\\{.*\\}\\}", parameter.value)), false)])
    error_message = "parameters[*].value must not be empty and must not have {{ }}: AWS does not put one parameter into another. Invalid: ${join(", ", [for key, parameter in var.parameters : key if !try(parameter.value == null ? true : length(parameter.value) > 0 && !can(regex("\\{\\{.*\\}\\}", parameter.value)), false)])}."
  }

  validation {
    condition     = alltrue([for parameter in values(var.parameters) : try(parameter.values == null ? true : length(parameter.values) > 0 && alltrue([for item in parameter.values : can(regex("^[^,]+$", item)) && !can(regex("\\{\\{.*\\}\\}", item))]), false)])
    error_message = "parameters[*].values needs at least one item. An item must not be empty, have a comma (AWS uses it between the items) or {{ }}. Invalid: ${join(", ", [for key, parameter in var.parameters : key if !try(parameter.values == null ? true : length(parameter.values) > 0 && alltrue([for item in parameter.values : can(regex("^[^,]+$", item)) && !can(regex("\\{\\{.*\\}\\}", item))]), false)])}."
  }

  validation {
    condition     = alltrue([for parameter in values(var.parameters) : try(contains(["Standard", "Advanced", "Intelligent-Tiering"], parameter.tier), false)])
    error_message = "parameters[*].tier must be Standard, Advanced or Intelligent-Tiering. Got ${jsonencode({ for key, parameter in var.parameters : key => try(parameter.tier, null) })}."
  }

  validation {
    condition = alltrue([for parameter in values(var.parameters) : try(
      length(base64encode(parameter.values == null ? parameter.value : join(",", parameter.values))) * 3 / 4 - length(regexall("=", base64encode(parameter.values == null ? parameter.value : join(",", parameter.values)))) <= (parameter.tier == "Standard" ? 4096 : 8192),
      parameter == null || (parameter.value == null) == (parameter.values == null)
    )])
    error_message = "A value has at most 4,096 bytes with tier Standard, and 8,192 with Advanced (paid) or Intelligent-Tiering (paid when needed). Bytes: ${jsonencode({ for key, parameter in var.parameters : key => try(length(base64encode(parameter.values == null ? parameter.value : join(",", parameter.values))) * 3 / 4 - length(regexall("=", base64encode(parameter.values == null ? parameter.value : join(",", parameter.values)))), null) })}."
  }

  validation {
    condition     = alltrue([for parameter in values(var.parameters) : try(contains(["text", "aws:ec2:image", "aws:region", "aws:account:id", "boolean", "integer", "float", "binary", "hostname", "email", "ipv4-address", "ipv6-address", "url", "json", "jsonc"], parameter.data_type), false)])
    error_message = "parameters[*].data_type must be text, aws:ec2:image, aws:region, aws:account:id, boolean, integer, float, binary, hostname, email, ipv4-address, ipv6-address, url, json or jsonc. aws:ssm:integration is only for secrets. Got ${jsonencode({ for key, parameter in var.parameters : key => try(parameter.data_type, null) })}."
  }

  validation {
    condition     = alltrue([for parameter in values(var.parameters) : try(parameter.values == null || contains(["text", "aws:account:id", "email", "ipv4-address", "ipv6-address"], parameter.data_type), false)])
    error_message = "parameters[*].values (a StringList) works only with data_type text, aws:account:id, email, ipv4-address and ipv6-address. Invalid: ${join(", ", [for key, parameter in var.parameters : key if !try(parameter.values == null || contains(["text", "aws:account:id", "email", "ipv4-address", "ipv6-address"], parameter.data_type), false)])}."
  }

  validation {
    condition     = alltrue([for parameter in values(var.parameters) : try(parameter.data_type != "aws:ec2:image" || parameter.value == null || can(regex("^ami-([0-9a-f]{8}|[0-9a-f]{17})$", parameter.value)), false)])
    error_message = "parameters[*] with data_type aws:ec2:image need an AMI ID such as ami-0123456789abcdef0 as the value. Invalid: ${join(", ", [for key, parameter in var.parameters : key if !try(parameter.data_type != "aws:ec2:image" || parameter.value == null || can(regex("^ami-([0-9a-f]{8}|[0-9a-f]{17})$", parameter.value)), false)])}."
  }

  validation {
    condition     = alltrue([for parameter in values(var.parameters) : try(parameter.tier != "Standard" || !contains(["url", "json", "jsonc"], parameter.data_type), false)])
    error_message = "parameters[*].data_type url, json and jsonc need tier Advanced (paid) or Intelligent-Tiering, which makes them Advanced. Use text for a free parameter. Invalid: ${join(", ", [for key, parameter in var.parameters : key if !try(parameter.tier != "Standard" || !contains(["url", "json", "jsonc"], parameter.data_type), false)])}."
  }

  validation {
    condition     = alltrue([for parameter in values(var.parameters) : try(parameter.tier != "Standard" || parameter.policies == null, false)])
    error_message = "parameters[*].policies need tier Advanced (paid) or Intelligent-Tiering, which makes them Advanced. Invalid: ${join(", ", [for key, parameter in var.parameters : key if !try(parameter.tier != "Standard" || parameter.policies == null, false)])}."
  }

  validation {
    condition     = alltrue([for parameter in values(var.parameters) : try(length(coalesce(parameter.description, "-")) <= 1024 && length(coalesce(parameter.allowed_pattern, "-")) <= 1024, false)])
    error_message = "parameters[*].description and allowed_pattern have at most 1,024 characters. Invalid: ${join(", ", [for key, parameter in var.parameters : key if !try(length(coalesce(parameter.description, "-")) <= 1024 && length(coalesce(parameter.allowed_pattern, "-")) <= 1024, false)])}."
  }

  validation {
    condition     = alltrue([for parameter in values(var.parameters) : try(parameter.policies == null ? true : parameter.policies.expires_at == null || can(timeadd(parameter.policies.expires_at, "0s")), false)])
    error_message = "parameters[*].policies.expires_at must be a time such as 2030-06-30T00:00:00Z. Got ${jsonencode({ for key, parameter in var.parameters : key => try(parameter.policies.expires_at, null) })}."
  }

  validation {
    condition     = alltrue([for parameter in values(var.parameters) : try(parameter.policies == null ? true : alltrue([for time in concat(parameter.policies.notify_before_expiry, parameter.policies.notify_when_unchanged_for) : can(regex("^[1-9][0-9]* (days|hours)$", time))]), false)])
    error_message = "parameters[*].policies.notify_before_expiry and notify_when_unchanged_for take times such as 15 days or 12 hours. Got ${jsonencode({ for key, parameter in var.parameters : key => try(concat(parameter.policies.notify_before_expiry, parameter.policies.notify_when_unchanged_for), null) })}."
  }

  validation {
    condition     = alltrue([for parameter in values(var.parameters) : try(parameter.policies == null ? true : length(parameter.policies.notify_before_expiry) == 0 || parameter.policies.expires_at != null, false)])
    error_message = "parameters[*].policies.notify_before_expiry needs expires_at. Invalid: ${join(", ", [for key, parameter in var.parameters : key if !try(parameter.policies == null ? true : length(parameter.policies.notify_before_expiry) == 0 || parameter.policies.expires_at != null, false)])}."
  }

  validation {
    condition     = alltrue([for parameter in values(var.parameters) : try(parameter.policies == null ? true : contains(range(1, 11), (parameter.policies.expires_at == null ? 0 : 1) + length(parameter.policies.notify_before_expiry) + length(parameter.policies.notify_when_unchanged_for)), false)])
    error_message = "parameters[*].policies needs 1 to 10 entries together: expires_at, notify_before_expiry and notify_when_unchanged_for. Leave policies out for none. Invalid: ${join(", ", [for key, parameter in var.parameters : key if !try(parameter.policies == null ? true : contains(range(1, 11), (parameter.policies.expires_at == null ? 0 : 1) + length(parameter.policies.notify_before_expiry) + length(parameter.policies.notify_when_unchanged_for)), false)])}."
  }
}

variable "secrets" {
  description = "Secrets (SecureString), by name below the path. The module creates each one with a placeholder and never sends another value: you store the real one by hand. data_type is text, or aws:ssm:integration for a webhook of Systems Manager Automation, which gets the name that AWS reserves for webhooks. tier counts only when the secret is made: later change it with put-parameter --tier Advanced, and the code never replaces the secret for it. A change of description or encryption fails at apply until you made it by hand, see the README."
  type = map(object({
    description = optional(string, null)
    data_type   = optional(string, "text")
    tier        = optional(string, "Standard")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, secret in var.secrets : secret != null && can(regex("^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+){0,11}$", key)) && length(key) <= 800])
    error_message = "secrets must not be null, and their names are letters, digits, . _ - in at most 12 parts with / between them, at most 800 characters. Write name = {} for the defaults. Invalid: ${join(", ", [for key, secret in var.secrets : key if !(secret != null && can(regex("^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+){0,11}$", key)) && length(key) <= 800)])}."
  }

  validation {
    condition     = length(setintersection(keys(var.secrets), keys(var.parameters))) == 0
    error_message = "A name can be in parameters or in secrets, not in both: ${join(", ", setintersection(keys(var.secrets), keys(var.parameters)))}."
  }

  validation {
    condition     = alltrue([for secret in values(var.secrets) : try(contains(["text", "aws:ssm:integration"], secret.data_type), false)])
    error_message = "secrets[*].data_type must be text or aws:ssm:integration. Got ${jsonencode({ for key, secret in var.secrets : key => try(secret.data_type, null) })}."
  }

  validation {
    condition     = alltrue([for key, secret in var.secrets : try(secret.data_type != "aws:ssm:integration" || !strcontains(key, "/"), false)])
    error_message = "secrets[*] with data_type aws:ssm:integration need a name without /, because it is the name of the webhook. Invalid: ${join(", ", [for key, secret in var.secrets : key if !try(secret.data_type != "aws:ssm:integration" || !strcontains(key, "/"), false)])}."
  }

  validation {
    condition     = alltrue([for secret in values(var.secrets) : try(contains(["Standard", "Advanced", "Intelligent-Tiering"], secret.tier), false)])
    error_message = "secrets[*].tier must be Standard, Advanced or Intelligent-Tiering. Got ${jsonencode({ for key, secret in var.secrets : key => try(secret.tier, null) })}."
  }

  validation {
    condition     = alltrue([for secret in values(var.secrets) : try(length(coalesce(secret.description, "-")) <= 1024, false)])
    error_message = "secrets[*].description has at most 1,024 characters. Invalid: ${join(", ", [for key, secret in var.secrets : key if !try(length(coalesce(secret.description, "-")) <= 1024, false)])}."
  }
}

variable "encryption" {
  description = "Encryption of the secrets: customer_key uses kms_key_arn, aws_key uses the key aws/ssm. Everybody in the account can decrypt with aws_key, and other accounts cannot. The values in parameters are never encrypted with a key of yours: AWS has no setting for it."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key for the secrets, in the same account and Region. Needed when there are secrets and encryption is customer_key, not allowed with aws_key."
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
    condition     = var.encryption != "customer_key" || length(var.secrets) == 0 || var.kms_key_arn != null
    error_message = "secrets need kms_key_arn, the ARN of your KMS key. For the key of AWS, set encryption = \"aws_key\"."
  }
}

variable "alerts" {
  description = "Messages about these parameters to an SNS topic, by your own label, off by default. events: created, changed, deleted, labelled, and for policies expires_soon, expired, unchanged; default all but created and labelled. keys limits it to some names of parameters and secrets. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["changed", "deleted", "expired", "expires_soon", "unchanged"])
    keys          = optional(set(string), null)
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-parameter-store-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-parameter-store-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["changed", "created", "deleted", "expired", "expires_soon", "labelled", "unchanged"])) == 0, false)])
    error_message = "alerts[*].events takes created, changed, deleted, labelled, expires_soon, expired and unchanged, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(alert.keys == null ? true : length(alert.keys) > 0 && length(setsubtract(alert.keys, concat(keys(var.parameters), keys(var.secrets)))) == 0, false)])
    error_message = "alerts[*].keys must be names from parameters or secrets, at least one. Leave it out for all. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.keys, null) })}."
  }
}
