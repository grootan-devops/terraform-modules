variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name>. Changing it replaces the default alias, not the key."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9/_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: letters, digits, /, _ and -, at least one character."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. Changing it replaces the default alias, not the key."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Key name. The default alias is alias/<application>-<environment>-<name>. Changing it replaces the default alias, not the key."
  type        = string
  nullable    = false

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

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws:, which AWS reserves."
  }
}

variable "description" {
  description = "Key description. Defaults to \"KMS key <rendered_name>\". Recorded in CloudTrail: never put secrets here."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) <= 8192
    error_message = "description has ${try(length(var.description), 0)} characters. Allowed: at most 8192."
  }
}

variable "key_usage" {
  description = "Cryptographic operations the key is for. Changing it replaces the key."
  type        = string
  default     = "ENCRYPT_DECRYPT"
  nullable    = false

  validation {
    condition     = contains(["ENCRYPT_DECRYPT", "SIGN_VERIFY", "GENERATE_VERIFY_MAC", "KEY_AGREEMENT"], var.key_usage)
    error_message = "key_usage is \"${var.key_usage}\". Allowed: ENCRYPT_DECRYPT, SIGN_VERIFY, GENERATE_VERIFY_MAC, KEY_AGREEMENT."
  }
}

variable "key_spec" {
  description = "Key spec (customer_master_key_spec). Changing it replaces the key. Must form an allowed pair with key_usage (see the README), checked at plan."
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
    error_message = "key_spec is \"${var.key_spec}\". Allowed: SYMMETRIC_DEFAULT, RSA_2048, RSA_3072, RSA_4096, HMAC_224, HMAC_256, HMAC_384, HMAC_512, ECC_NIST_P256, ECC_NIST_P384, ECC_NIST_P521, ECC_SECG_P256K1, ML_DSA_44, ML_DSA_65, ML_DSA_87, SM2 (China Regions only), ECC_NIST_EDWARDS25519."
  }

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
  description = "Create a multi-Region primary key. Required for replicas and not possible with custom_key_store_id. Changing it replaces the key."
  type        = bool
  default     = false
  nullable    = false
}

variable "rotation" {
  description = "Automatic key rotation. enabled = null turns rotation on for symmetric ENCRYPT_DECRYPT keys in the KMS key store and off for every other key."
  type = object({
    enabled        = optional(bool, null)
    period_in_days = optional(number, 365)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.rotation.period_in_days >= 90 && var.rotation.period_in_days <= 2560
    error_message = "rotation.period_in_days is ${var.rotation.period_in_days}. Allowed: 90 to 2560."
  }

  validation {
    condition     = var.rotation.enabled != true || (var.key_spec == "SYMMETRIC_DEFAULT" && var.key_usage == "ENCRYPT_DECRYPT")
    error_message = "rotation.enabled = true requires key_spec = SYMMETRIC_DEFAULT and key_usage = ENCRYPT_DECRYPT."
  }

  validation {
    condition     = var.rotation.enabled != true || var.custom_key_store_id == null
    error_message = "rotation.enabled = true is not supported for a key in a custom key store. Leave rotation.enabled unset."
  }
}

variable "deletion_window_in_days" {
  description = "Days before a destroyed key is deleted, 7 to 30."
  type        = number
  default     = 30
  nullable    = false

  validation {
    condition     = var.deletion_window_in_days >= 7 && var.deletion_window_in_days <= 30
    error_message = "deletion_window_in_days is ${var.deletion_window_in_days}. Allowed: 7 to 30."
  }
}

variable "enabled" {
  description = "Whether the key can be used (is_enabled). false blocks every cryptographic operation on the primary key and is reversible. Replicas have their own enabled."
  type        = bool
  default     = true
  nullable    = false
}

variable "custom_key_store_id" {
  description = "ID of an existing custom key store (CloudHSM or external) that holds the key material. Null uses the KMS key store. Needs a symmetric, single-Region key. Changing it replaces the key."
  type        = string
  default     = null

  validation {
    condition     = var.custom_key_store_id == null ? true : can(regex("^cks-[0-9a-zA-Z]{1,60}$", var.custom_key_store_id))
    error_message = "custom_key_store_id is \"${coalesce(var.custom_key_store_id, "null")}\". Allowed: an ID such as cks-1234567890abcdef0."
  }

  validation {
    condition     = var.custom_key_store_id == null || (var.key_spec == "SYMMETRIC_DEFAULT" && var.key_usage == "ENCRYPT_DECRYPT")
    error_message = "custom_key_store_id requires key_spec = SYMMETRIC_DEFAULT and key_usage = ENCRYPT_DECRYPT."
  }

  validation {
    condition     = var.custom_key_store_id == null || !var.multi_region
    error_message = "custom_key_store_id requires multi_region = false."
  }
}

variable "xks_key_id" {
  description = "ID of the external key in an external key store. Needs custom_key_store_id. Changing it replaces the key."
  type        = string
  default     = null

  validation {
    condition     = var.xks_key_id == null ? true : can(regex("^[a-zA-Z0-9_.-]{1,128}$", var.xks_key_id))
    error_message = "xks_key_id must be 1 to 128 characters matching ^[a-zA-Z0-9_.-]+$."
  }

  validation {
    condition     = var.xks_key_id == null || var.custom_key_store_id != null
    error_message = "xks_key_id requires custom_key_store_id."
  }
}

variable "bypass_policy_lockout_safety_check" {
  description = "Skip the KMS check that the caller can still change the key policy. Keep false: true can make the key unmanageable, and only AWS Support can recover it."
  type        = bool
  default     = false
  nullable    = false
}

variable "create_timeout" {
  description = "How long Terraform waits for the key to be created, for example 5m."
  type        = string
  default     = "2m"
  nullable    = false

  validation {
    condition     = can(regex("^([0-9]+(s|m|h))+$", var.create_timeout))
    error_message = "create_timeout is \"${var.create_timeout}\". Allowed: a duration such as 90s, 5m or 1h."
  }
}

variable "alias" {
  description = "Alias override, written without the alias/ prefix. Leave empty for alias/<application>-<environment>-<name>. name sets a fixed alias; name_prefix lets the provider add a unique suffix. Set at most one. Changing it replaces the alias, not the key."
  type = object({
    name        = optional(string, null)
    name_prefix = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alias.name == null || var.alias.name_prefix == null
    error_message = "Set at most one of alias.name and alias.name_prefix."
  }

  validation {
    condition = alltrue([
      for value in [var.alias.name, var.alias.name_prefix] : value == null ? true : (
        can(regex("^[a-zA-Z0-9/_-]+$", value)) && !startswith(value, "alias/") && !startswith(value, "aws/")
      )
    ])
    error_message = "alias.name and alias.name_prefix must match ^[a-zA-Z0-9/_-]+$ and must not begin with alias/ (the module adds it) or aws/ (reserved by AWS)."
  }

  validation {
    condition = (
      (var.alias.name == null ? true : length(var.alias.name) <= 250) &&
      (var.alias.name_prefix == null ? true : length(var.alias.name_prefix) <= 224)
    )
    error_message = "alias.name must be at most 250 characters and alias.name_prefix at most 224."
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
  description = "Map of stable label to IAM role ARN in this account. Each role may create, list and revoke grants for AWS resources (kms:GrantIsForAWSResource = true). To create a grant, use grants."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.grant_user_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", arn))])
    error_message = "grant_user_arns values must be IAM role ARNs. Invalid keys: ${join(", ", [for key, arn in var.grant_user_arns : key if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/([!-~]+/)?[A-Za-z0-9+=,.@_-]{1,64}$", arn))])}."
  }
}

variable "service_principals" {
  description = "Map of stable label to AWS service principal statement. Actions are exact kms: names; wildcards are rejected. Each entry needs at least one of source_accounts, source_arns or encryption_context. kms:CreateGrant is split into its own statement with kms:GrantIsForAWSResource = true. grant_operations limits it to these operations in place of that condition, as AWS documents for Fargate."
  type = map(object({
    service            = string
    actions            = list(string)
    source_accounts    = optional(list(string), [])
    source_arns        = optional(list(string), [])
    encryption_context = optional(map(string), {})
    grant_operations   = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for sp in values(var.service_principals) : can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", sp.service))])
    error_message = "service_principals[*].service must match ^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$. Invalid keys: ${join(", ", [for key, sp in var.service_principals : key if !can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", sp.service))])}."
  }

  validation {
    condition = alltrue([
      for sp in values(var.service_principals) : length(sp.actions) > 0 && alltrue([
        for action in sp.actions : can(regex("^kms:[A-Za-z0-9]+$", action)) && (lower(action) != "kms:creategrant" || action == "kms:CreateGrant")
      ])
    ])
    error_message = "service_principals[*].actions must hold at least one exact action matching ^kms:[A-Za-z0-9]+$ (no wildcards; CreateGrant spelled kms:CreateGrant). Invalid keys: ${join(", ", [for key, sp in var.service_principals : key if !(length(sp.actions) > 0 && alltrue([for action in sp.actions : can(regex("^kms:[A-Za-z0-9]+$", action)) && (lower(action) != "kms:creategrant" || action == "kms:CreateGrant")]))])}."
  }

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

  validation {
    condition     = alltrue([for sp in values(var.service_principals) : length(sp.grant_operations) == 0 || contains(sp.actions, "kms:CreateGrant") && length(setsubtract(sp.grant_operations, ["Decrypt", "DescribeKey", "Encrypt", "GenerateDataKey", "GenerateDataKeyWithoutPlaintext", "ReEncryptFrom", "ReEncryptTo", "RetireGrant"])) == 0])
    error_message = "service_principals[*].grant_operations needs kms:CreateGrant in actions, and only Decrypt, DescribeKey, Encrypt, GenerateDataKey, GenerateDataKeyWithoutPlaintext, ReEncryptFrom, ReEncryptTo and RetireGrant. Invalid keys: ${join(", ", [for key, sp in var.service_principals : key if !(length(sp.grant_operations) == 0 || contains(sp.actions, "kms:CreateGrant") && length(setsubtract(sp.grant_operations, ["Decrypt", "DescribeKey", "Encrypt", "GenerateDataKey", "GenerateDataKeyWithoutPlaintext", "ReEncryptFrom", "ReEncryptTo", "RetireGrant"])) == 0)])}."
  }
}

variable "aws_services" {
  description = "Map of stable label to AWS services that may use the key, rendered with Sid AwsService-<label>. A service is a short name such as sns, which gets .amazonaws.com, or a full principal. logs becomes the principal of the Region of each key. The default actions are those for encrypting and decrypting. Wildcards are allowed in actions and resources, and conditions are optional: without one, the entry does not limit the account. include_replicas = false keeps the entry off replica keys."
  type = map(object({
    services  = list(string)
    actions   = optional(list(string), ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey*", "kms:ReEncrypt*"])
    resources = optional(list(string), ["*"])
    conditions = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
    include_replicas = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.aws_services) : can(regex("^[a-zA-Z0-9_-]+$", key))])
    error_message = "aws_services keys must match ^[a-zA-Z0-9_-]+$. Got: ${join(", ", keys(var.aws_services))}."
  }

  validation {
    condition     = alltrue([for entry in values(var.aws_services) : length(entry.services) > 0 && alltrue([for service in entry.services : can(regex("^([a-z0-9-]+\\.)+amazonaws\\.com(\\.cn)?$", service)) || can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*$", service)) && !can(regex("amazonaws|\\.(com|cn|aws)$", service))])])
    error_message = "aws_services[*].services must hold at least one short name such as sns or delivery.logs, or a full principal such as sns.amazonaws.com, in lower case. AWS accepts no * here. Invalid keys: ${join(", ", [for key, entry in var.aws_services : key if !(length(entry.services) > 0 && alltrue([for service in entry.services : can(regex("^([a-z0-9-]+\\.)+amazonaws\\.com(\\.cn)?$", service)) || can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*$", service)) && !can(regex("amazonaws|\\.(com|cn|aws)$", service))]))])}."
  }

  validation {
    condition     = alltrue([for entry in values(var.aws_services) : length(entry.actions) > 0 && alltrue([for action in entry.actions : can(regex("^(\\*|kms:[A-Za-z0-9*?]+)$", action))])])
    error_message = "aws_services[*].actions must hold at least one action: kms:<name>, with * where you want it, or * alone. Invalid keys: ${join(", ", [for key, entry in var.aws_services : key if !(length(entry.actions) > 0 && alltrue([for action in entry.actions : can(regex("^(\\*|kms:[A-Za-z0-9*?]+)$", action))]))])}."
  }

  validation {
    condition     = alltrue([for entry in values(var.aws_services) : length(entry.resources) > 0 && alltrue([for resource in entry.resources : can(regex("^(\\*|arn:[a-z*-]+:kms:[a-z0-9*?-]*:[0-9*?]*:.+)$", resource))])])
    error_message = "aws_services[*].resources must hold at least one * or KMS ARN, which may have a *. Invalid keys: ${join(", ", [for key, entry in var.aws_services : key if !(length(entry.resources) > 0 && alltrue([for resource in entry.resources : can(regex("^(\\*|arn:[a-z*-]+:kms:[a-z0-9*?-]*:[0-9*?]*:.+)$", resource))]))])}."
  }

  validation {
    condition     = alltrue([for entry in values(var.aws_services) : alltrue([for condition in entry.conditions : can(regex("^((ForAllValues|ForAnyValue):)?[A-Za-z]+$", condition.test)) && can(regex("^[A-Za-z0-9-]+:.+$", condition.variable)) && length(condition.values) > 0]) && length(distinct([for condition in entry.conditions : "${condition.test} ${lower(condition.variable)}"])) == length(entry.conditions)])
    error_message = "aws_services[*].conditions need a test such as StringEquals, a variable such as aws:SourceAccount and at least one value, and each test and variable pair may appear once. Invalid keys: ${join(", ", [for key, entry in var.aws_services : key if !(alltrue([for condition in entry.conditions : can(regex("^((ForAllValues|ForAnyValue):)?[A-Za-z]+$", condition.test)) && can(regex("^[A-Za-z0-9-]+:.+$", condition.variable)) && length(condition.values) > 0]) && length(distinct([for condition in entry.conditions : "${condition.test} ${lower(condition.variable)}"])) == length(entry.conditions))])}."
  }
}

variable "key_policy_statements" {
  description = "Map of stable label to an extra key policy statement, rendered with Sid Custom-<label>. For what the other principal inputs cannot express: other accounts, IAM users, custom actions, custom conditions, Deny. principals maps AWS or Service to a list. Resource is always this key. include_replicas = false keeps the statement off replica keys."
  type = map(object({
    effect     = optional(string, "Allow")
    principals = map(list(string))
    actions    = list(string)
    conditions = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
    include_replicas = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.key_policy_statements) : can(regex("^[a-zA-Z0-9_-]+$", key))])
    error_message = "key_policy_statements keys must match ^[a-zA-Z0-9_-]+$."
  }

  validation {
    condition     = alltrue([for statement in values(var.key_policy_statements) : contains(["Allow", "Deny"], statement.effect)])
    error_message = "key_policy_statements[*].effect must be Allow or Deny. Invalid keys: ${join(", ", [for key, statement in var.key_policy_statements : key if !(contains(["Allow", "Deny"], statement.effect))])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.key_policy_statements) : length(statement.principals) > 0 && alltrue([for type, ids in statement.principals : contains(["AWS", "Service"], type) && length(ids) > 0])])
    error_message = "key_policy_statements[*].principals must map AWS or Service to at least one principal. Invalid keys: ${join(", ", [for key, statement in var.key_policy_statements : key if !(length(statement.principals) > 0 && alltrue([for type, ids in statement.principals : contains(["AWS", "Service"], type) && length(ids) > 0]))])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.key_policy_statements) : alltrue([for id in lookup(statement.principals, "AWS", []) : can(regex("^(\\*|[0-9]{12}|arn:aws[a-z-]*:(iam|sts)::[0-9]{12}:(root|(role|user|assumed-role|federated-user)/[!-)+-~]+))$", id))])])
    error_message = "key_policy_statements[*].principals.AWS values must be *, a 12-digit account ID, or an IAM or STS principal ARN without wildcards. Invalid keys: ${join(", ", [for key, statement in var.key_policy_statements : key if !(alltrue([for id in lookup(statement.principals, "AWS", []) : can(regex("^(\\*|[0-9]{12}|arn:aws[a-z-]*:(iam|sts)::[0-9]{12}:(root|(role|user|assumed-role|federated-user)/[!-)+-~]+))$", id))]))])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.key_policy_statements) : alltrue([for id in lookup(statement.principals, "Service", []) : can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", id))])])
    error_message = "key_policy_statements[*].principals.Service values must match ^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$. Invalid keys: ${join(", ", [for key, statement in var.key_policy_statements : key if !(alltrue([for id in lookup(statement.principals, "Service", []) : can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", id))]))])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.key_policy_statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex(statement.effect == "Deny" ? "^kms:[A-Za-z0-9*]+$" : "^kms:[A-Za-z0-9]+$", action))])])
    error_message = "key_policy_statements[*].actions must hold at least one kms: action. Allow needs exact names; only Deny accepts wildcards. Invalid keys: ${join(", ", [for key, statement in var.key_policy_statements : key if !(length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex(statement.effect == "Deny" ? "^kms:[A-Za-z0-9*]+$" : "^kms:[A-Za-z0-9]+$", action))]))])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.key_policy_statements) : alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : "${condition.test} ${lower(condition.variable)}"])) == length(statement.conditions)])
    error_message = "key_policy_statements[*].conditions need at least one value each, and each test and variable pair may appear once. Invalid keys: ${join(", ", [for key, statement in var.key_policy_statements : key if !(alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : "${condition.test} ${lower(condition.variable)}"])) == length(statement.conditions))])}."
  }

  validation {
    condition = alltrue([for statement in values(var.key_policy_statements) : statement.effect == "Deny" || !contains(lookup(statement.principals, "AWS", []), "*") || anytrue([
      for condition in statement.conditions :
      (condition.test == "StringEquals" && contains(["kms:calleraccount", "aws:principalaccount", "aws:principalorgid"], lower(condition.variable))) ||
      (contains(["ForAnyValue:StringEquals", "ForAnyValue:StringLike"], condition.test) && lower(condition.variable) == "aws:principalorgpaths" && alltrue([for value in condition.values : startswith(value, "o-") && !startswith(value, "o-*")]))
    ])])
    error_message = "An Allow for the * principal needs StringEquals on kms:CallerAccount, aws:PrincipalAccount or aws:PrincipalOrgID, or ForAnyValue:StringLike on aws:PrincipalOrgPaths. Invalid keys: ${join(", ", [for key, statement in var.key_policy_statements : key if !(statement.effect == "Deny" || !contains(lookup(statement.principals, "AWS", []), "*") || anytrue([
      for condition in statement.conditions :
      (condition.test == "StringEquals" && contains(["kms:calleraccount", "aws:principalaccount", "aws:principalorgid"], lower(condition.variable))) ||
      (contains(["ForAnyValue:StringEquals", "ForAnyValue:StringLike"], condition.test) && lower(condition.variable) == "aws:principalorgpaths" && alltrue([for value in condition.values : startswith(value, "o-") && !startswith(value, "o-*")]))
    ]))])}."
  }

  validation {
    condition = alltrue([for statement in values(var.key_policy_statements) : statement.effect == "Deny" || !contains(keys(statement.principals), "Service") || anytrue([
      for condition in statement.conditions :
      !can(regex("(?i)(Not|Null|IfExists)", condition.test)) &&
      (can(regex("^(aws:source(account|arn|orgid|orgpaths)|kms:encryptioncontext:.+)$", lower(condition.variable))) || condition.test == "Bool" && lower(condition.variable) == "aws:principalisawsservice" && join(",", condition.values) == "true") &&
      alltrue([for value in condition.values : value != "*"])
    ])])
    error_message = "An Allow for a Service principal needs a condition on aws:SourceAccount, aws:SourceArn, aws:SourceOrgID, aws:SourceOrgPaths or kms:EncryptionContext:<key>. For a service that sends none of them, such as the mail archive of SES, use Bool on aws:PrincipalIsAWSService with true: it does not limit the account. Invalid keys: ${join(", ", [for key, statement in var.key_policy_statements : key if !(statement.effect == "Deny" || !contains(keys(statement.principals), "Service") || anytrue([
      for condition in statement.conditions :
      !can(regex("(?i)(Not|Null|IfExists)", condition.test)) &&
      (can(regex("^(aws:source(account|arn|orgid|orgpaths)|kms:encryptioncontext:.+)$", lower(condition.variable))) || condition.test == "Bool" && lower(condition.variable) == "aws:principalisawsservice" && join(",", condition.values) == "true") &&
      alltrue([for value in condition.values : value != "*"])
    ]))])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.key_policy_statements) : statement.effect == "Deny" || !contains(keys(statement.principals), "Service") || length(setintersection([for action in statement.actions : lower(action)], ["kms:putkeypolicy", "kms:schedulekeydeletion", "kms:disablekey", "kms:cancelkeydeletion", "kms:replicatekey", "kms:updateprimaryregion", "kms:creategrant"])) == 0])
    error_message = "An Allow for a Service principal must not include administrator actions, and kms:CreateGrant for a service belongs in service_principals, which adds kms:GrantIsForAWSResource. Invalid keys: ${join(", ", [for key, statement in var.key_policy_statements : key if !(statement.effect == "Deny" || !contains(keys(statement.principals), "Service") || length(setintersection([for action in statement.actions : lower(action)], ["kms:putkeypolicy", "kms:schedulekeydeletion", "kms:disablekey", "kms:cancelkeydeletion", "kms:replicatekey", "kms:updateprimaryregion", "kms:creategrant"])) == 0)])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.key_policy_statements) : (var.key_spec == "SYMMETRIC_DEFAULT" && var.key_usage == "ENCRYPT_DECRYPT") || !anytrue([for condition in statement.conditions : startswith(lower(condition.variable), "kms:encryptioncontext")])])
    error_message = "key_policy_statements[*].conditions on kms:EncryptionContext need key_spec = SYMMETRIC_DEFAULT and key_usage = ENCRYPT_DECRYPT. Invalid keys: ${join(", ", [for key, statement in var.key_policy_statements : key if !((var.key_spec == "SYMMETRIC_DEFAULT" && var.key_usage == "ENCRYPT_DECRYPT") || !anytrue([for condition in statement.conditions : startswith(lower(condition.variable), "kms:encryptioncontext")]))])}."
  }
}

variable "grants" {
  description = "Map of grant name to grant. The key ID comes from the module. Give the fewest operations that work, and constraints where the caller sends an encryption context. replica names a var.replicas key to put the grant on that replica instead of the primary key. retire_on_delete = false revokes the grant on destroy. Any change replaces the grant."
  type = map(object({
    grantee_principal = string
    operations        = set(string)
    constraints = optional(object({
      encryption_context_equals = optional(map(string), null)
      encryption_context_subset = optional(map(string), null)
    }), null)
    retiring_principal    = optional(string, null)
    retire_on_delete      = optional(bool, false)
    grant_creation_tokens = optional(set(string), null)
    replica               = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.grants) : can(regex("^[a-zA-Z0-9:/_-]{1,256}$", name))])
    error_message = "grants keys are grant names: 1 to 256 characters matching ^[a-zA-Z0-9:/_-]+$."
  }

  validation {
    condition     = alltrue([for grant in values(var.grants) : can(regex("^arn:aws[a-z-]*:(iam|sts)::[0-9]{12}:(role|user|assumed-role|federated-user)/[!-)+-~]+$", grant.grantee_principal))])
    error_message = "grants[*].grantee_principal must be the ARN of a role, user, assumed role or federated user. An account root or a wildcard is not accepted. Invalid keys: ${join(", ", [for key, grant in var.grants : key if !(can(regex("^arn:aws[a-z-]*:(iam|sts)::[0-9]{12}:(role|user|assumed-role|federated-user)/[!-)+-~]+$", grant.grantee_principal)))])}."
  }

  validation {
    condition     = alltrue([for grant in values(var.grants) : grant.retiring_principal == null ? true : can(regex("^arn:aws[a-z-]*:(iam|sts)::[0-9]{12}:(role|user|assumed-role|federated-user)/[!-)+-~]+$", grant.retiring_principal))])
    error_message = "grants[*].retiring_principal must be the ARN of a role, user, assumed role or federated user. Invalid keys: ${join(", ", [for key, grant in var.grants : key if !(grant.retiring_principal == null ? true : can(regex("^arn:aws[a-z-]*:(iam|sts)::[0-9]{12}:(role|user|assumed-role|federated-user)/[!-)+-~]+$", grant.retiring_principal)))])}."
  }

  validation {
    condition = alltrue([for grant in values(var.grants) : length(grant.operations) > 0 && alltrue([for operation in grant.operations : contains(concat(["CreateGrant", "RetireGrant", "DescribeKey"], lookup({
      ENCRYPT_DECRYPT     = var.key_spec == "SYMMETRIC_DEFAULT" ? ["Encrypt", "Decrypt", "ReEncryptFrom", "ReEncryptTo", "GenerateDataKey", "GenerateDataKeyWithoutPlaintext", "GenerateDataKeyPair", "GenerateDataKeyPairWithoutPlaintext"] : ["Encrypt", "Decrypt", "ReEncryptFrom", "ReEncryptTo", "GetPublicKey"]
      SIGN_VERIFY         = ["Sign", "Verify", "GetPublicKey"]
      GENERATE_VERIFY_MAC = ["GenerateMac", "VerifyMac"]
      KEY_AGREEMENT       = ["DeriveSharedSecret", "GetPublicKey"]
    }, var.key_usage, [])), operation)])])
    error_message = "grants[*].operations must hold at least one operation that key_usage ${var.key_usage} with key_spec ${var.key_spec} supports, written without kms:. Invalid keys: ${join(", ", [for key, grant in var.grants : key if !(length(grant.operations) > 0 && alltrue([for operation in grant.operations : contains(concat(["CreateGrant", "RetireGrant", "DescribeKey"], lookup({
      ENCRYPT_DECRYPT     = var.key_spec == "SYMMETRIC_DEFAULT" ? ["Encrypt", "Decrypt", "ReEncryptFrom", "ReEncryptTo", "GenerateDataKey", "GenerateDataKeyWithoutPlaintext", "GenerateDataKeyPair", "GenerateDataKeyPairWithoutPlaintext"] : ["Encrypt", "Decrypt", "ReEncryptFrom", "ReEncryptTo", "GetPublicKey"]
      SIGN_VERIFY         = ["Sign", "Verify", "GetPublicKey"]
      GENERATE_VERIFY_MAC = ["GenerateMac", "VerifyMac"]
      KEY_AGREEMENT       = ["DeriveSharedSecret", "GetPublicKey"]
    }, var.key_usage, [])), operation)]))])}."
  }

  validation {
    condition = alltrue([for grant in values(var.grants) : grant.constraints == null ? true : (
      length(grant.constraints.encryption_context_equals == null ? {} : grant.constraints.encryption_context_equals) > 0
      ) != (
      length(grant.constraints.encryption_context_subset == null ? {} : grant.constraints.encryption_context_subset) > 0
    )])
    error_message = "grants[*].constraints must set exactly one of encryption_context_equals and encryption_context_subset, not empty. Invalid keys: ${join(", ", [for key, grant in var.grants : key if !(grant.constraints == null ? true : (
      length(grant.constraints.encryption_context_equals == null ? {} : grant.constraints.encryption_context_equals) > 0
      ) != (
      length(grant.constraints.encryption_context_subset == null ? {} : grant.constraints.encryption_context_subset) > 0
    ))])}."
  }

  validation {
    condition     = alltrue([for grant in values(var.grants) : grant.constraints == null || (var.key_spec == "SYMMETRIC_DEFAULT" && var.key_usage == "ENCRYPT_DECRYPT")])
    error_message = "grants[*].constraints need key_spec = SYMMETRIC_DEFAULT and key_usage = ENCRYPT_DECRYPT. Invalid keys: ${join(", ", [for key, grant in var.grants : key if !(grant.constraints == null || (var.key_spec == "SYMMETRIC_DEFAULT" && var.key_usage == "ENCRYPT_DECRYPT"))])}."
  }

  validation {
    condition     = alltrue([for grant in values(var.grants) : grant.replica == null ? true : contains(keys(var.replicas), grant.replica)])
    error_message = "grants[*].replica must be a key of replicas. Invalid keys: ${join(", ", [for key, grant in var.grants : key if !(grant.replica == null ? true : contains(keys(var.replicas), grant.replica))])}."
  }
}

variable "replicas" {
  description = "Map of stable label to a multi-Region replica key. Needs multi_region = true. Each replica gets the primary's alias name and key policy; service_principals replaces the primary's service statements (null reuses them, and source_arns with a Region usually need replacing). Rotation is set on the primary key only."
  type = map(object({
    region                             = string
    description                        = optional(string, null)
    enabled                            = optional(bool, true)
    deletion_window_in_days            = optional(number, 30)
    bypass_policy_lockout_safety_check = optional(bool, false)
    tags                               = optional(map(string), {})
    service_principals = optional(map(object({
      service            = string
      actions            = list(string)
      source_accounts    = optional(list(string), [])
      source_arns        = optional(list(string), [])
      encryption_context = optional(map(string), {})
      grant_operations   = optional(list(string), [])
    })), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.replicas) == 0 || var.multi_region
    error_message = "replicas requires multi_region = true."
  }

  validation {
    condition     = alltrue([for key in keys(var.replicas) : can(regex("^[a-zA-Z0-9_-]+$", key)) && key != "primary"])
    error_message = "replicas keys must match ^[a-zA-Z0-9_-]+$ and must not be primary."
  }

  validation {
    condition     = length(distinct([for replica in values(var.replicas) : replica.region])) == length(var.replicas)
    error_message = "replicas must use a different region each: KMS allows one replica per Region."
  }

  validation {
    condition = alltrue([
      for replica in values(var.replicas) :
      length(merge(var.tags, replica.tags)) <= 46 && alltrue([for key in keys(replica.tags) : !startswith(lower(key), "aws:")])
    ])
    error_message = "replicas[*].tags together with tags must be at most 46 entries, and no key may start with aws:. Invalid keys: ${join(", ", [for key, replica in var.replicas : key if !(length(merge(var.tags, replica.tags)) <= 46 && alltrue([for tag in keys(replica.tags) : !startswith(lower(tag), "aws:")]))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.replicas) : length("${var.application}-${var.environment}-${var.name}-${key}") <= 256])
    error_message = "The replica Name tag \"${var.application}-${var.environment}-${var.name}-<key>\" must be at most 256 characters. Shorten name or the replicas key."
  }

  validation {
    condition     = alltrue([for replica in values(var.replicas) : can(regex("^[a-z]{2,}(-[a-z]+)+-[0-9]+$", replica.region))])
    error_message = "replicas[*].region must be a Region name such as us-west-2. Invalid keys: ${join(", ", [for key, replica in var.replicas : key if !(can(regex("^[a-z]{2,}(-[a-z]+)+-[0-9]+$", replica.region)))])}."
  }

  validation {
    condition     = alltrue([for replica in values(var.replicas) : replica.deletion_window_in_days >= 7 && replica.deletion_window_in_days <= 30])
    error_message = "replicas[*].deletion_window_in_days must be between 7 and 30. Invalid keys: ${join(", ", [for key, replica in var.replicas : key if !(replica.deletion_window_in_days >= 7 && replica.deletion_window_in_days <= 30)])}."
  }

  validation {
    condition     = alltrue([for replica in values(var.replicas) : replica.description == null ? true : length(replica.description) <= 8192])
    error_message = "replicas[*].description must be at most 8192 characters. Invalid keys: ${join(", ", [for key, replica in var.replicas : key if !(replica.description == null ? true : length(replica.description) <= 8192)])}."
  }

  validation {
    condition = alltrue(flatten([for replica in values(var.replicas) : [for sp in values(replica.service_principals == null ? {} : replica.service_principals) : (
      can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", sp.service)) &&
      length(sp.actions) > 0 &&
      alltrue([for action in sp.actions : can(regex("^kms:[A-Za-z0-9]+$", action)) && (lower(action) != "kms:creategrant" || action == "kms:CreateGrant")]) &&
      length(setintersection([for action in sp.actions : lower(action)], ["kms:putkeypolicy", "kms:schedulekeydeletion", "kms:disablekey", "kms:cancelkeydeletion", "kms:replicatekey", "kms:updateprimaryregion"])) == 0 &&
      alltrue([for account in sp.source_accounts : can(regex("^[0-9]{12}$", account))]) &&
      alltrue([for arn in sp.source_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]*:.+$", arn))]) &&
      length(sp.source_accounts) + length(sp.source_arns) + length(sp.encryption_context) > 0 &&
      (length(sp.encryption_context) == 0 || (var.key_spec == "SYMMETRIC_DEFAULT" && var.key_usage == "ENCRYPT_DECRYPT")) &&
      (length(sp.grant_operations) == 0 || contains(sp.actions, "kms:CreateGrant") && length(setsubtract(sp.grant_operations, ["Decrypt", "DescribeKey", "Encrypt", "GenerateDataKey", "GenerateDataKeyWithoutPlaintext", "ReEncryptFrom", "ReEncryptTo", "RetireGrant"])) == 0)
    )]]))
    error_message = "replicas[*].service_principals must follow the service_principals rules: a valid service, exact non-administrator kms: actions, and at least one valid source_accounts, source_arns or encryption_context (symmetric encryption keys only). Invalid keys: ${join(", ", flatten([for replica_key, replica in var.replicas : [for key, sp in(replica.service_principals == null ? {} : replica.service_principals) : "${replica_key}/${key}" if !(
      can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", sp.service)) &&
      length(sp.actions) > 0 &&
      alltrue([for action in sp.actions : can(regex("^kms:[A-Za-z0-9]+$", action)) && (lower(action) != "kms:creategrant" || action == "kms:CreateGrant")]) &&
      length(setintersection([for action in sp.actions : lower(action)], ["kms:putkeypolicy", "kms:schedulekeydeletion", "kms:disablekey", "kms:cancelkeydeletion", "kms:replicatekey", "kms:updateprimaryregion"])) == 0 &&
      alltrue([for account in sp.source_accounts : can(regex("^[0-9]{12}$", account))]) &&
      alltrue([for arn in sp.source_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]*:.+$", arn))]) &&
      length(sp.source_accounts) + length(sp.source_arns) + length(sp.encryption_context) > 0 &&
      (length(sp.encryption_context) == 0 || (var.key_spec == "SYMMETRIC_DEFAULT" && var.key_usage == "ENCRYPT_DECRYPT")) &&
      (length(sp.grant_operations) == 0 || contains(sp.actions, "kms:CreateGrant") && length(setsubtract(sp.grant_operations, ["Decrypt", "DescribeKey", "Encrypt", "GenerateDataKey", "GenerateDataKeyWithoutPlaintext", "ReEncryptFrom", "ReEncryptTo", "RetireGrant"])) == 0)
    )]]))}."
  }
}

variable "alarms" {
  description = "Alarm on the number of requests to this key, off by default. It needs create = true and thresholds = { requests = <number in 5 minutes> }, because only you know what is normal."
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
    condition     = alltrue([for key in var.alarms.disabled : contains(["requests"], key)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for key in var.alarms.disabled : key if !contains(["requests"], key)])}. Allowed: requests."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(["requests"], key)])
    error_message = "alarms.thresholds has unknown keys: ${join(", ", [for key in keys(var.alarms.thresholds) : key if !contains(["requests"], key)])}. Allowed: requests."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : try(value > 0, false)])
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if !try(value > 0, false)])}."
  }

  validation {
    condition     = !var.alarms.create || contains(keys(var.alarms.thresholds), "requests") || contains(var.alarms.disabled, "requests")
    error_message = "alarms.create needs thresholds = { requests = <number in 5 minutes> }: this alarm has no default."
  }
}
