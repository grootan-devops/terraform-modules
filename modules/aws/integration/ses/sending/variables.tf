variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the configuration set and everything that has the name, but not the identity."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces what has the name."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. All three together have at most 64 characters. A change replaces what has the name."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 64
    error_message = "The name <application>-<environment>-<name> must be at most 64 characters, the limit for a configuration set. Got ${length("${var.application}-${var.environment}-${var.name}")}."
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

variable "identity" {
  description = "The domain that sends, such as example.com or news.example.com, or one email address. Lowercase domain. AWS sends no mail before it is verified: for a domain create the records of dns_records, for an address click the link that AWS sends. A change replaces the identity."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^([A-Za-z0-9._%+-]{1,64}@)?([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z][a-z0-9-]*[a-z0-9]$", var.identity)) && length(var.identity) <= 320
    error_message = "identity must be a domain in lowercase, such as example.com, or an email address, such as login@example.com. Got \"${var.identity}\"."
  }
}

variable "mail_from" {
  description = "Own MAIL FROM domain, so that also SPF belongs to your domain. domain is a subdomain of the identity that you use for nothing else, such as bounce.example.com, and another one for each Region. dns_records then has its MX and SPF record. reject_without_mx = true refuses mail while the MX record is missing; false (default) uses amazonses.com until then. null (default) always uses amazonses.com."
  type = object({
    domain            = string
    reject_without_mx = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.mail_from == null || try(endswith(var.mail_from.domain, ".${reverse(split("@", var.identity))[0]}") && can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z][a-z0-9-]*[a-z0-9]$", var.mail_from.domain)), false)
    error_message = "mail_from.domain must be a subdomain of ${reverse(split("@", var.identity))[0]}, in lowercase. Got \"${try(coalesce(var.mail_from.domain), "null")}\"."
  }
}

variable "dmarc" {
  description = "DMARC record in dns_records, for a domain. policy says what others do with mail that only pretends to be from you: none (default) only reports, quarantine puts it in the spam folder, reject refuses it. report_address gets the reports. null leaves the record out, for example when the domain has one already or another call has it. The module only gives the record; it does not create it."
  type = object({
    policy         = optional(string, "none")
    report_address = optional(string, null)
  })
  default = {}

  validation {
    condition     = var.dmarc == null ? true : contains(["none", "quarantine", "reject"], var.dmarc.policy)
    error_message = "dmarc.policy must be none, quarantine or reject. Got \"${try(var.dmarc.policy, "null")}\"."
  }

  validation {
    condition     = try(var.dmarc.report_address, null) == null || can(regex("^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+$", var.dmarc.report_address))
    error_message = "dmarc.report_address must be an email address. Got \"${try(coalesce(var.dmarc.report_address), "null")}\"."
  }
}

variable "forward_feedback_by_email" {
  description = "true (default, as in AWS) sends bounces and complaints as an email to the sender address. false needs an entry in event_destinations with BOUNCE and COMPLAINT, or AWS sends the emails anyway."
  type        = bool
  default     = true
  nullable    = false

  validation {
    condition     = var.forward_feedback_by_email || length(setsubtract(["BOUNCE", "COMPLAINT"], flatten([for destination in values(var.event_destinations) : tolist(destination.events) if destination.enabled]))) == 0
    error_message = "forward_feedback_by_email = false needs an enabled entry in event_destinations for BOUNCE and for COMPLAINT. Without it AWS sends the emails anyway."
  }
}

variable "senders" {
  description = "Who else may send with this identity, by your own label (letters and digits): other accounts, or roles and users in them. arns are IAM ARNs (arn:aws:iam::<account>:root, role or user). from_addresses limits the From address and takes *, such as shop-*@example.com. Empty (default): only this account. The identity must be verified first. Roles of this account need only sender_policy_json."
  type = map(object({
    arns           = list(string)
    from_addresses = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, sender in var.senders : can(regex("^[A-Za-z0-9]{1,64}$", label)) && try(length(sender.arns) > 0 && alltrue([for arn in sender.arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", arn))]), false)])
    error_message = "senders need labels of 1 to 64 letters and digits, and arns with IAM ARNs of accounts (:root), roles or users. * is not accepted. Got ${jsonencode({ for label, sender in var.senders : label => try(sender.arns, null) })}."
  }

  validation {
    condition     = alltrue([for sender in values(var.senders) : try(alltrue([for address in sender.from_addresses : can(regex("^[^@\\s]+@[^@\\s]+$", address))]), false)])
    error_message = "senders[*].from_addresses must be email addresses, with or without *. Got ${jsonencode({ for label, sender in var.senders : label => try(sender.from_addresses, null) })}."
  }
}

variable "cognito_user_pools" {
  description = "Cognito user pools in a Region without SES that send with this identity, by your own label (letters and digits), such as a pool in me-central-1 with an identity in eu-central-1. The value is the ARN of the pool, or arn:aws:cognito-idp:<region>:<account>:userpool/* before the pool exists. A pool in a Region with SES needs no entry. The identity must be verified first."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for label, arn in var.cognito_user_pools : can(regex("^[A-Za-z0-9]{1,64}$", label)) && can(regex("^arn:aws[a-z-]*:cognito-idp:[a-z0-9-]+:[0-9]{12}:userpool/(\\*|[a-z0-9-]+_[A-Za-z0-9]+)$", arn))])
    error_message = "cognito_user_pools needs labels of 1 to 64 letters and digits, and ARNs of user pools with a Region and account. Only the ID of the pool can be *. Got ${jsonencode(var.cognito_user_pools)}."
  }

  validation {
    condition     = length(setintersection(keys(var.cognito_user_pools), keys(var.senders))) == 0
    error_message = "cognito_user_pools and senders must not have the same label. Both have: ${join(", ", setintersection(keys(var.cognito_user_pools), keys(var.senders)))}."
  }
}

variable "require_tls" {
  description = "true (default) sends a mail only over an encrypted connection. A mail server without TLS then gets no mail, and you get a bounce. false also sends unencrypted."
  type        = bool
  default     = true
  nullable    = false
}

variable "sending_enabled" {
  description = "false stops all mail of this configuration set. Mail that names no configuration set and is sent with this identity stops too."
  type        = bool
  default     = true
  nullable    = false
}

variable "max_delivery_seconds" {
  description = "How long AWS tries to deliver a mail, 300 to 50400 seconds. For mail that is useless later, such as a login code. null uses the time of AWS."
  type        = number
  default     = null

  validation {
    condition     = var.max_delivery_seconds == null ? true : var.max_delivery_seconds >= 300 && var.max_delivery_seconds <= 50400 && floor(var.max_delivery_seconds) == var.max_delivery_seconds
    error_message = "max_delivery_seconds must be a whole number from 300 to 50400. Got ${coalesce(var.max_delivery_seconds, 0)}."
  }
}

variable "suppressed_reasons" {
  description = "Which failed addresses get no more mail: BOUNCE, COMPLAINT or both (default). They go on the suppression list of the account. null uses the setting of the account, see account-settings/ses."
  type        = set(string)
  default     = ["BOUNCE", "COMPLAINT"]

  validation {
    condition     = var.suppressed_reasons == null ? true : length(var.suppressed_reasons) > 0 && length(setsubtract(var.suppressed_reasons, ["BOUNCE", "COMPLAINT"])) == 0
    error_message = "suppressed_reasons must have BOUNCE, COMPLAINT or both, or be null. Got ${jsonencode(var.suppressed_reasons)}."
  }
}

variable "reputation_metrics" {
  description = "Bounce and complaint rate of this configuration set as CloudWatch metrics, off by default because CloudWatch costs money for them. alarms.create turns them on too."
  type        = bool
  default     = false
  nullable    = false
}

variable "tracking" {
  description = "Own domain in the links that count opens and clicks, in place of awstrack.me. domain is a subdomain of a verified domain, such as click.example.com. https is required (default), open_only or optional. The first two need a CDN with a certificate for the domain: give its name in cdn_domain_name. dns_records then has the CNAME. Counting itself needs OPEN or CLICK in event_destinations. The identity must be verified first."
  type = object({
    domain          = string
    https           = optional(string, "required")
    cdn_domain_name = optional(string, null)
  })
  default = null

  validation {
    condition     = var.tracking == null || can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.){2,}[a-z][a-z0-9-]*[a-z0-9]$", var.tracking.domain))
    error_message = "tracking.domain must be a subdomain in lowercase, such as click.example.com. Got \"${try(coalesce(var.tracking.domain), "null")}\"."
  }

  validation {
    condition     = var.tracking == null || try(contains(["required", "open_only", "optional"], var.tracking.https), false)
    error_message = "tracking.https must be required, open_only or optional. Got \"${try(coalesce(var.tracking.https), "null")}\"."
  }

  validation {
    condition     = var.tracking == null || try(var.tracking.https == "optional" || var.tracking.cdn_domain_name != null, false)
    error_message = "tracking.https = \"${try(coalesce(var.tracking.https), "null")}\" needs cdn_domain_name: AWS has no certificate for your domain. Without a CDN use https = \"optional\"."
  }

  validation {
    condition     = try(var.tracking.cdn_domain_name, null) == null || can(regex("^([A-Za-z0-9-]+\\.)+[A-Za-z0-9-]+$", var.tracking.cdn_domain_name))
    error_message = "tracking.cdn_domain_name must be a DNS name, such as d111111abcdef8.cloudfront.net. Got \"${try(coalesce(var.tracking.cdn_domain_name), "null")}\"."
  }
}

variable "event_destinations" {
  description = "Where AWS reports what happens with each mail, by your own label, at most 10. events are SEND, REJECT, BOUNCE, COMPLAINT, DELIVERY, OPEN, CLICK, RENDERING_FAILURE, DELIVERY_DELAY and SUBSCRIPTION; the default is the four that show problems. Set exactly one target: sns = { topic_arn }, firehose = { stream_arn }, event_bridge = true (the default bus), or cloudwatch = map of dimension name to { source, default_value }, with source message_tag, email_header or link_tag. enabled = false pauses it."
  type = map(object({
    events       = optional(set(string), ["BOUNCE", "COMPLAINT", "REJECT", "RENDERING_FAILURE"])
    enabled      = optional(bool, true)
    sns          = optional(object({ topic_arn = string }), null)
    firehose     = optional(object({ stream_arn = string }), null)
    event_bridge = optional(bool, false)
    cloudwatch = optional(map(object({
      source        = optional(string, "message_tag")
      default_value = string
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.event_destinations) <= 10 && alltrue([for label in keys(var.event_destinations) : can(regex("^[A-Za-z0-9_-]{1,64}$", label))])
    error_message = "event_destinations takes at most 10 entries, with labels of 1 to 64 letters, digits, _ and -. Got ${length(var.event_destinations)}: ${join(", ", keys(var.event_destinations))}."
  }

  validation {
    condition     = alltrue([for destination in values(var.event_destinations) : try(length([for target in [destination.sns != null, destination.firehose != null, destination.event_bridge, length(destination.cloudwatch) > 0] : target if target]) == 1, false)])
    error_message = "event_destinations[*] need exactly one of sns, firehose, event_bridge and cloudwatch. Wrong: ${join(", ", [for label, destination in var.event_destinations : label if !try(length([for target in [destination.sns != null, destination.firehose != null, destination.event_bridge, length(destination.cloudwatch) > 0] : target if target]) == 1, false)])}."
  }

  validation {
    condition     = alltrue([for destination in values(var.event_destinations) : try(length(destination.events) > 0 && length(setsubtract(destination.events, ["SEND", "REJECT", "BOUNCE", "COMPLAINT", "DELIVERY", "OPEN", "CLICK", "RENDERING_FAILURE", "DELIVERY_DELAY", "SUBSCRIPTION"])) == 0, false)])
    error_message = "event_destinations[*].events must have at least one of SEND, REJECT, BOUNCE, COMPLAINT, DELIVERY, OPEN, CLICK, RENDERING_FAILURE, DELIVERY_DELAY and SUBSCRIPTION. Got ${jsonencode({ for label, destination in var.event_destinations : label => try(destination.events, null) })}."
  }

  validation {
    condition     = alltrue([for destination in values(var.event_destinations) : try(destination.sns, null) == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", destination.sns.topic_arn))])
    error_message = "event_destinations[*].sns.topic_arn must be the ARN of a standard SNS topic. SES does not support FIFO topics. Got ${jsonencode({ for label, destination in var.event_destinations : label => try(destination.sns.topic_arn, null) })}."
  }

  validation {
    condition     = alltrue([for destination in values(var.event_destinations) : try(destination.firehose, null) == null || can(regex("^arn:aws[a-z-]*:firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/[A-Za-z0-9_.-]{1,64}$", destination.firehose.stream_arn))])
    error_message = "event_destinations[*].firehose.stream_arn must be the ARN of a Firehose stream. Got ${jsonencode({ for label, destination in var.event_destinations : label => try(destination.firehose.stream_arn, null) })}."
  }

  validation {
    condition = alltrue(flatten([
      for destination in values(var.event_destinations) : try(concat([length(destination.cloudwatch) <= 10], [
        for name, dimension in destination.cloudwatch : contains(["message_tag", "email_header", "link_tag"], dimension.source) && can(regex("^(ses:)?[A-Za-z0-9_-]{1,250}$", name)) && can(regex("^[A-Za-z0-9_@.-]{1,255}$", dimension.default_value))
      ]), [false])
    ]))
    error_message = "event_destinations[*].cloudwatch takes at most 10 dimensions. Names have letters, digits, _ and -, or are an auto-tag such as ses:from-domain. source is message_tag, email_header or link_tag. default_value has letters, digits and _ - @ . only. Got ${jsonencode({ for label, destination in var.event_destinations : label => try(destination.cloudwatch, null) })}."
  }
}

variable "role" {
  description = "Own role that writes the events to Firehose, as { arn }. It must trust ses.amazonaws.com and allow firehose:PutRecordBatch. null (default): the module makes one when an entry of event_destinations uses firehose."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role. Got \"${try(coalesce(var.role.arn), "null")}\"."
  }

  validation {
    condition     = var.role == null || anytrue([for destination in values(var.event_destinations) : destination.firehose != null])
    error_message = "role is used only for Firehose. Add an entry with firehose to event_destinations, or remove role."
  }
}

variable "managed_policy_arns" {
  description = "More policies for the role that the module makes for Firehose. Not for an own role."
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

variable "dedicated_ips" {
  description = "Own IP addresses, which only you use. Paid, off by default (null): mail then uses the shared addresses of AWS. type = \"managed\": AWS buys, warms up and scales them. type = \"standard\": addresses is your own label to an address that you got from AWS before. In place of type, pool_name uses a pool that exists already. A change of type replaces the pool."
  type = object({
    type      = optional(string, null)
    addresses = optional(map(string), {})
    pool_name = optional(string, null)
  })
  default = null

  validation {
    condition     = var.dedicated_ips == null || try((var.dedicated_ips.type == null) != (var.dedicated_ips.pool_name == null) && contains(["managed", "standard"], coalesce(var.dedicated_ips.type, "managed")), false)
    error_message = "dedicated_ips needs type managed or standard, or pool_name, but not both. Got ${jsonencode(var.dedicated_ips)}."
  }

  validation {
    condition     = var.dedicated_ips == null || try(length(var.dedicated_ips.addresses) == 0 || var.dedicated_ips.type == "standard" && alltrue([for address in values(var.dedicated_ips.addresses) : can(cidrhost("${address}/32", 0))]), false)
    error_message = "dedicated_ips.addresses must be IPv4 addresses and need type = \"standard\". Got ${jsonencode(try(var.dedicated_ips.addresses, null))}."
  }
}

variable "deliverability_manager" {
  description = "Settings of Virtual Deliverability Manager only for this configuration set, in place of those of the account. Each field is true, false or null (as the account). It works only when account-settings/ses has turned the paid feature on. null (default) uses the settings of the account."
  type = object({
    engagement_metrics        = optional(bool, null)
    optimized_shared_delivery = optional(bool, null)
  })
  default = null

  validation {
    condition     = var.deliverability_manager == null ? true : var.deliverability_manager.engagement_metrics != null || var.deliverability_manager.optimized_shared_delivery != null
    error_message = "deliverability_manager needs engagement_metrics or optimized_shared_delivery. Leave it out to use the settings of the account."
  }
}

variable "contact_list" {
  description = "List of recipients and the topics that they can subscribe to, off by default (null). AWS allows only one for each account, so only one call may have it. topics is the topic name to { display_name, description, subscribed_by_default }, at most 20. The contacts themselves come from your app."
  type = object({
    description = optional(string, null)
    topics = optional(map(object({
      display_name          = string
      description           = optional(string, null)
      subscribed_by_default = optional(bool, false)
    })), {})
  })
  default = null

  validation {
    condition     = var.contact_list == null || try(length(var.contact_list.topics) <= 20 && alltrue([for name, topic in var.contact_list.topics : can(regex("^[A-Za-z0-9_-]{1,64}$", name)) && length(topic.display_name) > 0]), false)
    error_message = "contact_list.topics takes at most 20 topics, with names of 1 to 64 letters, digits, _ and -, and a display_name. Got ${jsonencode(try(keys(var.contact_list.topics), null))}."
  }
}

variable "templates" {
  description = "Mail templates, by your own label. subject, html and text can have placeholders such as {{name}}. At least one of html and text. The name in AWS is <application>-<environment>-<name>-<label>, see the output template_names."
  type = map(object({
    subject = string
    html    = optional(string, null)
    text    = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.templates) : can(regex("^[A-Za-z0-9_-]+$", label)) && length("${var.application}-${var.environment}-${var.name}-${label}") <= 64])
    error_message = "templates need labels of letters, digits, _ and -, and the name <application>-<environment>-<name>-<label> has at most 64 characters. Got ${join(", ", keys(var.templates))}."
  }

  validation {
    condition     = alltrue([for template in values(var.templates) : try(length(template.subject) > 0 && (template.html != null || template.text != null), false)])
    error_message = "templates[*] need a subject, and html, text or both. Wrong: ${join(", ", [for label, template in var.templates : label if !try(length(template.subject) > 0 && (template.html != null || template.text != null), false)])}."
  }
}

variable "tenants" {
  description = "Customers or teams that you send for, by your own label. AWS counts the reputation of each one alone and can stop one without the others. Each tenant may use this identity, configuration set and these templates. Off by default, because a tenant can cost money. The name in AWS is <application>-<environment>-<name>-<label>."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for label in var.tenants : try(can(regex("^[A-Za-z0-9_-]+$", label)) && length("${var.application}-${var.environment}-${var.name}-${label}") <= 64, false)])
    error_message = "tenants need labels of letters, digits, _ and -, and the name <application>-<environment>-<name>-<label> has at most 64 characters. Got ${jsonencode(var.tenants)}."
  }
}

variable "global_endpoint" {
  description = "Sends from this Region and a second one at the same time, and only from the other when one fails. Paid, off by default (null). secondary_region is the second Region. It needs the same identity and configuration set there: a second call of this module with the same application, environment and name. A change replaces the endpoint."
  type        = object({ secondary_region = string })
  default     = null

  validation {
    condition     = var.global_endpoint == null || can(regex("^[a-z]{2,}(-[a-z]+)+-[0-9]+$", var.global_endpoint.secondary_region))
    error_message = "global_endpoint.secondary_region must be a Region, such as eu-west-1. Got \"${try(coalesce(var.global_endpoint.secondary_region), "null")}\"."
  }
}

variable "alarms" {
  description = "CloudWatch alarms for the mail of this configuration set, off by default. Keys are bounce_rate (0.02, which is 2 %) and complaint_rate (0.001, which is 0.1 %), the highest rates that AWS recommends. disabled skips single keys. create = true also turns on reputation_metrics."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["bounce_rate", "complaint_rate"])) == 0
    error_message = "alarms.thresholds and alarms.disabled take only bounce_rate and complaint_rate. Got ${join(", ", setunion(keys(var.alarms.thresholds), var.alarms.disabled))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold > 0 && threshold <= 1, false)])
    error_message = "alarms.thresholds are shares from 0 to 1, without 0: 0.02 is 2 %. Got ${jsonencode(var.alarms.thresholds)}."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be the ARN of a standard SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }
}
