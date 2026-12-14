variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name>."
  type        = string
}

variable "environment" {
  description = "Environment label: dev, staging or prod. No default depends on it."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod."
  }
}

variable "name" {
  description = "Key name. The alias is alias/<application>-<environment>-<name>."
  type        = string

  validation {
    condition = (
      can(regex("^alias/[a-zA-Z0-9/_-]+$", "alias/${var.application}-${var.environment}-${var.name}")) &&
      length("alias/${var.application}-${var.environment}-${var.name}") <= 256 &&
      !startswith("alias/${var.application}-${var.environment}-${var.name}", "alias/aws/")
    )
    error_message = "The alias \"alias/${var.application}-${var.environment}-${var.name}\" must match ^alias/[a-zA-Z0-9/_-]+$, be at most 256 characters including alias/, and must not begin with alias/aws/."
  }
}

variable "tags" {
  description = "Additional tags. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "description" {
  description = "Key description. Defaults to \"KMS key <rendered_name>\". Recorded in CloudTrail: never put secrets here."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) <= 8192
    error_message = "description must be at most 8192 characters."
  }
}

variable "key_usage" {
  description = "Cryptographic operations the key is for. Changing it replaces the key."
  type        = string
  default     = "ENCRYPT_DECRYPT"
  nullable    = false

  validation {
    condition     = contains(["ENCRYPT_DECRYPT", "SIGN_VERIFY", "GENERATE_VERIFY_MAC", "KEY_AGREEMENT"], var.key_usage)
    error_message = "key_usage must be one of: ENCRYPT_DECRYPT, SIGN_VERIFY, GENERATE_VERIFY_MAC, KEY_AGREEMENT."
  }
}

variable "key_spec" {
  description = "Key spec (customer_master_key_spec). Changing it replaces the key. Must form an allowed pair with key_usage (module standard section 3.3), checked at plan."
  type        = string
  default     = "SYMMETRIC_DEFAULT"
  nullable    = false

  validation {
    condition = contains([
      "SYMMETRIC_DEFAULT",
      "RSA_2048",
      "RSA_3072",
      "RSA_4096",
      "HMAC_224",
      "HMAC_256",
      "HMAC_384",
      "HMAC_512",
      "ECC_NIST_P256",
      "ECC_NIST_P384",
      "ECC_NIST_P521",
      "ECC_SECG_P256K1",
      "ML_DSA_44",
      "ML_DSA_65",
      "ML_DSA_87",
      "SM2",
      "ECC_NIST_EDWARDS25519",
    ], var.key_spec)
    error_message = "key_spec must be one of: SYMMETRIC_DEFAULT, RSA_2048, RSA_3072, RSA_4096, HMAC_224, HMAC_256, HMAC_384, HMAC_512, ECC_NIST_P256, ECC_NIST_P384, ECC_NIST_P521, ECC_SECG_P256K1, ML_DSA_44, ML_DSA_65, ML_DSA_87, SM2 (China Regions only), ECC_NIST_EDWARDS25519."
  }

  # Allowed key_usage and key_spec pairs, matching the table in module standard section 3.3. SM2 is
  # China Regions only; no Region check is made. An unknown key_usage passes here and fails on the
  # key_usage validation instead. The map is repeated in error_message; keep both copies equal.
  validation {
    condition = contains(lookup({
      ENCRYPT_DECRYPT     = ["SYMMETRIC_DEFAULT", "RSA_2048", "RSA_3072", "RSA_4096", "SM2"]
      SIGN_VERIFY         = ["RSA_2048", "RSA_3072", "RSA_4096", "ECC_NIST_P256", "ECC_NIST_P384", "ECC_NIST_P521", "ECC_SECG_P256K1", "ECC_NIST_EDWARDS25519", "ML_DSA_44", "ML_DSA_65", "ML_DSA_87", "SM2"]
      GENERATE_VERIFY_MAC = ["HMAC_224", "HMAC_256", "HMAC_384", "HMAC_512"]
      KEY_AGREEMENT       = ["ECC_NIST_P256", "ECC_NIST_P384", "ECC_NIST_P521", "SM2"]
    }, var.key_usage, [var.key_spec]), var.key_spec)
    error_message = "key_spec ${var.key_spec} is not valid for key_usage ${var.key_usage}; allowed: ${join(", ", sort(lookup({
      ENCRYPT_DECRYPT     = ["SYMMETRIC_DEFAULT", "RSA_2048", "RSA_3072", "RSA_4096", "SM2"]
      SIGN_VERIFY         = ["RSA_2048", "RSA_3072", "RSA_4096", "ECC_NIST_P256", "ECC_NIST_P384", "ECC_NIST_P521", "ECC_SECG_P256K1", "ECC_NIST_EDWARDS25519", "ML_DSA_44", "ML_DSA_65", "ML_DSA_87", "SM2"]
      GENERATE_VERIFY_MAC = ["HMAC_224", "HMAC_256", "HMAC_384", "HMAC_512"]
      KEY_AGREEMENT       = ["ECC_NIST_P256", "ECC_NIST_P384", "ECC_NIST_P521", "SM2"]
    }, var.key_usage, [])))}."
  }
}

variable "multi_region" {
  description = "Create a multi-Region primary key. Required for a replica. Changing it replaces the key."
  type        = bool
  default     = false
  nullable    = false
}

variable "rotation" {
  description = "Automatic key rotation. enabled = null turns rotation on for symmetric ENCRYPT_DECRYPT keys and off for every other key."
  type = object({
    enabled        = optional(bool, null)
    period_in_days = optional(number, 365)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.rotation.period_in_days >= 90 && var.rotation.period_in_days <= 2560
    error_message = "rotation.period_in_days must be between 90 and 2560."
  }

  validation {
    condition     = var.rotation.enabled != true || (var.key_spec == "SYMMETRIC_DEFAULT" && var.key_usage == "ENCRYPT_DECRYPT")
    error_message = "rotation.enabled = true requires key_spec = SYMMETRIC_DEFAULT and key_usage = ENCRYPT_DECRYPT."
  }
}

variable "deletion_window_in_days" {
  description = "Days before a destroyed key is deleted, 7 to 30."
  type        = number
  default     = 30
  nullable    = false

  validation {
    condition     = var.deletion_window_in_days >= 7 && var.deletion_window_in_days <= 30
    error_message = "deletion_window_in_days must be between 7 and 30."
  }
}

variable "administrator_arns" {
  description = "IAM role ARNs in this account that administer the key. May be empty: the account root statement always remains."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.administrator_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", arn))])
    error_message = "administrator_arns must be IAM role ARNs. Invalid: ${join(", ", [for arn in var.administrator_arns : arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", arn))])}."
  }
}

variable "key_user_arns" {
  description = "Map of stable label to IAM role ARN in this account. Each role gets the key-user actions for the key type."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.key_user_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", arn))])
    error_message = "key_user_arns values must be IAM role ARNs. Invalid keys: ${join(", ", [for key, arn in var.key_user_arns : key if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", arn))])}."
  }
}

variable "decrypt_only_arns" {
  description = "Map of stable label to IAM role ARN in this account. Each role gets kms:Decrypt only. Only for key_usage = ENCRYPT_DECRYPT."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.decrypt_only_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", arn))])
    error_message = "decrypt_only_arns values must be IAM role ARNs. Invalid keys: ${join(", ", [for key, arn in var.decrypt_only_arns : key if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", arn))])}."
  }

  validation {
    condition     = length(var.decrypt_only_arns) == 0 || var.key_usage == "ENCRYPT_DECRYPT"
    error_message = "decrypt_only_arns requires key_usage = ENCRYPT_DECRYPT."
  }
}

variable "grant_user_arns" {
  description = "Map of stable label to IAM role ARN in this account. Each role may create, list and revoke grants for AWS resources (kms:GrantIsForAWSResource = true). The module creates no grant."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.grant_user_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", arn))])
    error_message = "grant_user_arns values must be IAM role ARNs. Invalid keys: ${join(", ", [for key, arn in var.grant_user_arns : key if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", arn))])}."
  }
}

variable "service_principals" {
  description = "Map of stable label to AWS service principal statement. Actions are exact kms: names; wildcards are rejected. Each entry needs at least one of source_accounts, source_arns or encryption_context. kms:CreateGrant is split into its own statement with kms:GrantIsForAWSResource = true."
  type = map(object({
    service            = string
    actions            = list(string)
    source_accounts    = optional(list(string), [])
    source_arns        = optional(list(string), [])
    encryption_context = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for sp in values(var.service_principals) : can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", sp.service))])
    error_message = "service_principals[*].service must match ^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$. Invalid keys: ${join(", ", [for key, sp in var.service_principals : key if !can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", sp.service))])}."
  }

  # No wildcards: kms:*, kms:Create* and similar would grant root-only or administrator actions,
  # and would hide kms:CreateGrant from the GrantIsForAWSResource split.
  validation {
    condition = alltrue([
      for sp in values(var.service_principals) : length(sp.actions) > 0 && alltrue([
        for action in sp.actions : can(regex("^kms:[A-Za-z0-9]+$", action)) && (lower(action) != "kms:creategrant" || action == "kms:CreateGrant")
      ])
    ])
    error_message = "service_principals[*].actions must hold at least one exact action matching ^kms:[A-Za-z0-9]+$ (no wildcards; CreateGrant spelled kms:CreateGrant). Invalid keys: ${join(", ", [for key, sp in var.service_principals : key if !(length(sp.actions) > 0 && alltrue([for action in sp.actions : can(regex("^kms:[A-Za-z0-9]+$", action)) && (lower(action) != "kms:creategrant" || action == "kms:CreateGrant")]))])}."
  }

  # Administrator and root-only actions are never granted to a service. kms:CreateGrant is allowed and
  # always split into its own statement with kms:GrantIsForAWSResource = true.
  validation {
    condition     = alltrue([for sp in values(var.service_principals) : length(setintersection([for action in sp.actions : lower(action)], ["kms:putkeypolicy", "kms:schedulekeydeletion", "kms:disablekey", "kms:cancelkeydeletion", "kms:replicatekey", "kms:updateprimaryregion"])) == 0])
    error_message = "service_principals[*].actions must not include administrator or root-only actions (kms:PutKeyPolicy, kms:ScheduleKeyDeletion, kms:DisableKey, kms:CancelKeyDeletion, kms:ReplicateKey, kms:UpdatePrimaryRegion). Invalid keys: ${join(", ", [for key, sp in var.service_principals : key if length(setintersection([for action in sp.actions : lower(action)], ["kms:putkeypolicy", "kms:schedulekeydeletion", "kms:disablekey", "kms:cancelkeydeletion", "kms:replicatekey", "kms:updateprimaryregion"])) > 0])}."
  }

  validation {
    condition     = alltrue([for sp in values(var.service_principals) : alltrue([for account in sp.source_accounts : can(regex("^[0-9]{12}$", account))])])
    error_message = "service_principals[*].source_accounts must be 12-digit account IDs. Invalid keys: ${join(", ", [for key, sp in var.service_principals : key if !alltrue([for account in sp.source_accounts : can(regex("^[0-9]{12}$", account))])])}."
  }

  validation {
    condition     = alltrue([for sp in values(var.service_principals) : alltrue([for arn in sp.source_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]*:.+$", arn))])])
    error_message = "service_principals[*].source_arns must be ARNs. Invalid keys: ${join(", ", [for key, sp in var.service_principals : key if !alltrue([for arn in sp.source_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]*:.+$", arn))])])}."
  }

  validation {
    condition     = alltrue([for sp in values(var.service_principals) : length(sp.source_accounts) + length(sp.source_arns) + length(sp.encryption_context) > 0])
    error_message = "Each service_principals entry needs at least one of source_accounts, source_arns or encryption_context. Missing in: ${join(", ", [for key, sp in var.service_principals : key if length(sp.source_accounts) + length(sp.source_arns) + length(sp.encryption_context) == 0])}."
  }

  validation {
    condition     = (var.key_spec == "SYMMETRIC_DEFAULT" && var.key_usage == "ENCRYPT_DECRYPT") || alltrue([for sp in values(var.service_principals) : length(sp.encryption_context) == 0])
    error_message = "service_principals[*].encryption_context requires key_spec = SYMMETRIC_DEFAULT and key_usage = ENCRYPT_DECRYPT. Set in: ${join(", ", [for key, sp in var.service_principals : key if length(sp.encryption_context) > 0])}."
  }
}

variable "replica" {
  description = "Optional multi-Region replica in the Region of the aws.replica provider. create = true requires multi_region = true. service_principals = null reuses the primary's service_principals."
  type = object({
    create                  = optional(bool, false)
    deletion_window_in_days = optional(number, 30)
    description             = optional(string, null)
    service_principals = optional(map(object({
      service            = string
      actions            = list(string)
      source_accounts    = optional(list(string), [])
      source_arns        = optional(list(string), [])
      encryption_context = optional(map(string), {})
    })), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.replica.create || var.multi_region
    error_message = "replica.create = true requires multi_region = true."
  }

  validation {
    condition     = var.replica.deletion_window_in_days >= 7 && var.replica.deletion_window_in_days <= 30
    error_message = "replica.deletion_window_in_days must be between 7 and 30."
  }

  # The replica's Name tag is <rendered_name>-replica; AWS tag values are at most 256 characters.
  validation {
    condition     = !var.replica.create || length("${var.application}-${var.environment}-${var.name}-replica") <= 256
    error_message = "With replica.create = true, \"${var.application}-${var.environment}-${var.name}-replica\" (the replica Name tag) must be at most 256 characters. Shorten name."
  }

  validation {
    condition     = var.replica.description == null ? true : length(var.replica.description) <= 8192
    error_message = "replica.description must be at most 8192 characters."
  }

  # replica.service_principals follows the service_principals rules. A null map is checked as empty.
  validation {
    condition     = alltrue([for sp in values(var.replica.service_principals == null ? {} : var.replica.service_principals) : can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", sp.service))])
    error_message = "replica.service_principals[*].service must match ^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$. Invalid keys: ${join(", ", [for key, sp in(var.replica.service_principals == null ? {} : var.replica.service_principals) : key if !can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", sp.service))])}."
  }

  validation {
    condition = alltrue([
      for sp in values(var.replica.service_principals == null ? {} : var.replica.service_principals) : length(sp.actions) > 0 && alltrue([
        for action in sp.actions : can(regex("^kms:[A-Za-z0-9]+$", action)) && (lower(action) != "kms:creategrant" || action == "kms:CreateGrant")
      ])
    ])
    error_message = "replica.service_principals[*].actions must hold at least one exact action matching ^kms:[A-Za-z0-9]+$ (no wildcards; CreateGrant spelled kms:CreateGrant). Invalid keys: ${join(", ", [for key, sp in(var.replica.service_principals == null ? {} : var.replica.service_principals) : key if !(length(sp.actions) > 0 && alltrue([for action in sp.actions : can(regex("^kms:[A-Za-z0-9]+$", action)) && (lower(action) != "kms:creategrant" || action == "kms:CreateGrant")]))])}."
  }

  # Administrator and root-only actions are never granted to a service. kms:CreateGrant is allowed and
  # always split into its own statement with kms:GrantIsForAWSResource = true.
  validation {
    condition     = alltrue([for sp in values(var.replica.service_principals == null ? {} : var.replica.service_principals) : length(setintersection([for action in sp.actions : lower(action)], ["kms:putkeypolicy", "kms:schedulekeydeletion", "kms:disablekey", "kms:cancelkeydeletion", "kms:replicatekey", "kms:updateprimaryregion"])) == 0])
    error_message = "replica.service_principals[*].actions must not include administrator or root-only actions (kms:PutKeyPolicy, kms:ScheduleKeyDeletion, kms:DisableKey, kms:CancelKeyDeletion, kms:ReplicateKey, kms:UpdatePrimaryRegion). Invalid keys: ${join(", ", [for key, sp in(var.replica.service_principals == null ? {} : var.replica.service_principals) : key if length(setintersection([for action in sp.actions : lower(action)], ["kms:putkeypolicy", "kms:schedulekeydeletion", "kms:disablekey", "kms:cancelkeydeletion", "kms:replicatekey", "kms:updateprimaryregion"])) > 0])}."
  }

  validation {
    condition     = alltrue([for sp in values(var.replica.service_principals == null ? {} : var.replica.service_principals) : alltrue([for account in sp.source_accounts : can(regex("^[0-9]{12}$", account))])])
    error_message = "replica.service_principals[*].source_accounts must be 12-digit account IDs. Invalid keys: ${join(", ", [for key, sp in(var.replica.service_principals == null ? {} : var.replica.service_principals) : key if !alltrue([for account in sp.source_accounts : can(regex("^[0-9]{12}$", account))])])}."
  }

  validation {
    condition     = alltrue([for sp in values(var.replica.service_principals == null ? {} : var.replica.service_principals) : alltrue([for arn in sp.source_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]*:.+$", arn))])])
    error_message = "replica.service_principals[*].source_arns must be ARNs. Invalid keys: ${join(", ", [for key, sp in(var.replica.service_principals == null ? {} : var.replica.service_principals) : key if !alltrue([for arn in sp.source_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]*:.+$", arn))])])}."
  }

  validation {
    condition     = alltrue([for sp in values(var.replica.service_principals == null ? {} : var.replica.service_principals) : length(sp.source_accounts) + length(sp.source_arns) + length(sp.encryption_context) > 0])
    error_message = "Each replica.service_principals entry needs at least one of source_accounts, source_arns or encryption_context. Missing in: ${join(", ", [for key, sp in(var.replica.service_principals == null ? {} : var.replica.service_principals) : key if length(sp.source_accounts) + length(sp.source_arns) + length(sp.encryption_context) == 0])}."
  }

  validation {
    condition     = (var.key_spec == "SYMMETRIC_DEFAULT" && var.key_usage == "ENCRYPT_DECRYPT") || alltrue([for sp in values(var.replica.service_principals == null ? {} : var.replica.service_principals) : length(sp.encryption_context) == 0])
    error_message = "replica.service_principals[*].encryption_context requires key_spec = SYMMETRIC_DEFAULT and key_usage = ENCRYPT_DECRYPT. Set in: ${join(", ", [for key, sp in(var.replica.service_principals == null ? {} : var.replica.service_principals) : key if length(sp.encryption_context) > 0])}."
  }
}
