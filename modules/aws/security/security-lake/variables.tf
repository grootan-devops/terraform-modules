variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change gives the subscribers and roles new tags and names, the data lake stays."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change gives the subscribers and roles new tags and names, the data lake stays."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change gives the subscribers and roles new tags and names, the data lake stays."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 50
    error_message = "The name <application>-<environment>-<name> must be at most 50 characters, because it is also part of the names of the subscribers. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the data lake, the subscribers and the roles. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "encryption" {
  description = "Encryption of the buckets in all Regions: customer_key uses kms_key_arn, aws_key uses the key of S3 (SSE-S3). AWS always encrypts, so there is no off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key in the main Region. Needed with customer_key, not allowed with aws_key. Security Lake takes no multi-Region key."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[0-9a-f-]{36}$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key for one Region. Key IDs, aliases and multi-Region keys (mrk-) are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "retention" {
  description = "How long logs are kept in every Region without a retention of its own. delete_after_days: 365 by default, 0 keeps them forever. move_after_days: storage class to days, such as STANDARD_IA = 30."
  type = object({
    delete_after_days = optional(number, 365)
    move_after_days   = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for class, days in var.retention.move_after_days : contains(["STANDARD_IA", "ONEZONE_IA", "INTELLIGENT_TIERING", "GLACIER_IR", "GLACIER", "DEEP_ARCHIVE"], class) && days >= (endswith(class, "_IA") ? 30 : 1) && floor(days) == days && (var.retention.delete_after_days == 0 || days < var.retention.delete_after_days)]) && var.retention.delete_after_days >= 0 && floor(var.retention.delete_after_days) == var.retention.delete_after_days
    error_message = "retention needs whole days. move_after_days takes STANDARD_IA and ONEZONE_IA (from 30 days), INTELLIGENT_TIERING, GLACIER_IR, GLACIER and DEEP_ARCHIVE (from 1 day), each before delete_after_days. Got ${jsonencode(var.retention)}."
  }
}

variable "other_regions" {
  description = "More Regions with a data lake, by Region name, besides the main one of the provider. kms_key_arn is a key of that Region, needed exactly with customer_key. copy_to_main_region = true also copies its logs to the main Region, so that one subscriber sees all; you then pay twice for storage. retention replaces the general one."
  type = map(object({
    kms_key_arn         = optional(string, null)
    copy_to_main_region = optional(bool, false)
    retention = optional(object({
      delete_after_days = optional(number, 365)
      move_after_days   = optional(map(number), {})
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for region, settings in var.other_regions : settings != null && can(regex("^[a-z]{2,}(-[a-z]+)+-[0-9]+$", region))])
    error_message = "other_regions needs Region names as keys, such as eu-west-1 = { ... }, and no null. Got ${join(", ", keys(var.other_regions))}."
  }

  validation {
    condition     = alltrue([for settings in values(var.other_regions) : (var.encryption == "customer_key") == (try(settings.kms_key_arn, null) != null)])
    error_message = "other_regions[*].kms_key_arn is needed exactly when encryption is customer_key. Wrong for: ${join(", ", [for region, settings in var.other_regions : region if(var.encryption == "customer_key") != (try(settings.kms_key_arn, null) != null)])}."
  }

  validation {
    condition     = alltrue([for region, settings in var.other_regions : try(settings.kms_key_arn, null) == null || can(regex("^arn:aws[a-z-]*:kms:${region}:[0-9]{12}:key/[0-9a-f-]{36}$", settings.kms_key_arn))])
    error_message = "other_regions[*].kms_key_arn must be the ARN of a KMS key of that Region, and not a multi-Region key (mrk-). Got ${jsonencode({ for region, settings in var.other_regions : region => try(settings.kms_key_arn, null) })}."
  }

  validation {
    condition     = alltrue([for settings in values(var.other_regions) : try(settings.retention, null) == null || try(alltrue([for class, days in settings.retention.move_after_days : contains(["STANDARD_IA", "ONEZONE_IA", "INTELLIGENT_TIERING", "GLACIER_IR", "GLACIER", "DEEP_ARCHIVE"], class) && days >= (endswith(class, "_IA") ? 30 : 1) && floor(days) == days && (settings.retention.delete_after_days == 0 || days < settings.retention.delete_after_days)]) && settings.retention.delete_after_days >= 0 && floor(settings.retention.delete_after_days) == settings.retention.delete_after_days, false)])
    error_message = "other_regions[*].retention follows the rules of retention: whole days, STANDARD_IA and ONEZONE_IA from 30 days, and each move before delete_after_days. Got ${jsonencode({ for region, settings in var.other_regions : region => try(settings.retention, null) })}."
  }
}

variable "sources" {
  description = "Logs of AWS services to collect, by name: CLOUD_TRAIL_MGMT, EKS_AUDIT, LAMBDA_EXECUTION, ROUTE53, S3_DATA, SH_FINDINGS, VPC_FLOW, WAF. accounts: null is every account of the organization, or this account without one. regions: null is every Region of the data lake. WAF logs of CloudFront come only in us-east-1. version is the format of the logs: 2.0, or 1.0 for all but EKS_AUDIT and WAF."
  type = map(object({
    accounts = optional(set(string), null)
    regions  = optional(set(string), null)
    version  = optional(string, "2.0")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, source in var.sources : source != null && contains(["CLOUD_TRAIL_MGMT", "EKS_AUDIT", "LAMBDA_EXECUTION", "ROUTE53", "S3_DATA", "SH_FINDINGS", "VPC_FLOW", "WAF"], name)])
    error_message = "sources takes CLOUD_TRAIL_MGMT, EKS_AUDIT, LAMBDA_EXECUTION, ROUTE53, S3_DATA, SH_FINDINGS, VPC_FLOW and WAF, and no null: use {} for the defaults. Got ${join(", ", keys(var.sources))}."
  }

  validation {
    condition     = alltrue([for source in values(var.sources) : try(source.accounts, null) == null || try(length(source.accounts) > 0 && alltrue([for account in source.accounts : can(regex("^[0-9]{12}$", account))]), false)])
    error_message = "sources[*].accounts must have 12-digit account IDs. Leave it out for all accounts. Got ${jsonencode({ for name, source in var.sources : name => try(source.accounts, null) })}."
  }

  validation {
    condition     = alltrue([for source in values(var.sources) : try(source.regions, null) == null || try(length(source.regions) > 0 && alltrue([for region in source.regions : can(regex("^[a-z]{2,}(-[a-z]+)+-[0-9]+$", region))]), false)])
    error_message = "sources[*].regions must have Region names. Leave it out for all Regions of the data lake. Got ${jsonencode({ for name, source in var.sources : name => try(source.regions, null) })}."
  }

  validation {
    condition     = alltrue([for name, source in var.sources : try(can(regex("^[0-9]\\.[0-9]$", source.version)) && !(contains(["EKS_AUDIT", "WAF"], name) && startswith(source.version, "1.")), false)])
    error_message = "sources[*].version must be a version such as 2.0. EKS_AUDIT and WAF have no version 1. Got ${jsonencode({ for name, source in var.sources : name => try(source.version, null) })}."
  }
}

variable "custom_sources" {
  description = "Logs of other tools, by name (at most 20 characters). The tool writes OCSF files in Parquet format itself. principal is the account that writes, external_id its shared ID. event_classes are OCSF classes such as AUTHENTICATION. regions: null is the main Region. A change of any field replaces the source, the files stay."
  type = map(object({
    principal     = string
    external_id   = string
    event_classes = optional(set(string), null)
    regions       = optional(set(string), null)
    version       = optional(string, "1.0")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, source in var.custom_sources : source != null && can(regex("^[A-Za-z0-9_.-]{1,20}$", name))]) && length(var.custom_sources) <= 50
    error_message = "custom_sources needs names of 1 to 20 letters, digits and _ . -, no null, and at most 50 entries. Got ${join(", ", keys(var.custom_sources))}."
  }

  validation {
    condition     = alltrue([for source in values(var.custom_sources) : try(can(regex("^([0-9]{12}|[a-z0-9.-]+\\.(amazonaws|amazon)\\.com)$", source.principal)) && can(regex("^[A-Za-z0-9_+=,.@:/-]{2,}$", source.external_id)) && length(source.external_id) <= 1224, false)])
    error_message = "custom_sources[*].principal must be a 12-digit account ID or an AWS service such as appfabric.amazonaws.com, and external_id 2 to 1224 letters, digits and _ + = , . @ : / -. Wrong for: ${join(", ", [for name, source in var.custom_sources : name if !try(can(regex("^([0-9]{12}|[a-z0-9.-]+\\.(amazonaws|amazon)\\.com)$", source.principal)) && can(regex("^[A-Za-z0-9_+=,.@:/-]{2,}$", source.external_id)) && length(source.external_id) <= 1224, false)])}."
  }

  validation {
    condition     = alltrue([for source in values(var.custom_sources) : try(source.event_classes, null) == null || try(length(source.event_classes) > 0 && alltrue([for class in source.event_classes : can(regex("^[A-Z0-9_]+$", class))]), false)])
    error_message = "custom_sources[*].event_classes must be names of OCSF classes in capital letters, such as DNS_ACTIVITY. Got ${jsonencode({ for name, source in var.custom_sources : name => try(source.event_classes, null) })}."
  }

  validation {
    condition     = alltrue([for source in values(var.custom_sources) : try(source.regions, null) == null || try(length(source.regions) > 0 && alltrue([for region in source.regions : can(regex("^[a-z]{2,}(-[a-z]+)+-[0-9]+$", region))]), false)])
    error_message = "custom_sources[*].regions must have Region names. Leave it out for the main Region. Got ${jsonencode({ for name, source in var.custom_sources : name => try(source.regions, null) })}."
  }

  validation {
    condition     = alltrue([for source in values(var.custom_sources) : try(can(regex("^[A-Za-z0-9._-]{1,32}$", source.version)), false)])
    error_message = "custom_sources[*].version must be 1 to 32 letters, digits and . _ -. Got ${jsonencode({ for name, source in var.custom_sources : name => try(source.version, null) })}."
  }
}

variable "subscribers" {
  description = "Who may read, by your own label. principal is the account and external_id the ID that the subscriber gives you. access: data reads the files, query uses Athena through Lake Formation. sources and custom_sources are keys of the inputs with these names. region: null is the main Region, and a subscriber reads only there. notification, only for data: {} makes an SQS queue, { https = { endpoint, method } } calls an HTTPS address for each new file."
  type = map(object({
    principal      = string
    external_id    = string
    access         = optional(string, "data")
    sources        = optional(set(string), [])
    custom_sources = optional(set(string), [])
    region         = optional(string, null)
    description    = optional(string, null)
    notification = optional(object({
      https = optional(object({ endpoint = string, method = optional(string, "POST") }), null)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, subscriber in var.subscribers : subscriber != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-${label}") <= 64])
    error_message = "subscribers must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-<label> is at most 64 characters. Got ${join(", ", keys(var.subscribers))}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(can(regex("^([0-9]{12}|[a-z0-9.-]+\\.(amazonaws|amazon)\\.com)$", subscriber.principal)) && can(regex("^[A-Za-z0-9_+=,.@:/-]{2,}$", subscriber.external_id)) && length(subscriber.external_id) <= 1224, false)])
    error_message = "subscribers[*].principal must be a 12-digit account ID or an AWS service, and external_id 2 to 1224 letters, digits and _ + = , . @ : / -. Wrong for: ${join(", ", [for label, subscriber in var.subscribers : label if !try(can(regex("^([0-9]{12}|[a-z0-9.-]+\\.(amazonaws|amazon)\\.com)$", subscriber.principal)) && can(regex("^[A-Za-z0-9_+=,.@:/-]{2,}$", subscriber.external_id)) && length(subscriber.external_id) <= 1224, false)])}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(contains(["data", "query"], subscriber.access), false)])
    error_message = "subscribers[*].access must be data (reads the files) or query (Athena). Got ${jsonencode({ for label, subscriber in var.subscribers : label => try(subscriber.access, null) })}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(length(subscriber.sources) + length(subscriber.custom_sources) >= 1 && length(subscriber.sources) + length(subscriber.custom_sources) <= 10 && length(setsubtract(subscriber.sources, keys(var.sources))) == 0 && length(setsubtract(subscriber.custom_sources, keys(var.custom_sources))) == 0, false)])
    error_message = "subscribers[*] needs 1 to 10 entries in sources and custom_sources together, and each must be a key of the input with the same name. Got ${jsonencode({ for label, subscriber in var.subscribers : label => try(concat(tolist(subscriber.sources), tolist(subscriber.custom_sources)), null) })}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(subscriber.region, null) == null || can(regex("^[a-z]{2,}(-[a-z]+)+-[0-9]+$", subscriber.region))])
    error_message = "subscribers[*].region must be a Region name. Got ${jsonencode({ for label, subscriber in var.subscribers : label => try(subscriber.region, null) })}."
  }

  validation {
    condition     = alltrue([for subscriber in values(var.subscribers) : try(subscriber.notification, null) == null || try(subscriber.access == "data" && (subscriber.notification.https == null || (contains(["POST", "PUT"], subscriber.notification.https.method) && can(regex("^https://.+", subscriber.notification.https.endpoint)))), false)])
    error_message = "subscribers[*].notification works only with access data. https.endpoint must start with https://, and https.method is POST or PUT. Wrong for: ${join(", ", [for label, subscriber in var.subscribers : label if !(try(subscriber.notification, null) == null || try(subscriber.access == "data" && (subscriber.notification.https == null || (contains(["POST", "PUT"], subscriber.notification.https.method) && can(regex("^https://.+", subscriber.notification.https.endpoint)))), false))])}."
  }
}

variable "roles" {
  description = "The roles that Security Lake needs. By default the module makes each one that is in use: metastore (always), replication (copies between Regions), crawler (one for each custom source) and notification (HTTPS messages). managed_policy_arns and permissions_boundary_arn extend a role; role = { arn } uses your own, for example one that the console made."
  type = object({
    metastore = optional(object({
      role                     = optional(object({ arn = string }), null)
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string, null)
    }), {})
    replication = optional(object({
      role                     = optional(object({ arn = string }), null)
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string, null)
    }), {})
    crawler = optional(object({
      role                     = optional(object({ arn = string }), null)
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string, null)
    }), {})
    notification = optional(object({
      role                     = optional(object({ arn = string }), null)
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string, null)
    }), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for settings in values(var.roles) : try(settings.role, null) == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", settings.role.arn))])
    error_message = "roles[*].role.arn must be the ARN of an IAM role."
  }

  validation {
    condition     = alltrue([for settings in values(var.roles) : try(settings.role, null) == null || length(settings.managed_policy_arns) == 0 && settings.permissions_boundary_arn == null])
    error_message = "roles[*].managed_policy_arns and permissions_boundary_arn belong to the role of the module. Leave them out together with role."
  }
}

variable "alarms" {
  description = "CloudWatch alarms for the size of the logs in the main Region, off by default. The key is <source in lowercase>_size, such as vpc_flow_size. An alarm exists only with an entry in thresholds, in GiB, because only you know what is normal. disabled skips single keys."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), [for name in keys(var.sources) : "${lower(name)}_size"])) == 0 && alltrue([for size in values(var.alarms.thresholds) : try(size > 0, false)])
    error_message = "alarms.disabled and thresholds take these keys: ${join(", ", [for name in keys(var.sources) : "${lower(name)}_size"])}. Thresholds must be greater than 0. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }
}
