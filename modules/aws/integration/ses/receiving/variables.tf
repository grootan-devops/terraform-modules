variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change renames in place, but replaces the role and the logs."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change works as for application."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. All three together have at most 63 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 63
    error_message = "The name <application>-<environment>-<name> must be at most 63 characters, the limit for an ingress endpoint. Got ${length("${var.application}-${var.environment}-${var.name}")}."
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
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false) && !startswith(lower(key), "aws:")])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, must not start with aws:, and values have at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false) && !startswith(lower(key), "aws:"))])}."
  }
}

variable "encryption" {
  description = "Encryption of the archive, the trust store and the logs: customer_key uses kms_key_arn, aws_key uses the keys of AWS. AWS always encrypts, so there is no off. A change replaces the archive."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. A change replaces the archive."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "allowed_recipients" {
  description = "Who gets mail here. Everything else is refused. A domain with @ in front (@example.com), an address (orders@example.com), the ARN of an address list of another call, or * for every address. * is not allowed for a public open endpoint, because it would take mail for the whole internet."
  type        = set(string)
  nullable    = false

  validation {
    condition     = (length(var.allowed_recipients) > 0 || contains(values(var.address_lists)[*].recipients, "allowed")) && alltrue([for recipient in var.allowed_recipients : try(recipient == "*" || can(regex("^([A-Za-z0-9._%+=-]{1,64})?@([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z][a-z0-9-]*[a-z0-9]$", recipient)) || can(regex("^arn:aws[a-z-]*:ses:[a-z0-9-]+:[0-9]{12}:mailmanager-address-list/al-[a-z0-9]+$", recipient)), false)])
    error_message = "allowed_recipients needs at least one of @example.com, orders@example.com, the ARN of an address list, or *. Domains in lowercase. It may be empty only when an entry in address_lists has recipients = \"allowed\". Got ${jsonencode(var.allowed_recipients)}."
  }

  validation {
    condition     = !contains(var.allowed_recipients, "*") || var.connection.type != "open" || var.connection.vpc_endpoint != null
    error_message = "allowed_recipients = [\"*\"] is not allowed for a public open endpoint: anybody could send mail to anybody through it. Name your domains, or use connection.type password or certificate, or a vpc_endpoint."
  }
}

variable "allowed_sources" {
  description = "IP ranges (IPv4 or IPv6 CIDR) of the mail servers that may send. Empty (default): every server that may connect."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for range in var.allowed_sources : try(cidrsubnet(range, 0, 0) == range, false)])
    error_message = "allowed_sources must be CIDR ranges that start at their first address, such as 192.0.2.0/24 or 2001:db8::/32. Got ${jsonencode(var.allowed_sources)}."
  }
}

variable "blocked_sources" {
  description = "IP ranges (IPv4 or IPv6 CIDR) that may never send. They win over everything that is allowed."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for range in var.blocked_sources : try(cidrsubnet(range, 0, 0) == range, false)])
    error_message = "blocked_sources must be CIDR ranges that start at their first address, such as 192.0.2.0/24 or 2001:db8::/32. Got ${jsonencode(var.blocked_sources)}."
  }
}

variable "blocked_recipients" {
  description = "Addresses (old@example.com) or domains (@old.example.com) that get no mail, also when allowed_recipients has them."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for recipient in var.blocked_recipients : can(regex("^([A-Za-z0-9._%+=-]{1,64})?@([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z][a-z0-9-]*[a-z0-9]$", recipient))])
    error_message = "blocked_recipients must be addresses or domains with @ in front. Got ${jsonencode(var.blocked_recipients)}."
  }
}

variable "address_lists" {
  description = "Lists of up to 100,000 addresses and domains, by a label. The module makes them empty: addresses are personal data and would be in the Terraform state, so you fill a list with a file or an API call, see the README. recipients = allowed takes mail for everybody in the list, and blocked refuses it. Without recipients only rules use the list: write its label as the value of IN_ADDRESS_LIST or NOT_IN_ADDRESS_LIST. Taking an entry away deletes the list with its addresses."
  type = map(object({
    recipients = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.address_lists) <= 100 && alltrue([for label in keys(var.address_lists) : can(regex("^[a-z][a-z0-9-]{0,31}$", label))])
    error_message = "address_lists takes at most 100 entries. Labels start with a lowercase letter and have at most 32 lowercase letters, digits and -. Got: ${join(", ", keys(var.address_lists))}."
  }

  validation {
    condition     = alltrue([for list in values(var.address_lists) : list.recipients == null ? true : contains(["allowed", "blocked"], list.recipients)])
    error_message = "address_lists[*].recipients must be allowed, blocked or left out. Wrong for: ${join(", ", [for label, list in var.address_lists : label if !(list.recipients == null ? true : contains(["allowed", "blocked"], list.recipients))])}."
  }
}

variable "max_message_size_mb" {
  description = "Largest mail in MB (1024 x 1024 bytes), 1 to 40. A larger one is refused. null uses the limit of AWS, 40 MB."
  type        = number
  default     = null

  validation {
    condition     = var.max_message_size_mb == null ? true : var.max_message_size_mb >= 1 && var.max_message_size_mb <= 40 && floor(var.max_message_size_mb) == var.max_message_size_mb
    error_message = "max_message_size_mb must be a whole number from 1 to 40. Got ${coalesce(var.max_message_size_mb, 0)}."
  }
}

variable "connection" {
  description = "How mail servers connect. type is required: open (port 25, for the MX record of a domain, which mail from the internet needs), password (your apps sign in, no mail from the internet) or certificate (mutual TLS). open and certificate have a fixed monthly price, also while no mail comes and while enabled is false. password needs password_secret_arn, a secret with {\"password\": \"...\"} that you filled before. certificate needs ca_certificates (PEM), with revocation_lists as a choice. vpc_endpoint = { id } makes the endpoint private. ip_type is ipv4 or dual_stack. A change of type, vpc_endpoint or ip_type replaces the endpoint and its host name."
  type = object({
    type                = string
    password_secret_arn = optional(string, null)
    ca_certificates     = optional(string, null)
    revocation_lists    = optional(string, null)
    vpc_endpoint        = optional(object({ id = string }), null)
    ip_type             = optional(string, "ipv4")
  })
  nullable = false

  validation {
    condition     = contains(["open", "password", "certificate"], coalesce(var.connection.type, "none")) && contains(["ipv4", "dual_stack"], var.connection.ip_type)
    error_message = "connection.type must be set to open, password or certificate (open for mail from the internet, with a fixed monthly price), and connection.ip_type to ipv4 or dual_stack. Got \"${coalesce(var.connection.type, "null")}\" and \"${var.connection.ip_type}\"."
  }

  validation {
    condition     = (var.connection.type == "password") == (var.connection.password_secret_arn != null)
    error_message = "connection.password_secret_arn is needed exactly when connection.type is password. Got type \"${coalesce(var.connection.type, "null")}\"."
  }

  validation {
    condition     = var.connection.password_secret_arn == null || can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=,.@-]+$", var.connection.password_secret_arn))
    error_message = "connection.password_secret_arn must be the ARN of a secret, never the password. Got a value that is no ARN."
  }

  validation {
    condition     = (var.connection.type == "certificate") == (var.connection.ca_certificates != null) && (var.connection.type == "certificate" || var.connection.revocation_lists == null)
    error_message = "connection.ca_certificates is needed exactly when connection.type is certificate, and only then connection.revocation_lists is allowed. Got type \"${coalesce(var.connection.type, "null")}\"."
  }

  validation {
    condition     = alltrue([for text in [var.connection.ca_certificates, var.connection.revocation_lists] : text == null ? true : strcontains(text, "-----BEGIN ") && !strcontains(text, "PRIVATE KEY") && length(text) <= 500000])
    error_message = "connection.ca_certificates and revocation_lists must be PEM text of at most 500,000 characters, and never a private key."
  }

  validation {
    condition     = var.connection.vpc_endpoint == null || can(regex("^vpce-[0-9a-f]{8,17}$", var.connection.vpc_endpoint.id))
    error_message = "connection.vpc_endpoint.id must be the ID of a VPC endpoint, such as vpce-0123456789abcdef0. Got \"${try(coalesce(var.connection.vpc_endpoint.id), "null")}\"."
  }

  validation {
    condition     = var.connection.vpc_endpoint == null || var.connection.ip_type == "ipv4"
    error_message = "connection.ip_type is for a public endpoint. With vpc_endpoint the VPC decides. Remove one of them."
  }
}

variable "tls" {
  description = "Encryption between the other mail server and this endpoint. 1.2 (default) or 1.3 is the oldest TLS version that is accepted. optional also takes mail without encryption, only for type open, or for password with a vpc_endpoint."
  type        = string
  default     = "1.2"
  nullable    = false

  validation {
    condition     = contains(["1.2", "1.3", "optional"], var.tls)
    error_message = "tls must be 1.2, 1.3 or optional. Got \"${var.tls}\"."
  }

  validation {
    condition     = var.tls != "optional" || var.connection.type == "open" || var.connection.type == "password" && var.connection.vpc_endpoint != null
    error_message = "tls = \"optional\" works only with connection.type open, or password with a vpc_endpoint. Got type \"${coalesce(var.connection.type, "null")}\"."
  }
}

variable "fips" {
  description = "true uses TLS modules that are validated for FIPS, only in Regions of the US and Canada. There AWS wants it for type certificate and for a public type password, so the module then sets it by itself. A change of this can need a new endpoint."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.fips || var.tls != "optional"
    error_message = "fips = true always needs TLS. Set tls to 1.2 or 1.3."
  }
}

variable "enabled" {
  description = "false closes the endpoint: it refuses all mail, but the fixed price stays. To stop the cost, remove the module."
  type        = bool
  default     = true
  nullable    = false
}

variable "rules" {
  description = "What happens with a mail, in this order, 1 to 40 rules. conditions must all match, and unless must not match; without both the rule is for every mail. Each condition is { property, operator, values }, see the table in the README. actions run in order, 1 to 10, each with exactly one of: add_header, archive, s3, sns, lambda, relay, replace_recipients, send, bounce or drop = true. on_failure is continue (default) or drop. send works only for mails with a From address of your own identities, and needs configuration_set_arns: the default configuration set of each identity, which every identity of integration/ses/sending has, or [] when there is none. A mail that no rule stores or sends is lost."
  type = list(object({
    name = string
    conditions = optional(list(object({
      property = string
      operator = optional(string, null)
      values   = list(string)
    })), [])
    unless = optional(list(object({
      property = string
      operator = optional(string, null)
      values   = list(string)
    })), [])
    actions = list(object({
      add_header         = optional(object({ name = string, value = string }), null)
      archive            = optional(object({ id = optional(string, null) }), null)
      s3                 = optional(object({ bucket_arn = string, prefix = optional(string, null), encrypted_bucket = optional(object({ kms_key_arn = string }), null) }), null)
      sns                = optional(object({ topic_arn = string, headers_only = optional(bool, false), base64 = optional(bool, false), encrypted_topic = optional(object({ kms_key_arn = string }), null) }), null)
      lambda             = optional(object({ function_arn = string, wait = optional(bool, false), retry_minutes = optional(number, null) }), null)
      relay              = optional(object({ to = string, keep_mail_from = optional(bool, false) }), null)
      replace_recipients = optional(list(string), null)
      send               = optional(object({ identity_arns = list(string), configuration_set_arns = list(string) }), null)
      bounce             = optional(object({ sender = string, reason = string, smtp_code = optional(string, "550"), status_code = optional(string, "5.7.1"), message = optional(string, null) }), null)
      drop               = optional(bool, false)
      on_failure         = optional(string, "continue")
    }))
  }))
  nullable = false

  validation {
    condition     = length(var.rules) >= 1 && length(var.rules) <= 40 && alltrue([for rule in var.rules : can(regex("^[A-Za-z0-9_.-]{1,32}$", rule.name))]) && length(distinct(var.rules[*].name)) == length(var.rules)
    error_message = "rules needs 1 to 40 entries, each with its own name of 1 to 32 letters, digits and _ . -. Got: ${join(", ", [for rule in var.rules : coalesce(rule.name, "null")])}."
  }

  validation {
    condition     = alltrue([for rule in var.rules : try(length(rule.conditions) <= 10 && length(rule.unless) <= 10 && length(rule.actions) >= 1 && length(rule.actions) <= 10, false)])
    error_message = "rules[*] take at most 10 conditions, 10 unless and 1 to 10 actions. Wrong: ${join(", ", [for rule in var.rules : rule.name if !try(length(rule.conditions) <= 10 && length(rule.unless) <= 10 && length(rule.actions) >= 1 && length(rule.actions) <= 10, false)])}."
  }

  validation {
    condition = alltrue(flatten([for rule in var.rules : [for action in rule.actions : length([
      for used in [action.add_header != null, action.archive != null, action.s3 != null, action.sns != null, action.lambda != null, action.relay != null, action.replace_recipients != null, action.send != null, action.bounce != null, action.drop] : used if used
    ]) == 1]]))
    error_message = "rules[*].actions[*] need exactly one of add_header, archive, s3, sns, lambda, relay, replace_recipients, send, bounce and drop. For more, write more actions."
  }

  validation {
    condition     = alltrue(flatten([for rule in var.rules : [for action in rule.actions : contains(["continue", "drop"], action.on_failure)]]))
    error_message = "rules[*].actions[*].on_failure must be continue or drop."
  }

  validation {
    condition     = alltrue(flatten([for rule in var.rules : [for action in rule.actions : action.add_header == null || try(can(regex("^[Xx]-[A-Za-z0-9-]{1,62}$", action.add_header.name)) && length(action.add_header.value) >= 1 && length(action.add_header.value) <= 128, false)]]))
    error_message = "rules[*].actions[*].add_header needs a name that starts with X- and has at most 64 letters, digits and -, and a value of 1 to 128 characters."
  }

  validation {
    condition     = alltrue(flatten([for rule in var.rules : [for action in rule.actions : action.archive == null || (try(action.archive.id, null) == null ? var.archive != null : can(regex("^(arn:aws[a-z-]*:ses:[a-z0-9-]+:[0-9]{12}:mailmanager-archive/)?a-[a-z0-9]+$", action.archive.id)))]]))
    error_message = "rules[*].actions[*].archive = {} uses the archive of this module and needs the input archive. For another one set id to its ID or ARN, such as a-1a2b3c4d5e6f."
  }

  validation {
    condition     = alltrue(flatten([for rule in var.rules : [for action in rule.actions : action.s3 == null || try(can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,60}[a-z0-9]$", action.s3.bucket_arn)) && (action.s3.prefix == null || can(regex("^[A-Za-z0-9!_.*'()/-]{1,62}$", action.s3.prefix))) && (action.s3.encrypted_bucket == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", action.s3.encrypted_bucket.kms_key_arn))), false)]]))
    error_message = "rules[*].actions[*].s3 needs bucket_arn, the ARN of a bucket with a name of at most 62 characters, a prefix of at most 62 characters, and in encrypted_bucket.kms_key_arn the ARN of a KMS key."
  }

  validation {
    condition     = alltrue(flatten([for rule in var.rules : [for action in rule.actions : action.sns == null || try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", action.sns.topic_arn)) && !(action.sns.headers_only && action.sns.base64) && (action.sns.encrypted_topic == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", action.sns.encrypted_topic.kms_key_arn))), false)]]))
    error_message = "rules[*].actions[*].sns needs topic_arn, the ARN of a standard topic, and in encrypted_topic.kms_key_arn the ARN of a KMS key. base64 has no meaning with headers_only."
  }

  validation {
    condition     = alltrue(flatten([for rule in var.rules : [for action in rule.actions : action.lambda == null || try(can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_$-]+)?$", action.lambda.function_arn)) && (action.lambda.retry_minutes == null || action.lambda.wait && action.lambda.retry_minutes >= 0 && action.lambda.retry_minutes <= 2160 && floor(action.lambda.retry_minutes) == action.lambda.retry_minutes), false)]]))
    error_message = "rules[*].actions[*].lambda needs function_arn, the ARN of a function. retry_minutes is a whole number from 0 to 2160 and needs wait = true."
  }

  validation {
    condition     = alltrue(flatten([for rule in var.rules : [for action in rule.actions : action.relay == null || try(contains(keys(var.relays), action.relay.to), false)]]))
    error_message = "rules[*].actions[*].relay.to must be a label of relays. Known labels: ${join(", ", keys(var.relays))}."
  }

  validation {
    condition     = alltrue(flatten([for rule in var.rules : [for action in rule.actions : action.replace_recipients == null || try(length(action.replace_recipients) >= 1 && length(action.replace_recipients) <= 100 && length(distinct(action.replace_recipients)) == length(action.replace_recipients) && alltrue([for address in action.replace_recipients : can(regex("^[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+$", address)) && length(address) <= 254]), false)]]))
    error_message = "rules[*].actions[*].replace_recipients needs 1 to 100 different email addresses, without a name."
  }

  validation {
    condition     = alltrue(flatten([for rule in var.rules : [for action in rule.actions : action.send == null || try(length(action.send.identity_arns) > 0 && alltrue([for arn in action.send.identity_arns : can(regex("^arn:aws[a-z-]*:ses:[a-z0-9-]+:[0-9]{12}:identity/.+$", arn))]) && alltrue([for arn in action.send.configuration_set_arns : can(regex("^arn:aws[a-z-]*:ses:[a-z0-9-]+:[0-9]{12}:configuration-set/.+$", arn))]), false)]]))
    error_message = "rules[*].actions[*].send needs identity_arns, the ARNs of verified SES identities that the mails come from, and configuration_set_arns: the ARN of the default configuration set of each identity, or [] when there is none."
  }

  validation {
    condition     = alltrue(flatten([for rule in var.rules : [for action in rule.actions : action.bounce == null || try(can(regex("^[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+$", action.bounce.sender)) && can(regex("^[ -~]{1,256}$", action.bounce.reason)) && can(regex("^[45][0-9][0-9]$", action.bounce.smtp_code)) && can(regex("^[45]\\.[0-9]{1,3}\\.[0-9]{1,3}$", action.bounce.status_code)) && substr(action.bounce.smtp_code, 0, 1) == substr(action.bounce.status_code, 0, 1) && (action.bounce.message == null || can(regex("^[\\r\\n -~]{1,500}$", action.bounce.message))), false)]]))
    error_message = "rules[*].actions[*].bounce needs sender (a verified address), reason (1 to 256 plain characters), and smtp_code such as 550 with a status_code that starts with the same digit, such as 5.7.1. message has 1 to 500 plain characters."
  }
}

variable "relays" {
  description = "Other mail servers that rules can pass a mail to, by your own label, such as Google Workspace or Microsoft 365. server is the public host name, port 25 (default) or another one. login = { secret_arn } is a secret with {\"username\": \"...\", \"password\": \"...\"}; without it the server must accept the addresses of AWS, and each recipient domain must be a verified SES identity. At most 40 in a Region. TLS is always used."
  type = map(object({
    server = string
    port   = optional(number, 25)
    login  = optional(object({ secret_arn = string }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.relays) <= 40 && alltrue([for label, relay in var.relays : can(regex("^[a-z][a-z0-9_-]{0,31}$", label)) && try(can(regex("^[A-Za-z0-9.-]{1,100}$", relay.server)) && relay.port >= 1 && relay.port <= 65535 && floor(relay.port) == relay.port, false)])
    error_message = "relays needs labels that start with a lowercase letter and have at most 32 lowercase letters, digits, _ and -, a server name of at most 100 characters, and a port from 1 to 65535. Got ${jsonencode({ for label, relay in var.relays : label => try("${relay.server}:${relay.port}", null) })}."
  }

  validation {
    condition     = alltrue([for relay in values(var.relays) : try(relay.login, null) == null || can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=,.@-]+$", relay.login.secret_arn))])
    error_message = "relays[*].login.secret_arn must be the ARN of a secret, never the password itself. Wrong labels: ${join(", ", [for label, relay in var.relays : label if !(try(relay.login, null) == null || can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=,.@-]+$", relay.login.secret_arn)))])}."
  }
}

variable "archive" {
  description = "Searchable archive for the mails of the rules with archive = {}. Paid by size, off by default (null). retention is how long AWS keeps a mail: THREE_MONTHS (default), SIX_MONTHS, NINE_MONTHS, ONE_YEAR, EIGHTEEN_MONTHS, TWO_YEARS, THIRTY_MONTHS, THREE_YEARS to TEN_YEARS, or PERMANENT. AWS allows one change a week. Removing it deletes all mails after 30 days."
  type        = object({ retention = optional(string, "THREE_MONTHS") })
  default     = null

  validation {
    condition     = var.archive == null ? true : contains(["THREE_MONTHS", "SIX_MONTHS", "NINE_MONTHS", "ONE_YEAR", "EIGHTEEN_MONTHS", "TWO_YEARS", "THIRTY_MONTHS", "THREE_YEARS", "FOUR_YEARS", "FIVE_YEARS", "SIX_YEARS", "SEVEN_YEARS", "EIGHT_YEARS", "NINE_YEARS", "TEN_YEARS", "PERMANENT"], var.archive.retention)
    error_message = "archive.retention must be THREE_MONTHS, SIX_MONTHS, NINE_MONTHS, ONE_YEAR, EIGHTEEN_MONTHS, TWO_YEARS, THIRTY_MONTHS, THREE_YEARS, FOUR_YEARS, FIVE_YEARS, SIX_YEARS, SEVEN_YEARS, EIGHT_YEARS, NINE_YEARS, TEN_YEARS or PERMANENT. Got \"${try(var.archive.retention, "null")}\"."
  }
}

variable "role" {
  description = "Own role for the actions s3, sns, lambda, send and bounce, as { arn }. It must trust ses.amazonaws.com. null (default): the module makes one with only the rights that the rules need."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role. Got \"${try(coalesce(var.role.arn), "null")}\"."
  }

  validation {
    condition     = var.role == null || local.needs_role
    error_message = "role is used only for the actions s3, sns, lambda, send and bounce. No rule has one of them, so remove role."
  }
}

variable "managed_policy_arns" {
  description = "More policies for the role that the module makes. Not for an own role."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.managed_policy_arns) == 0 || var.role == null
    error_message = "managed_policy_arns is for the role of this module. Attach the policies to your own role yourself, or remove role."
  }
}

variable "permissions_boundary_arn" {
  description = "Policy ARN that caps what the role of this module can do. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be null or an IAM policy ARN. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "mail_logs" {
  description = "Logs to CloudWatch Logs, off by default: set create = true. types: messages (each accepted mail), policy (each recipient, accepted or refused, and why) and rules (each action and its result). The default is all three. They have addresses of senders and recipients, but no mail text. retention_in_days is 3."
  type = object({
    create            = optional(bool, false)
    types             = optional(set(string), ["messages", "policy", "rules"])
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(var.mail_logs.types) > 0 && length(setsubtract(var.mail_logs.types, ["messages", "policy", "rules"])) == 0
    error_message = "mail_logs.types must have messages, policy, rules or more of them. Got: ${join(", ", var.mail_logs.types)}. To turn all logs off, set create = false."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.mail_logs.retention_in_days)
    error_message = "mail_logs.retention_in_days must be 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.mail_logs.retention_in_days}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Keys are failed_actions (an action of a rule failed) and, for each relay, <label>_rejected (the other server refused a mail). Each one fires above 0 in 5 minutes. thresholds changes that, disabled skips single keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), local.alarm_keys)) == 0
    error_message = "alarms.thresholds and alarms.disabled take these keys: ${join(", ", local.alarm_keys)}. Got ${join(", ", setunion(keys(var.alarms.thresholds), var.alarms.disabled))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold >= 0, false)])
    error_message = "alarms.thresholds must be 0 or more. Got ${jsonencode(var.alarms.thresholds)}."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be the ARN of a standard SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }
}
