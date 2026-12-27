variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change renames things, but keeps the detector."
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

variable "create_detector" {
  description = "Turn GuardDuty on. AWS allows one detector for each account and Region. false when it is on already, such as by the administrator of the organization: then give existing_detector_id, or only use malware_scans."
  type        = bool
  default     = true
  nullable    = false
}

variable "existing_detector_id" {
  description = "ID of the detector that exists, with create_detector = false."
  type        = string
  default     = null

  validation {
    condition     = var.existing_detector_id == null ? true : can(regex("^[0-9a-f]{32}$", var.existing_detector_id)) && !var.create_detector
    error_message = "existing_detector_id must have 32 characters from 0-9 and a-f, and needs create_detector = false."
  }

  validation {
    condition     = var.create_detector || var.existing_detector_id != null || var.findings_export == null && length(var.filters) + length(var.trusted_ip_lists) + length(var.threat_ip_lists) + length(var.trusted_entity_lists) + length(var.threat_entity_lists) + length(var.members) == 0 && var.organization == null && var.accept_invitation_from == null
    error_message = "Without a detector only malware_scans, delegated_admin_account_id and alerts work. Set existing_detector_id."
  }
}

variable "enabled" {
  description = "false pauses GuardDuty and keeps the findings."
  type        = bool
  default     = true
  nullable    = false
}

variable "update_minutes" {
  description = "How often a finding that happens again is sent: 15 (default), 60 or 360 minutes. New ones come at once."
  type        = number
  default     = 15
  nullable    = false

  validation {
    condition     = contains([15, 60, 360], var.update_minutes)
    error_message = "update_minutes must be 15, 60 or 360."
  }
}

variable "features" {
  description = "PAID extras, all off: s3_events, eks_audit_logs, ec2_malware (scans disks after a finding), rds_logins with rds_data_risk, lambda_network, and runtime_monitoring, which looks into servers and containers. runtime_agents lets AWS install the agent: ec2, ecs, eks. ai_protection and ai_analyst are not in every Region: null leaves them alone. AWS turns some on in a new account, this module turns them off."
  type = object({
    s3_events          = optional(bool, false)
    eks_audit_logs     = optional(bool, false)
    ec2_malware        = optional(bool, false)
    rds_logins         = optional(bool, false)
    rds_data_risk      = optional(bool, null)
    lambda_network     = optional(bool, false)
    runtime_monitoring = optional(bool, false)
    runtime_agents     = optional(set(string), [])
    ai_protection      = optional(bool, null)
    ai_analyst         = optional(bool, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = try(length(setsubtract(var.features.runtime_agents, ["ec2", "ecs", "eks"])) == 0 && (var.features.runtime_monitoring || length(var.features.runtime_agents) == 0) && (var.features.rds_data_risk != true || var.features.rds_logins), false)
    error_message = "features.runtime_agents must be ec2, ecs or eks and need runtime_monitoring, and rds_data_risk needs rds_logins."
  }
}

variable "findings_export" {
  description = "Store all findings in a bucket, longer than the 90 days of GuardDuty: bucket_name and prefix. Needs kms_key_arn, your key in the Region of the bucket: AWS always encrypts the export."
  type = object({
    bucket_name = string
    kms_key_arn = string
    prefix      = optional(string, null)
  })
  default = null

  validation {
    condition     = try(var.findings_export == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.findings_export.bucket_name)) && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.findings_export.kms_key_arn)), false)
    error_message = "findings_export needs the name of a bucket, and kms_key_arn, the ARN of a KMS key and not an alias."
  }
}

variable "filters" {
  description = "Saved filters of findings, by a name. archive = true hides matching findings, also from alerts. position orders them. criteria: name of a field, such as type or severity, to equals, not_equals, matches, not_matches, greater_than, greater_than_or_equal, less_than or less_than_or_equal."
  type = map(object({
    description = optional(string, null)
    archive     = optional(bool, false)
    position    = optional(number, null)
    criteria = map(object({
      equals                = optional(list(string), null)
      not_equals            = optional(list(string), null)
      matches               = optional(list(string), null)
      not_matches           = optional(list(string), null)
      greater_than          = optional(string, null)
      greater_than_or_equal = optional(string, null)
      less_than             = optional(string, null)
      less_than_or_equal    = optional(string, null)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.filters : key if !can(regex("^[A-Za-z0-9_.-]{1,40}$", key)) || length(value.criteria) == 0]) == 0
    error_message = "filters names must have only letters, digits, _, . and -, at most 40, and need criteria. Invalid keys: ${join(", ", [for key, value in var.filters : key if !can(regex("^[A-Za-z0-9_.-]{1,40}$", key)) || length(value.criteria) == 0])}."
  }
}

variable "trusted_entity_lists" {
  description = "IPv4 addresses, ranges and domain names that never make a finding, by a name: location of the file in S3, format, and bucket_owner, the account of the bucket (this account without it). AWS allows one list with 1,000 entries. Any change makes the list again. Only in the administrator account."
  type = map(object({
    location     = string
    format       = optional(string, "TXT")
    enabled      = optional(bool, true)
    bucket_owner = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.trusted_entity_lists : key if !can(regex("^[A-Za-z0-9_-]+$", key)) || length("${var.application}-${var.environment}-${var.name}-${key}") > 300]) == 0
    error_message = "trusted_entity_lists keys must have only letters, digits, _ and -, and <application>-<environment>-<name>-<key> at most 300 characters. Invalid keys: ${join(", ", [for key, value in var.trusted_entity_lists : key if !can(regex("^[A-Za-z0-9_-]+$", key)) || length("${var.application}-${var.environment}-${var.name}-${key}") > 300])}."
  }

  validation {
    condition     = length([for key, value in var.trusted_entity_lists : key if !can(regex("^s3://[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/.+$", value.location)) || try(length(value.location) > 300, true)]) == 0
    error_message = "trusted_entity_lists[*].location must be s3://<bucket>/<file> with at most 300 characters. Invalid keys: ${join(", ", [for key, value in var.trusted_entity_lists : key if !can(regex("^s3://[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/.+$", value.location)) || try(length(value.location) > 300, true)])}."
  }

  validation {
    condition     = length([for key, value in var.trusted_entity_lists : key if !try(contains(["TXT", "STIX", "OTX_CSV", "ALIEN_VAULT", "PROOF_POINT", "FIRE_EYE"], value.format), false)]) == 0
    error_message = "trusted_entity_lists[*].format must be TXT, STIX, OTX_CSV, ALIEN_VAULT, PROOF_POINT or FIRE_EYE. Invalid keys: ${join(", ", [for key, value in var.trusted_entity_lists : key if !try(contains(["TXT", "STIX", "OTX_CSV", "ALIEN_VAULT", "PROOF_POINT", "FIRE_EYE"], value.format), false)])}."
  }

  validation {
    condition     = length([for key, value in var.trusted_entity_lists : key if !(value.bucket_owner == null ? true : can(regex("^[0-9]{12}$", value.bucket_owner)))]) == 0
    error_message = "trusted_entity_lists[*].bucket_owner must be an account ID with 12 digits. Invalid keys: ${join(", ", [for key, value in var.trusted_entity_lists : key if !(value.bucket_owner == null ? true : can(regex("^[0-9]{12}$", value.bucket_owner)))])}."
  }

  validation {
    condition     = length(var.trusted_entity_lists) <= 1
    error_message = "AWS allows one trusted entity list for each account and Region. Got ${length(var.trusted_entity_lists)}."
  }
}

variable "threat_entity_lists" {
  description = "IPv4 addresses, ranges, domain names and SHA-256 hashes of files that always make a finding, by a name. Fields as in trusted_entity_lists. AWS allows 6 lists with 1,000 entries each. Any change makes the list again. Only in the administrator account."
  type = map(object({
    location     = string
    format       = optional(string, "TXT")
    enabled      = optional(bool, true)
    bucket_owner = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.threat_entity_lists : key if !can(regex("^[A-Za-z0-9_-]+$", key)) || length("${var.application}-${var.environment}-${var.name}-${key}") > 300]) == 0
    error_message = "threat_entity_lists keys must have only letters, digits, _ and -, and <application>-<environment>-<name>-<key> at most 300 characters. Invalid keys: ${join(", ", [for key, value in var.threat_entity_lists : key if !can(regex("^[A-Za-z0-9_-]+$", key)) || length("${var.application}-${var.environment}-${var.name}-${key}") > 300])}."
  }

  validation {
    condition     = length([for key, value in var.threat_entity_lists : key if !can(regex("^s3://[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/.+$", value.location)) || try(length(value.location) > 300, true)]) == 0
    error_message = "threat_entity_lists[*].location must be s3://<bucket>/<file> with at most 300 characters. Invalid keys: ${join(", ", [for key, value in var.threat_entity_lists : key if !can(regex("^s3://[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/.+$", value.location)) || try(length(value.location) > 300, true)])}."
  }

  validation {
    condition     = length([for key, value in var.threat_entity_lists : key if !try(contains(["TXT", "STIX", "OTX_CSV", "ALIEN_VAULT", "PROOF_POINT", "FIRE_EYE"], value.format), false)]) == 0
    error_message = "threat_entity_lists[*].format must be TXT, STIX, OTX_CSV, ALIEN_VAULT, PROOF_POINT or FIRE_EYE. Invalid keys: ${join(", ", [for key, value in var.threat_entity_lists : key if !try(contains(["TXT", "STIX", "OTX_CSV", "ALIEN_VAULT", "PROOF_POINT", "FIRE_EYE"], value.format), false)])}."
  }

  validation {
    condition     = length([for key, value in var.threat_entity_lists : key if !(value.bucket_owner == null ? true : can(regex("^[0-9]{12}$", value.bucket_owner)))]) == 0
    error_message = "threat_entity_lists[*].bucket_owner must be an account ID with 12 digits. Invalid keys: ${join(", ", [for key, value in var.threat_entity_lists : key if !(value.bucket_owner == null ? true : can(regex("^[0-9]{12}$", value.bucket_owner)))])}."
  }

  validation {
    condition     = length(var.threat_entity_lists) <= 6
    error_message = "AWS allows 6 threat entity lists for each account and Region. Got ${length(var.threat_entity_lists)}."
  }
}

variable "trusted_ip_lists" {
  description = "More than 1,000 of your own IP addresses that never make a finding, by a name: location of the file in S3, and format. AWS allows one list with 2,000 entries. For fewer use trusted_entity_lists. Only in the administrator account."
  type = map(object({
    location = string
    format   = optional(string, "TXT")
    enabled  = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.trusted_ip_lists : key if !can(regex("^(s3://|https://s3)", value.location)) || !contains(["TXT", "STIX", "OTX_CSV", "ALIEN_VAULT", "PROOF_POINT", "FIRE_EYE"], value.format)]) == 0
    error_message = "trusted_ip_lists[*].location must be a file in S3, such as s3://bucket/list.txt, and format TXT, STIX, OTX_CSV, ALIEN_VAULT, PROOF_POINT or FIRE_EYE. Invalid keys: ${join(", ", [for key, value in var.trusted_ip_lists : key if !can(regex("^(s3://|https://s3)", value.location)) || !contains(["TXT", "STIX", "OTX_CSV", "ALIEN_VAULT", "PROOF_POINT", "FIRE_EYE"], value.format)])}."
  }

  validation {
    condition     = length(var.trusted_ip_lists) <= 1
    error_message = "AWS allows one trusted IP list for each account and Region."
  }
}

variable "threat_ip_lists" {
  description = "More than 1,000 IP addresses that always make a finding, by a name, at most 6 lists with 250,000 entries each. For fewer use threat_entity_lists. Only in the administrator account."
  type = map(object({
    location = string
    format   = optional(string, "TXT")
    enabled  = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.threat_ip_lists : key if !can(regex("^(s3://|https://s3)", value.location)) || !contains(["TXT", "STIX", "OTX_CSV", "ALIEN_VAULT", "PROOF_POINT", "FIRE_EYE"], value.format)]) == 0
    error_message = "threat_ip_lists[*].location must be a file in S3, such as s3://bucket/list.txt, and format TXT, STIX, OTX_CSV, ALIEN_VAULT, PROOF_POINT or FIRE_EYE. Invalid keys: ${join(", ", [for key, value in var.threat_ip_lists : key if !can(regex("^(s3://|https://s3)", value.location)) || !contains(["TXT", "STIX", "OTX_CSV", "ALIEN_VAULT", "PROOF_POINT", "FIRE_EYE"], value.format)])}."
  }

  validation {
    condition     = length(var.threat_ip_lists) <= 6
    error_message = "AWS allows 6 threat IP lists for each account and Region."
  }
}

variable "malware_scans" {
  description = "Scan every new file of a bucket, by a label. PAID by size. Works also without a detector. bucket_name, prefixes (all without it), tag_files, which puts the result on the file (default), kms_key_arn of the bucket, and role as { arn }. A bucket with notifications or alerts in storage/s3/standard needs notifications = { eventbridge = true } there, or the scan stops at its next apply."
  type = map(object({
    bucket_name = string
    prefixes    = optional(list(string), [])
    tag_files   = optional(bool, true)
    kms_key_arn = optional(string, null)
    role        = optional(object({ arn = string }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.malware_scans : key if !can(regex("^[a-z][a-z0-9-]{0,30}$", key)) || !can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", value.bucket_name)) || length(value.prefixes) > 5]) == 0
    error_message = "malware_scans keys must have only lowercase letters, digits and -, at most 31. They need a bucket_name, and at most 5 prefixes. Invalid keys: ${join(", ", [for key, value in var.malware_scans : key if !can(regex("^[a-z][a-z0-9-]{0,30}$", key)) || !can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", value.bucket_name)) || length(value.prefixes) > 5])}."
  }

  validation {
    condition     = length([for key, value in var.malware_scans : key if !try(value.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", value.kms_key_arn)), false) || !try(value.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", value.role.arn)), false)]) == 0
    error_message = "malware_scans[*].kms_key_arn must be the ARN of a KMS key, and role.arn the ARN of a role. Invalid keys: ${join(", ", [for key, value in var.malware_scans : key if !try(value.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", value.kms_key_arn)), false) || !try(value.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", value.role.arn)), false)])}."
  }
}

variable "delegated_admin_account_id" {
  description = "Account that manages GuardDuty for the organization. Only in the management account, once for each Region."
  type        = string
  default     = null

  validation {
    condition     = var.delegated_admin_account_id == null ? true : can(regex("^[0-9]{12}$", var.delegated_admin_account_id))
    error_message = "delegated_admin_account_id must have 12 digits."
  }
}

variable "organization" {
  description = "GuardDuty for all accounts of the organization. Only in the account of delegated_admin_account_id. auto_enable: ALL (default), NEW only for new accounts, or NONE. features are the PAID extras for the same accounts."
  type = object({
    auto_enable = optional(string, "ALL")
    features = optional(object({
      s3_events          = optional(bool, false)
      eks_audit_logs     = optional(bool, false)
      ec2_malware        = optional(bool, false)
      rds_logins         = optional(bool, false)
      rds_data_risk      = optional(bool, null)
      lambda_network     = optional(bool, false)
      runtime_monitoring = optional(bool, false)
      runtime_agents     = optional(set(string), [])
      ai_protection      = optional(bool, null)
      ai_analyst         = optional(bool, null)
    }), {})
  })
  default = null

  validation {
    condition     = try(var.organization == null ? true : contains(["ALL", "NEW", "NONE"], var.organization.auto_enable), false)
    error_message = "organization.auto_enable must be ALL, NEW or NONE."
  }

  validation {
    condition     = try(var.organization == null ? true : length(setsubtract(var.organization.features.runtime_agents, ["ec2", "ecs", "eks"])) == 0 && (var.organization.features.runtime_monitoring || length(var.organization.features.runtime_agents) == 0) && (var.organization.features.rds_data_risk != true || var.organization.features.rds_logins), false)
    error_message = "organization.features.runtime_agents must be ec2, ecs or eks and need runtime_monitoring, and rds_data_risk needs rds_logins."
  }
}

variable "members" {
  description = "Accounts that this one manages, by a label: account_id and email of its root user. invite = true asks an account that is not in the organization. features sets the PAID extras for one account."
  type = map(object({
    account_id = string
    email      = string
    invite     = optional(bool, false)
    message    = optional(string, null)
    features = optional(object({
      s3_events          = optional(bool, false)
      eks_audit_logs     = optional(bool, false)
      ec2_malware        = optional(bool, false)
      rds_logins         = optional(bool, false)
      rds_data_risk      = optional(bool, null)
      lambda_network     = optional(bool, false)
      runtime_monitoring = optional(bool, false)
      runtime_agents     = optional(set(string), [])
      ai_protection      = optional(bool, null)
      ai_analyst         = optional(bool, null)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.members : key if !can(regex("^[0-9]{12}$", value.account_id)) || !can(regex("^[^@ ]+@[^@ ]+$", value.email))]) == 0
    error_message = "members need account_id with 12 digits and email. Invalid keys: ${join(", ", [for key, value in var.members : key if !can(regex("^[0-9]{12}$", value.account_id)) || !can(regex("^[^@ ]+@[^@ ]+$", value.email))])}."
  }

  validation {
    condition     = length([for key, value in var.members : key if !try(value.features == null ? true : length(setsubtract(value.features.runtime_agents, ["ecs", "eks"])) == 0 && (value.features.runtime_monitoring || length(value.features.runtime_agents) == 0) && value.features.ai_protection == null && value.features.ai_analyst == null, false)]) == 0
    error_message = "members[*].features: AWS takes no ai_protection, no ai_analyst and no ec2 agent for a single member. runtime_agents need runtime_monitoring. Invalid keys: ${join(", ", [for key, value in var.members : key if !try(value.features == null ? true : length(setsubtract(value.features.runtime_agents, ["ecs", "eks"])) == 0 && (value.features.runtime_monitoring || length(value.features.runtime_agents) == 0) && value.features.ai_protection == null && value.features.ai_analyst == null, false)])}."
  }
}

variable "accept_invitation_from" {
  description = "ID of an account outside the organization that may manage GuardDuty here."
  type        = string
  default     = null

  validation {
    condition     = var.accept_invitation_from == null ? true : can(regex("^[0-9]{12}$", var.accept_invitation_from))
    error_message = "accept_invitation_from must have 12 digits."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of a policy that limits the roles of the module. Null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy."
  }
}

variable "alerts" {
  description = "Messages to an SNS topic, by a label, off by default. events: critical and high (default), medium and low findings, infected_file from malware_scans (default), and scan_stopped, when AWS cannot scan a bucket any more (default). enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["critical", "high", "infected_file", "scan_stopped"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-guardduty-${key}") > 64]) == 0
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-guardduty-<key> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-guardduty-${key}") > 64])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))]) == 0
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["critical", "high", "medium", "low", "infected_file", "scan_stopped"])) > 0]) == 0
    error_message = "alerts[*].events must be critical, high, medium, low, infected_file or scan_stopped. Invalid keys: ${join(", ", [for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["critical", "high", "medium", "low", "infected_file", "scan_stopped"])) > 0])}."
  }
}
