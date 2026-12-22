variable "application" {
  description = "Application name. First part of the vector bucket name <application>-<environment>-<name> and the Application tag. Lowercase letters, digits and hyphens; starts and ends with a letter or digit."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.application))
    error_message = "application is \"${var.application}\". Allowed: lowercase letters, digits and hyphens, starting and ending with a letter or digit (vector bucket name characters)."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Vector bucket name part. The bucket is named <application>-<environment>-<name>. Lowercase letters, digits and hyphens; starts and ends with a letter or digit. The rendered name is validated, not truncated: at most 63 characters (vector bucket names are unique per account and Region)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.name))
    error_message = "name is \"${var.name}\". Allowed: lowercase letters, digits and hyphens, starting and ending with a letter or digit (vector bucket name characters)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 63
    error_message = "The rendered vector bucket name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 63 characters. Shorten name or application."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the vector bucket and every index. At most 46. Provider default_tags count against the same 50-tag AWS limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }
}

variable "kms_key_arn" {
  description = "Full ARN of the customer managed KMS key that encrypts the vector bucket and every index (sse_type aws:kms). Required. S3 Vectors accepts only the key ARN form, so key IDs and aliases are rejected. Create the key with security/kms at the root of your stack and pass its arn. The key must be in the same account and Region as the bucket. Changing it replaces the bucket and every index."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN matching ^arn:aws[a-z-]*:kms:<region>:<12-digit account>:key/<key id>$. S3 Vectors does not accept key IDs or aliases, and AWS managed keys are not accepted."
  }
}

variable "vector_bucket" {
  description = "Vector bucket settings. force_destroy (default false): when true, destroying the bucket also deletes every index and vector in it. Set it with an apply before the destroy that needs it."
  type = object({
    force_destroy = optional(bool, false)
  })
  default  = {}
  nullable = false
}

variable "indexes" {
  description = "Map of index name to index settings. The map key is the index name: 3 to 63 characters of lowercase letters, digits, hyphens and dots, starting and ending with a letter or digit. Fields: dimension (whole number 1 to 4096, required), distance_metric (cosine or euclidean, required), data_type (float32, the only value AWS accepts, default float32) and non_filterable_metadata_keys (set of 0 to 10 keys, each 1 to 63 characters, default empty). Every field is fixed at creation: changing one, or renaming a key, replaces the index and deletes its vectors."
  type = map(object({
    dimension                    = number
    distance_metric              = string
    data_type                    = optional(string, "float32")
    non_filterable_metadata_keys = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.indexes) : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", key))])
    error_message = "indexes keys ${jsonencode([for key in keys(var.indexes) : key if !can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", key))])} are not valid index names. Allowed: 3 to 63 characters of lowercase letters, digits, hyphens and dots, starting and ending with a letter or digit."
  }

  validation {
    condition     = alltrue([for index in values(var.indexes) : try(index.dimension >= 1 && index.dimension <= 4096 && floor(index.dimension) == index.dimension, false)])
    error_message = "indexes with an invalid dimension: ${jsonencode({ for key, index in var.indexes : key => index.dimension if !try(index.dimension >= 1 && index.dimension <= 4096 && floor(index.dimension) == index.dimension, false) })}. Allowed: a whole number from 1 to 4096."
  }

  validation {
    condition     = alltrue([for index in values(var.indexes) : try(contains(["cosine", "euclidean"], index.distance_metric), false)])
    error_message = "indexes with an invalid distance_metric: ${jsonencode({ for key, index in var.indexes : key => index.distance_metric if !try(contains(["cosine", "euclidean"], index.distance_metric), false) })}. Allowed: cosine or euclidean."
  }

  validation {
    condition     = alltrue([for index in values(var.indexes) : try(index.data_type == "float32", false)])
    error_message = "indexes with an invalid data_type: ${jsonencode({ for key, index in var.indexes : key => index.data_type if !try(index.data_type == "float32", false) })}. Allowed: float32."
  }

  validation {
    condition     = alltrue([for index in values(var.indexes) : length(index.non_filterable_metadata_keys) <= 10 && alltrue([for metadata_key in index.non_filterable_metadata_keys : length(metadata_key) >= 1 && length(metadata_key) <= 63])])
    error_message = "indexes with invalid non_filterable_metadata_keys: ${jsonencode({ for key, index in var.indexes : key => index.non_filterable_metadata_keys if !(length(index.non_filterable_metadata_keys) <= 10 && alltrue([for metadata_key in index.non_filterable_metadata_keys : length(metadata_key) >= 1 && length(metadata_key) <= 63])) })}. Allowed: at most 10 keys per index, each 1 to 63 characters."
  }
}

variable "readers" {
  description = "Map of statement key to IAM role ARN that reads vectors: s3vectors:GetIndex, GetVectors, ListVectors and QueryVectors on the indexes and ListIndexes on the bucket. The roles share one ReaderRoles bucket-policy statement. The module attaches nothing to the roles: attach the reader_policy_json output to each role. Keys: a letter, then letters or digits, at most 64. Needs at least one entry in indexes."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.readers) : can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])
    error_message = "readers keys ${jsonencode([for key in keys(var.readers) : key if !can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])} are invalid. Allowed: ^[A-Za-z][A-Za-z0-9]{0,63}$."
  }

  validation {
    condition     = alltrue([for arn in values(var.readers) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])
    error_message = "readers entries ${jsonencode({ for key, arn in var.readers : key => arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn)) })} are not IAM role ARNs. Allowed: ^arn:aws[a-z-]*:iam::<12-digit account>:role/<path and name>$."
  }

  validation {
    condition     = length(var.readers) == 0 || length(var.indexes) > 0
    error_message = "readers has ${length(var.readers)} roles but indexes is empty. Allowed: readers only with at least one index (the reader permissions are scoped to index ARNs)."
  }
}

variable "writers" {
  description = "Map of statement key to IAM role ARN that writes vectors: s3vectors:PutVectors and DeleteVectors on the indexes. The roles share one WriterRoles bucket-policy statement. The module attaches nothing to the roles: attach the writer_policy_json output to each role. A role that reads and writes is listed in both readers and writers. Keys: a letter, then letters or digits, at most 64. Needs at least one entry in indexes."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.writers) : can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])
    error_message = "writers keys ${jsonencode([for key in keys(var.writers) : key if !can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])} are invalid. Allowed: ^[A-Za-z][A-Za-z0-9]{0,63}$."
  }

  validation {
    condition     = alltrue([for arn in values(var.writers) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])
    error_message = "writers entries ${jsonencode({ for key, arn in var.writers : key => arn if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn)) })} are not IAM role ARNs. Allowed: ^arn:aws[a-z-]*:iam::<12-digit account>:role/<path and name>$."
  }

  validation {
    condition     = length(var.writers) == 0 || length(var.indexes) > 0
    error_message = "writers has ${length(var.writers)} roles but indexes is empty. Allowed: writers only with at least one index (the writer permissions are scoped to index ARNs)."
  }
}

variable "bucket_policy_statements" {
  description = "Extra vector bucket policy statements keyed by Sid, for principals that are neither readers nor writers. Each has effect (Allow or Deny, default Allow), actions (at least 1, no * or s3vectors:*), principals (list of {type, identifiers}, at least 1 identifier, no *) and conditions (list of {test, variable, values}, default empty). Each statement applies to the bucket ARN and <bucket ARN>/index/*. Keys DenyInsecureTransport, ReaderRoles and WriterRoles are reserved. The TLS-only deny is always present."
  type = map(object({
    effect  = optional(string, "Allow")
    actions = list(string)
    principals = list(object({
      type        = string
      identifiers = list(string)
    }))
    conditions = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.bucket_policy_statements) : can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])
    error_message = "bucket_policy_statements keys ${jsonencode([for key in keys(var.bucket_policy_statements) : key if !can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", key))])} are invalid. Allowed: ^[A-Za-z][A-Za-z0-9]{0,63}$ (the key is the statement Sid)."
  }

  validation {
    condition     = alltrue([for key in keys(var.bucket_policy_statements) : !contains(["DenyInsecureTransport", "ReaderRoles", "WriterRoles"], key)])
    error_message = "bucket_policy_statements keys ${jsonencode([for key in keys(var.bucket_policy_statements) : key if contains(["DenyInsecureTransport", "ReaderRoles", "WriterRoles"], key)])} are reserved. Allowed: any key except DenyInsecureTransport, ReaderRoles and WriterRoles."
  }

  validation {
    condition     = alltrue([for statement in values(var.bucket_policy_statements) : contains(["Allow", "Deny"], statement.effect)])
    error_message = "bucket_policy_statements with an invalid effect: ${jsonencode({ for key, statement in var.bucket_policy_statements : key => statement.effect if !contains(["Allow", "Deny"], statement.effect) })}. Allowed: Allow or Deny."
  }

  validation {
    condition     = alltrue([for statement in values(var.bucket_policy_statements) : length(statement.actions) >= 1])
    error_message = "bucket_policy_statements ${jsonencode([for key, statement in var.bucket_policy_statements : key if length(statement.actions) < 1])} have no actions. Allowed: at least 1 action per statement."
  }

  validation {
    condition     = alltrue([for statement in values(var.bucket_policy_statements) : !anytrue([for action in statement.actions : contains(["*", "s3vectors:*"], lower(action))])])
    error_message = "bucket_policy_statements ${jsonencode([for key, statement in var.bucket_policy_statements : key if anytrue([for action in statement.actions : contains(["*", "s3vectors:*"], lower(action))])])} use a * or s3vectors:* action. Allowed: named S3 Vectors actions only (least privilege)."
  }

  validation {
    condition     = alltrue([for statement in values(var.bucket_policy_statements) : alltrue([for principal in statement.principals : contains(["AWS", "Service", "Federated", "CanonicalUser"], principal.type)])])
    error_message = "bucket_policy_statements with an invalid principal type: ${jsonencode({ for key, statement in var.bucket_policy_statements : key => [for principal in statement.principals : principal.type] if !alltrue([for principal in statement.principals : contains(["AWS", "Service", "Federated", "CanonicalUser"], principal.type)]) })}. Allowed: AWS, Service, Federated or CanonicalUser."
  }

  validation {
    condition     = alltrue([for statement in values(var.bucket_policy_statements) : !anytrue([for principal in statement.principals : contains(principal.identifiers, "*")])])
    error_message = "bucket_policy_statements ${jsonencode([for key, statement in var.bucket_policy_statements : key if anytrue([for principal in statement.principals : contains(principal.identifiers, "*")])])} use a * principal. Allowed: named principals only; public access is not supported."
  }

  validation {
    condition     = alltrue([for statement in values(var.bucket_policy_statements) : length(flatten([for principal in statement.principals : principal.identifiers])) >= 1])
    error_message = "bucket_policy_statements ${jsonencode([for key, statement in var.bucket_policy_statements : key if length(flatten([for principal in statement.principals : principal.identifiers])) < 1])} name no principal. Allowed: at least 1 principal identifier per statement."
  }

  validation {
    condition     = alltrue([for statement in values(var.bucket_policy_statements) : length(statement.conditions) == length(distinct([for condition in statement.conditions : "${condition.test} ${condition.variable}"]))])
    error_message = "bucket_policy_statements ${jsonencode([for key, statement in var.bucket_policy_statements : key if length(statement.conditions) != length(distinct([for condition in statement.conditions : "${condition.test} ${condition.variable}"]))])} repeat a condition test and variable pair. Allowed: each test and variable pair once per statement; list every value in its values."
  }
}
