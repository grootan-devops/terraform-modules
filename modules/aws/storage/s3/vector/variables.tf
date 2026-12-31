variable "application" {
  description = "First part of the name <application>-<environment>-<name>, which is the name of the vector bucket. Lowercase letters, digits and -. A change replaces the bucket and deletes every index and vector in it."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces the bucket and deletes every index and vector in it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the bucket and deletes every index and vector in it."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 63
    error_message = "The bucket name <application>-<environment>-<name> must be at most 63 characters. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "tags" {
  description = "Additional tags of the bucket and the indexes. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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
  description = "Encryption at rest of the bucket, and of every index without its own encryption: customer_key uses kms_key_arn, aws_key uses the key of S3 (SSE-S3). AWS always encrypts. It can never be changed: a change replaces the bucket and deletes its indexes and vectors."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "Full ARN of the customer managed KMS key. Required while encryption is customer_key. It must be symmetric and in the same account and Region, and its policy must allow indexing.s3vectors.amazonaws.com; see the README. Create it with security/kms. It can never be changed: a change replaces the bucket and deletes its indexes and vectors."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted by S3 Vectors. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "indexes" {
  description = "Vector indexes, by name. Per index: dimension (1 to 4096, the size of your embedding model), distance_metric (cosine or euclidean), data_type (float32), for_bedrock (adds the keys that a Bedrock knowledge base needs), non_filterable_metadata_keys, and encryption with kms_key_arn to differ from the bucket. NOTHING of an index can be changed later: not its name, dimension, distance_metric, data_type, non-filterable metadata keys (also through for_bedrock) or encryption. A change, a renamed key or a removed key DELETES the index with all its vectors."
  type = map(object({
    dimension                    = number
    distance_metric              = string
    data_type                    = optional(string, "float32")
    for_bedrock                  = optional(bool, false)
    non_filterable_metadata_keys = optional(set(string), [])
    encryption                   = optional(string, null)
    kms_key_arn                  = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.indexes) : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", key))])
    error_message = "indexes keys are the index names: 3 to 63 lowercase letters, digits, . and -, starting and ending with a letter or digit. Invalid keys: ${join(", ", [for key in keys(var.indexes) : key if !can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", key))])}."
  }

  validation {
    condition     = alltrue([for index in values(var.indexes) : index != null])
    error_message = "indexes entries must not be null. Removing a key deletes the index and its vectors. Null keys: ${join(", ", [for key, index in var.indexes : key if index == null])}."
  }

  validation {
    condition     = alltrue([for index in values(var.indexes) : index == null || try(index.dimension >= 1 && index.dimension <= 4096 && floor(index.dimension) == index.dimension, false)])
    error_message = "indexes[*].dimension must be a whole number from 1 to 4096. Invalid keys: ${join(", ", [for key, index in var.indexes : key if !(index == null || try(index.dimension >= 1 && index.dimension <= 4096 && floor(index.dimension) == index.dimension, false))])}."
  }

  validation {
    condition     = alltrue([for index in values(var.indexes) : index == null || try(contains(["cosine", "euclidean"], index.distance_metric), false)])
    error_message = "indexes[*].distance_metric must be cosine or euclidean. Invalid keys: ${join(", ", [for key, index in var.indexes : key if !(index == null || try(contains(["cosine", "euclidean"], index.distance_metric), false))])}."
  }

  validation {
    condition     = alltrue([for index in values(var.indexes) : index == null || try(index.data_type == "float32", false)])
    error_message = "indexes[*].data_type must be float32. Invalid keys: ${join(", ", [for key, index in var.indexes : key if !(index == null || try(index.data_type == "float32", false))])}."
  }

  validation {
    condition     = alltrue([for index in values(var.indexes) : index == null || try(alltrue([for name in index.non_filterable_metadata_keys : length(name) >= 1 && length(name) <= 63]), false)])
    error_message = "indexes[*].non_filterable_metadata_keys must be 1 to 63 characters each. Invalid keys: ${join(", ", [for key, index in var.indexes : key if !(index == null || try(alltrue([for name in index.non_filterable_metadata_keys : length(name) >= 1 && length(name) <= 63]), false))])}."
  }

  validation {
    condition     = alltrue([for index in values(var.indexes) : index == null || try(length(setunion(index.non_filterable_metadata_keys, index.for_bedrock ? ["AMAZON_BEDROCK_TEXT", "AMAZON_BEDROCK_METADATA"] : [])) <= 10, false)])
    error_message = "indexes[*] allows at most 10 non-filterable metadata keys, and for_bedrock uses 2 of them. Invalid keys: ${join(", ", [for key, index in var.indexes : key if !(index == null || try(length(setunion(index.non_filterable_metadata_keys, index.for_bedrock ? ["AMAZON_BEDROCK_TEXT", "AMAZON_BEDROCK_METADATA"] : [])) <= 10, false))])}."
  }

  validation {
    condition     = alltrue([for index in values(var.indexes) : index == null || try(index.encryption == null || contains(["customer_key", "aws_key"], index.encryption), false)])
    error_message = "indexes[*].encryption must be customer_key, aws_key or left out, which uses the encryption of the bucket. Invalid keys: ${join(", ", [for key, index in var.indexes : key if !(index == null || try(index.encryption == null || contains(["customer_key", "aws_key"], index.encryption), false))])}."
  }

  validation {
    condition     = alltrue([for index in values(var.indexes) : index == null || try(index.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", index.kms_key_arn)), false)])
    error_message = "indexes[*].kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Invalid keys: ${join(", ", [for key, index in var.indexes : key if !(index == null || try(index.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", index.kms_key_arn)), false))])}."
  }

  validation {
    condition     = alltrue([for index in values(var.indexes) : index == null || try((index.encryption == "customer_key") == (index.kms_key_arn != null), index.encryption == null && index.kms_key_arn == null)])
    error_message = "indexes[*].kms_key_arn is needed exactly when the encryption of the index is customer_key. Invalid keys: ${join(", ", [for key, index in var.indexes : key if !(index == null || try((index.encryption == "customer_key") == (index.kms_key_arn != null), index.encryption == null && index.kms_key_arn == null))])}."
  }
}

variable "force_destroy" {
  description = "false: AWS refuses to delete the bucket while it has an index that this module does not manage. It does NOT protect the indexes in indexes: Terraform deletes those first, with all their vectors. true: destroying the bucket deletes every index and vector in it. Apply true before you destroy."
  type        = bool
  default     = false
  nullable    = false
}

variable "policy_statements" {
  description = "Access for other accounts, as Allow statements of the bucket policy, keyed by Sid (letters and digits). principals are IAM ARNs of accounts, roles or users, never *. actions are s3vectors actions without wildcards. indexes limits the index actions to these keys of indexes; empty means every index. The other account also needs its own IAM policy, and with customer_key the key must allow it. The deny of calls without TLS always stays."
  type = map(object({
    principals = list(string)
    actions    = list(string)
    indexes    = optional(set(string), [])
    conditions = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.policy_statements) : can(regex("^[A-Za-z0-9]{1,100}$", key)) && key != "DenyInsecureTransport"])
    error_message = "policy_statements keys are Sids: 1 to 100 letters and digits, and not DenyInsecureTransport. Invalid keys: ${join(", ", [for key in keys(var.policy_statements) : key if !(can(regex("^[A-Za-z0-9]{1,100}$", key)) && key != "DenyInsecureTransport")])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : statement != null])
    error_message = "policy_statements entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, statement in var.policy_statements : key if statement == null])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : statement == null || try(length(statement.principals) > 0 && alltrue([for principal in statement.principals : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", principal))]), false)])
    error_message = "policy_statements[*].principals needs at least one IAM ARN of an account (:root), role or user. * is not accepted: a vector bucket can never be public. Invalid keys: ${join(", ", [for key, statement in var.policy_statements : key if !(statement == null || try(length(statement.principals) > 0 && alltrue([for principal in statement.principals : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", principal))]), false))])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : statement == null || try(length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex("^s3vectors:[A-Za-z]+$", action))]), false)])
    error_message = "policy_statements[*].actions needs named s3vectors actions, such as s3vectors:QueryVectors, without *. Invalid keys: ${join(", ", [for key, statement in var.policy_statements : key if !(statement == null || try(length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex("^s3vectors:[A-Za-z]+$", action))]), false))])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : statement == null || try(alltrue([for name in statement.indexes : contains(keys(var.indexes), name)]), false)])
    error_message = "policy_statements[*].indexes must be keys of indexes. Invalid statements: ${join(", ", [for key, statement in var.policy_statements : key if !(statement == null || try(alltrue([for name in statement.indexes : contains(keys(var.indexes), name)]), false))])}."
  }

  validation {
    condition     = alltrue([for statement in values(var.policy_statements) : statement == null || try(alltrue([for condition in statement.conditions : length(condition.test) > 0 && length(condition.variable) > 0 && length(condition.values) > 0]), false)])
    error_message = "policy_statements[*].conditions need test, variable and at least one value. Invalid keys: ${join(", ", [for key, statement in var.policy_statements : key if !(statement == null || try(alltrue([for condition in statement.conditions : length(condition.test) > 0 && length(condition.variable) > 0 && length(condition.values) > 0]), false))])}."
  }
}
