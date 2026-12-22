variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name>, used in the Name and Application tags and in child resource names."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.application)) > 0
    error_message = "application must be non-empty. Got ${jsonencode(var.application)}."
  }

  validation {
    condition     = can(regex("^[\\p{L}\\p{Z}\\p{N}_./=+@-]+$", var.application))
    error_message = "application ${jsonencode(var.application)} may contain only letters, digits, spaces and _ . / = + - @. \":\" and \"*\" are not allowed (log group child names follow [^:*]*)."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got ${jsonencode(var.environment)}."
  }
}

variable "name" {
  description = "Component name. Last part of the rendered name <application>-<environment>-<name> (Name tag, alarm and log group child names). The zone's DNS name is zone.domain_name, not this."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.name)) > 0
    error_message = "name must be non-empty. Got ${jsonencode(var.name)}."
  }

  validation {
    condition     = can(regex("^[\\p{L}\\p{Z}\\p{N}_./=+@-]+$", var.name))
    error_message = "name ${jsonencode(var.name)} may contain only letters, digits, spaces and _ . / = + - @. \":\" and \"*\" are not allowed (log group child names follow [^:*]*)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 229
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 229, so the longest alarm name <rendered>-dnssec_ksk_needing_action stays within 255."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource. Governance tags (Application, Environment, Name, ManagedBy) are merged last and cannot be overridden. At most 46 distinct keys counting the 4 governance tags."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} distinct keys with the 4 governance tags. Allowed: at most 46 (AWS allows 50 tags per resource; leave room for the stack's default_tags)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }

  validation {
    condition = alltrue([
      for key, value in var.tags :
      can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))
    ])
    error_message = "tags keys must be 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)))])}."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed symmetric KMS key (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT) in us-east-1 and in the caller's account that encrypts the query log group, the module's only resource with encryption at rest. Required for every zone, also private zones and public zones with logging off. ARN form only (CloudWatch Logs takes no key ID or alias); multi-Region keys (key/mrk-...) are accepted. It does not sign DNSSEC: signing keys are dnssec.key_signing_keys[*].signing_key_arn. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<36-character key ID or mrk-<32 hex>>). Key IDs, aliases and AWS managed keys are not accepted. Got ${jsonencode(var.kms_key_arn)}."
  }

  validation {
    condition     = try(split(":", var.kms_key_arn)[3] == "us-east-1", false)
    error_message = "kms_key_arn must name a key in us-east-1, where Route 53 query log groups must live. Got Region ${jsonencode(try(split(":", var.kms_key_arn)[3], var.kms_key_arn))}."
  }
}

variable "zone" {
  description = "The hosted zone. domain_name is the DNS name (ForceNew). type is public or private (ForceNew; a zone cannot change type). comment at most 256 characters (null keeps the provider default). force_destroy deletes every record, also records made outside Terraform, on destroy. vpc_ids maps a stable key to a VPC ID: required for private zones (1 to 300), not allowed for public zones; the set is exclusive. delegation_set_id: reusable delegation set, public zones only. timeouts: Go durations for create, update and delete (provider default 30m each)."
  type = object({
    domain_name       = string
    type              = string
    comment           = optional(string, null)
    force_destroy     = optional(bool, false)
    vpc_ids           = optional(map(string), {})
    delegation_set_id = optional(string, null)
    timeouts = optional(object({
      create = optional(string, null)
      update = optional(string, null)
      delete = optional(string, null)
    }), {})
  })
  nullable = false

  validation {
    condition     = var.zone.domain_name == null ? false : can(regex("^([a-z0-9_-]{1,63}\\.)+[a-z0-9_-]{1,63}$", var.zone.domain_name)) && length(var.zone.domain_name) <= 255
    error_message = "zone.domain_name ${jsonencode(var.zone.domain_name)} is invalid. Allowed: at least two dot-separated labels of 1 to 63 lowercase letters, digits, _ or -, at most 255 characters in total, no trailing dot, no leading * (wildcards are records, not zones). Use Punycode (xn--) for internationalised names."
  }

  validation {
    condition     = var.zone.type == null ? false : contains(["public", "private"], var.zone.type)
    error_message = "zone.type must be public or private. Got ${jsonencode(var.zone.type)}."
  }

  validation {
    condition     = var.zone.comment == null ? true : length(var.zone.comment) <= 256
    error_message = "zone.comment must be at most 256 characters. Got ${var.zone.comment == null ? 0 : length(var.zone.comment)}."
  }

  validation {
    condition     = var.zone.delegation_set_id == null ? true : length(var.zone.delegation_set_id) >= 1 && length(var.zone.delegation_set_id) <= 32
    error_message = "zone.delegation_set_id must be null or 1 to 32 characters. Got ${jsonencode(var.zone.delegation_set_id)}."
  }

  validation {
    condition     = alltrue([for id in values(var.zone.vpc_ids) : can(regex("^vpc-([0-9a-f]{8}|[0-9a-f]{17})$", id))])
    error_message = "zone.vpc_ids values must be VPC IDs (vpc- followed by 8 or 17 lowercase hex characters). Invalid: ${join(", ", [for key, id in var.zone.vpc_ids : "${key}=${jsonencode(id)}" if !can(regex("^vpc-([0-9a-f]{8}|[0-9a-f]{17})$", id))])}."
  }

  validation {
    condition     = length(distinct(values(var.zone.vpc_ids))) == length(var.zone.vpc_ids)
    error_message = "zone.vpc_ids values must be distinct. Duplicates: ${join(", ", distinct([for id in values(var.zone.vpc_ids) : id if length([for other in values(var.zone.vpc_ids) : other if other == id]) > 1]))}."
  }

  validation {
    condition     = length(var.zone.vpc_ids) <= 300
    error_message = "zone.vpc_ids allows at most 300 VPCs per private hosted zone (AWS quota). Got ${length(var.zone.vpc_ids)}."
  }

  # X4
  validation {
    condition     = !(var.zone.type == "private" && var.zone.delegation_set_id != null)
    error_message = "zone.delegation_set_id ${jsonencode(var.zone.delegation_set_id)} is set on a private zone. Allowed: reusable delegation sets on public zones only."
  }

  # X5
  validation {
    condition     = var.zone.type != "private" || length(var.zone.vpc_ids) > 0
    error_message = "zone.type = \"private\" needs at least one entry in zone.vpc_ids (AWS creates a private zone with a VPC). Got none."
  }

  # X6
  validation {
    condition     = var.zone.type != "public" || length(var.zone.vpc_ids) == 0
    error_message = "zone.type = \"public\" must not set zone.vpc_ids (VPC associations make a zone private). Got ${length(var.zone.vpc_ids)}: ${join(", ", keys(var.zone.vpc_ids))}."
  }

  validation {
    condition = alltrue([
      for value in [var.zone.timeouts.create, var.zone.timeouts.update, var.zone.timeouts.delete] :
      value == null ? true : can(regex("^([0-9]+(\\.[0-9]+)?(ns|us|ms|s|m|h))+$", value))
    ])
    error_message = "zone.timeouts values must be null or Go durations such as 30m or 2h. Got create = ${jsonencode(var.zone.timeouts.create)}, update = ${jsonencode(var.zone.timeouts.update)}, delete = ${jsonencode(var.zone.timeouts.delete)}."
  }
}

variable "dnssec" {
  description = "DNSSEC signing, public zones only, off by default. key_signing_keys maps a stable KSK name (^[A-Za-z0-9_]{3,128}$, the Route 53 KSK name; renaming replaces the KSK and breaks the chain of trust) to { signing_key_arn, status }. signing_key_arn is a customer managed ECC_NIST_P256 SIGN_VERIFY key ARN in us-east-1 and the caller's account, unique per KSK. 1 or 2 keys when create = true, none when false. signing_status SIGNING needs at least one ACTIVE key. Do not change a KSK's signing_key_arn in place: add a second KSK with the new key, roll the DS record, then remove the old one."
  type = object({
    create         = optional(bool, false)
    signing_status = optional(string, "SIGNING")
    key_signing_keys = optional(map(object({
      signing_key_arn = string
      status          = optional(string, "ACTIVE")
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["SIGNING", "NOT_SIGNING"], var.dnssec.signing_status)
    error_message = "dnssec.signing_status must be SIGNING or NOT_SIGNING. Got ${jsonencode(var.dnssec.signing_status)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.dnssec.key_signing_keys) : can(regex("^[A-Za-z0-9_]{3,128}$", key))])
    error_message = "dnssec.key_signing_keys keys are the KSK names and must match ^[A-Za-z0-9_]{3,128}$. Invalid: ${join(", ", [for key in keys(var.dnssec.key_signing_keys) : jsonencode(key) if !can(regex("^[A-Za-z0-9_]{3,128}$", key))])}."
  }

  validation {
    condition     = alltrue([for ksk in values(var.dnssec.key_signing_keys) : contains(["ACTIVE", "INACTIVE"], ksk.status)])
    error_message = "dnssec.key_signing_keys[*].status must be ACTIVE or INACTIVE. Invalid: ${join(", ", [for key, ksk in var.dnssec.key_signing_keys : "${key}=${jsonencode(ksk.status)}" if !contains(["ACTIVE", "INACTIVE"], ksk.status)])}."
  }

  validation {
    condition     = alltrue([for ksk in values(var.dnssec.key_signing_keys) : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", ksk.signing_key_arn))])
    error_message = "dnssec.key_signing_keys[*].signing_key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key-id>); key IDs and aliases are not accepted. Invalid: ${join(", ", [for key, ksk in var.dnssec.key_signing_keys : "${key}=${jsonencode(ksk.signing_key_arn)}" if !can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", ksk.signing_key_arn))])}."
  }

  # X8 (signing keys)
  validation {
    condition     = alltrue([for ksk in values(var.dnssec.key_signing_keys) : try(split(":", ksk.signing_key_arn)[3] == "us-east-1", false)])
    error_message = "dnssec.key_signing_keys[*].signing_key_arn must name a key in us-east-1 (Route 53 DNSSEC requirement). Invalid: ${join(", ", [for key, ksk in var.dnssec.key_signing_keys : "${key} (Region ${try(split(":", ksk.signing_key_arn)[3], "unknown")})" if !try(split(":", ksk.signing_key_arn)[3] == "us-east-1", false)])}."
  }

  validation {
    condition     = length(distinct([for ksk in values(var.dnssec.key_signing_keys) : ksk.signing_key_arn])) == length(var.dnssec.key_signing_keys)
    error_message = "dnssec.key_signing_keys[*].signing_key_arn must be distinct: Route 53 needs a different KMS key per KSK. Got ${jsonencode([for key, ksk in var.dnssec.key_signing_keys : "${key}=${ksk.signing_key_arn}"])}."
  }

  # X7: key count
  validation {
    condition     = var.dnssec.create ? length(var.dnssec.key_signing_keys) >= 1 && length(var.dnssec.key_signing_keys) <= 2 : length(var.dnssec.key_signing_keys) == 0
    error_message = "dnssec.key_signing_keys must hold 1 or 2 keys when dnssec.create = true (Route 53 allows 2 KSKs per zone) and none when dnssec.create = false. Got create = ${jsonencode(var.dnssec.create)} with ${length(var.dnssec.key_signing_keys)} key(s)."
  }

  # X7: an active key for signing
  validation {
    condition     = !(var.dnssec.create && var.dnssec.signing_status == "SIGNING") || anytrue([for ksk in values(var.dnssec.key_signing_keys) : ksk.status == "ACTIVE"])
    error_message = "dnssec.signing_status = \"SIGNING\" needs at least one key_signing_keys entry with status = \"ACTIVE\". Got statuses ${jsonencode({ for key, ksk in var.dnssec.key_signing_keys : key => ksk.status })}. To disable DNSSEC, set signing_status = \"NOT_SIGNING\" first."
  }

  # X1
  validation {
    condition     = !(var.zone.type == "private" && var.dnssec.create)
    error_message = "dnssec.create = true is set on a private zone. Allowed: DNSSEC signing on public zones only."
  }
}

variable "logging" {
  description = "DNS query logging to a module-created, KMS-encrypted CloudWatch log group /aws/route53/<domain_name> in us-east-1. create = null (default) means on for public zones and off for private zones; true on a private zone is rejected (Route 53 public query logging only). The caller owns the us-east-1 CloudWatch Logs resource policy that lets route53.amazonaws.com write to /aws/route53/*. retention_in_days is one of the CloudWatch Logs values (0 never expires)."
  type = object({
    create            = optional(bool, null)
    retention_in_days = optional(number, 90)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days must be one of 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653. Got ${jsonencode(var.logging.retention_in_days)}."
  }

  # X2
  validation {
    condition     = !(var.zone.type == "private" && var.logging.create == true)
    error_message = "logging.create = true is set on a private zone. Route 53 query logging covers public zones only; use route53/resolver query logging for private zones. Set logging.create = null or false."
  }
}

variable "ha" {
  description = "accelerated_recovery turns on Route 53 accelerated recovery for the public zone's control plane (public zones only). Enabling can take hours, and the zone cannot be deleted while it is on: set it to false and apply before destroying."
  type = object({
    accelerated_recovery = optional(bool, false)
  })
  default  = {}
  nullable = false

  # X3
  validation {
    condition     = !(var.zone.type == "private" && var.ha.accelerated_recovery)
    error_message = "ha.accelerated_recovery = true is set on a private zone. Allowed: accelerated recovery on public zones only."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. Keys: dnssec_internal_failure, dnssec_ksk_needing_action. Alarms exist only when dnssec.create is also true (Route 53 emits no DNSSEC metrics otherwise); alarms.create with DNSSEC off creates nothing. Alarms are created in us-east-1, so sns_topic_arn should be a us-east-1 topic. thresholds override the default (1) per key; each must be at least 1."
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
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN (arn:<partition>:sns:<region>:<account>:<topic>). Got ${jsonencode(var.alarms.sns_topic_arn)}."
  }

  validation {
    condition     = length(setsubtract(var.alarms.disabled, ["dnssec_internal_failure", "dnssec_ksk_needing_action"])) == 0
    error_message = "alarms.disabled has unknown keys: ${join(", ", setsubtract(var.alarms.disabled, ["dnssec_internal_failure", "dnssec_ksk_needing_action"]))}. Allowed: dnssec_internal_failure, dnssec_ksk_needing_action."
  }

  validation {
    condition     = length(setsubtract(keys(var.alarms.thresholds), ["dnssec_internal_failure", "dnssec_ksk_needing_action"])) == 0
    error_message = "alarms.thresholds has unknown keys: ${join(", ", setsubtract(keys(var.alarms.thresholds), ["dnssec_internal_failure", "dnssec_ksk_needing_action"]))}. Allowed: dnssec_internal_failure, dnssec_ksk_needing_action."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : value == null ? false : value >= 1])
    error_message = "alarms.thresholds values must be at least 1 (both alarms fire on a Sum >= threshold; 0 would always be in alarm). Invalid: ${join(", ", [for key, value in var.alarms.thresholds : "${key}=${jsonencode(value)}" if value == null ? true : value < 1])}."
  }
}
