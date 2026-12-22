variable "application" {
  description = "Application name. First part of the rendered name <application>-<environment>-<name>, which names the guardrail and the knowledge base. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: letters, digits, hyphens and underscores."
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
  description = "Name part of the rendered name. Letters, digits, hyphens and underscores. The rendered name is at most 50 characters, the guardrail name limit."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: letters, digits, hyphens and underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 50
    error_message = "The rendered name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 50 (the guardrail name limit). Shorten application or name."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on every resource and passed to the log group child. At most 46. Provider default_tags count against the same 50-tag AWS limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key. It encrypts the guardrail, the invocation log group and the knowledge base's data source ingestion. Required. Create the key with security/kms at the root of your stack and pass its arn. Aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted. Got \"${var.kms_key_arn}\"."
  }
}

variable "guardrail" {
  description = "The guardrail, always created. blocked_input_message and blocked_output_message are shown when a rule blocks. content_filters is keyed by type (SEXUAL, VIOLENCE, HATE, INSULTS, MISCONDUCT, PROMPT_ATTACK) with input_strength and output_strength (NONE, LOW, MEDIUM, HIGH); PROMPT_ATTACK output_strength must be NONE. pii_entities is keyed by PII type with action BLOCK or ANONYMIZE. denied_topics is keyed by topic name with definition and up to 5 examples. blocked_words lists exact words to block; profanity_filter adds the managed profanity list. create_version = true publishes an immutable version with version_description."
  type = object({
    blocked_input_message  = optional(string, "This request was blocked by the guardrail.")
    blocked_output_message = optional(string, "This response was blocked by the guardrail.")
    description            = optional(string, null)
    content_filters = optional(map(object({
      input_strength  = string
      output_strength = string
    })), {})
    pii_entities = optional(map(string), {})
    denied_topics = optional(map(object({
      definition = string
      examples   = optional(list(string), [])
    })), {})
    blocked_words       = optional(list(string), [])
    profanity_filter    = optional(bool, true)
    create_version      = optional(bool, false)
    version_description = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(var.guardrail.blocked_input_message) >= 1 && length(var.guardrail.blocked_input_message) <= 500 && length(var.guardrail.blocked_output_message) >= 1 && length(var.guardrail.blocked_output_message) <= 500
    error_message = "guardrail blocked_input_message and blocked_output_message must each be 1 to 500 characters."
  }

  validation {
    condition     = alltrue([for key in keys(var.guardrail.content_filters) : contains(["SEXUAL", "VIOLENCE", "HATE", "INSULTS", "MISCONDUCT", "PROMPT_ATTACK"], key)])
    error_message = "guardrail.content_filters has unknown types ${jsonencode([for key in keys(var.guardrail.content_filters) : key if !contains(["SEXUAL", "VIOLENCE", "HATE", "INSULTS", "MISCONDUCT", "PROMPT_ATTACK"], key)])}. Allowed: SEXUAL, VIOLENCE, HATE, INSULTS, MISCONDUCT, PROMPT_ATTACK."
  }

  validation {
    condition     = alltrue([for f in values(var.guardrail.content_filters) : contains(["NONE", "LOW", "MEDIUM", "HIGH"], f.input_strength) && contains(["NONE", "LOW", "MEDIUM", "HIGH"], f.output_strength)])
    error_message = "guardrail.content_filters strengths must be NONE, LOW, MEDIUM or HIGH. Got ${jsonencode(var.guardrail.content_filters)}."
  }

  validation {
    condition     = !contains(keys(var.guardrail.content_filters), "PROMPT_ATTACK") || var.guardrail.content_filters["PROMPT_ATTACK"].output_strength == "NONE"
    error_message = "guardrail.content_filters PROMPT_ATTACK output_strength must be NONE. Prompt attack filtering applies to inputs only."
  }

  validation {
    condition     = alltrue([for key in keys(var.guardrail.pii_entities) : contains(["ADDRESS", "AGE", "AWS_ACCESS_KEY", "AWS_SECRET_KEY", "CA_HEALTH_NUMBER", "CA_SOCIAL_INSURANCE_NUMBER", "CREDIT_DEBIT_CARD_CVV", "CREDIT_DEBIT_CARD_EXPIRY", "CREDIT_DEBIT_CARD_NUMBER", "DRIVER_ID", "EMAIL", "INTERNATIONAL_BANK_ACCOUNT_NUMBER", "IP_ADDRESS", "LICENSE_PLATE", "MAC_ADDRESS", "NAME", "PASSWORD", "PHONE", "PIN", "SWIFT_CODE", "UK_NATIONAL_HEALTH_SERVICE_NUMBER", "UK_NATIONAL_INSURANCE_NUMBER", "UK_UNIQUE_TAXPAYER_REFERENCE_NUMBER", "URL", "USERNAME", "US_BANK_ACCOUNT_NUMBER", "US_BANK_ROUTING_NUMBER", "US_PASSPORT_NUMBER", "US_SOCIAL_SECURITY_NUMBER", "VEHICLE_IDENTIFICATION_NUMBER"], key)])
    error_message = "guardrail.pii_entities has unknown PII types ${jsonencode([for key in keys(var.guardrail.pii_entities) : key if !contains(["ADDRESS", "AGE", "AWS_ACCESS_KEY", "AWS_SECRET_KEY", "CA_HEALTH_NUMBER", "CA_SOCIAL_INSURANCE_NUMBER", "CREDIT_DEBIT_CARD_CVV", "CREDIT_DEBIT_CARD_EXPIRY", "CREDIT_DEBIT_CARD_NUMBER", "DRIVER_ID", "EMAIL", "INTERNATIONAL_BANK_ACCOUNT_NUMBER", "IP_ADDRESS", "LICENSE_PLATE", "MAC_ADDRESS", "NAME", "PASSWORD", "PHONE", "PIN", "SWIFT_CODE", "UK_NATIONAL_HEALTH_SERVICE_NUMBER", "UK_NATIONAL_INSURANCE_NUMBER", "UK_UNIQUE_TAXPAYER_REFERENCE_NUMBER", "URL", "USERNAME", "US_BANK_ACCOUNT_NUMBER", "US_BANK_ROUTING_NUMBER", "US_PASSPORT_NUMBER", "US_SOCIAL_SECURITY_NUMBER", "VEHICLE_IDENTIFICATION_NUMBER"], key)])}. Use the PII type names from the Bedrock guardrail reference."
  }

  validation {
    condition     = alltrue([for action in values(var.guardrail.pii_entities) : contains(["BLOCK", "ANONYMIZE"], action)])
    error_message = "guardrail.pii_entities actions must be BLOCK or ANONYMIZE. Got ${jsonencode(var.guardrail.pii_entities)}."
  }

  validation {
    condition     = alltrue([for key, topic in var.guardrail.denied_topics : length(key) <= 100 && length(topic.definition) >= 1 && length(topic.definition) <= 1000 && length(topic.examples) <= 5])
    error_message = "guardrail.denied_topics: each key is at most 100 characters, each definition is 1 to 1000 characters and each topic has at most 5 examples."
  }

  validation {
    condition     = alltrue([for word in var.guardrail.blocked_words : length(word) >= 1 && length(word) <= 100]) && length(var.guardrail.blocked_words) <= 1000
    error_message = "guardrail.blocked_words: each word is 1 to 100 characters and the list holds at most 1000 words."
  }

  validation {
    condition     = !var.guardrail.create_version || var.guardrail.version_description != null
    error_message = "guardrail.create_version is true but guardrail.version_description is null. Allowed: a description of the published version."
  }
}

variable "knowledge_base" {
  description = "Knowledge base wiring, off by default. create = true needs embedding_model_arn (a foundation model ARN), role_arn (an IAM role for Bedrock, created by the caller, that reads the bucket and the vector store), vector_store (an existing OpenSearch Serverless collection, its index and its field names) and s3 (the source bucket). chunking sets the fixed-size chunking strategy. Ingestion uses kms_key_arn."
  type = object({
    create              = optional(bool, false)
    embedding_model_arn = optional(string, null)
    role_arn            = optional(string, null)
    vector_store = optional(object({
      collection_arn = string
      index_name     = string
      vector_field   = optional(string, "bedrock-knowledge-base-default-vector")
      text_field     = optional(string, "AMAZON_BEDROCK_TEXT_CHUNK")
      metadata_field = optional(string, "AMAZON_BEDROCK_METADATA")
    }), null)
    s3 = optional(object({
      bucket_arn         = string
      inclusion_prefixes = optional(list(string), [])
    }), null)
    chunking = optional(object({
      max_tokens         = optional(number, 300)
      overlap_percentage = optional(number, 20)
    }), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.knowledge_base.create || (var.knowledge_base.embedding_model_arn != null && var.knowledge_base.role_arn != null && var.knowledge_base.vector_store != null && var.knowledge_base.s3 != null)
    error_message = "knowledge_base.create is true but embedding_model_arn, role_arn, vector_store or s3 is null. Set all four."
  }

  validation {
    condition     = var.knowledge_base.embedding_model_arn == null || can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+::foundation-model/[a-z0-9.:-]+$", var.knowledge_base.embedding_model_arn))
    error_message = "knowledge_base.embedding_model_arn must be a foundation model ARN (arn:<partition>:bedrock:<region>::foundation-model/<model id>). Got \"${coalesce(var.knowledge_base.embedding_model_arn, "null")}\"."
  }

  validation {
    condition     = var.knowledge_base.role_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", coalesce(var.knowledge_base.role_arn, "null")))
    error_message = "knowledge_base.role_arn must be an IAM role ARN."
  }

  validation {
    condition     = var.knowledge_base.vector_store == null || can(regex("^arn:aws[a-z-]*:aoss:[a-z0-9-]+:[0-9]{12}:collection/[a-z0-9]+$", try(var.knowledge_base.vector_store.collection_arn, "")))
    error_message = "knowledge_base.vector_store.collection_arn must be an OpenSearch Serverless collection ARN (arn:<partition>:aoss:<region>:<account>:collection/<id>). Other vector stores are not accepted by this module."
  }

  validation {
    condition     = var.knowledge_base.vector_store == null || can(regex("^[a-z][a-z0-9_-]{2,31}$", try(var.knowledge_base.vector_store.index_name, "")))
    error_message = "knowledge_base.vector_store.index_name must be 3 to 32 characters, lowercase letters, digits, hyphens or underscores, starting with a letter."
  }

  validation {
    condition     = var.knowledge_base.s3 == null || can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", try(var.knowledge_base.s3.bucket_arn, "")))
    error_message = "knowledge_base.s3.bucket_arn must be an S3 bucket ARN (arn:<partition>:s3:::<bucket>)."
  }

  validation {
    condition     = var.knowledge_base.chunking.max_tokens >= 20 && var.knowledge_base.chunking.max_tokens <= 8192 && var.knowledge_base.chunking.overlap_percentage >= 1 && var.knowledge_base.chunking.overlap_percentage <= 99
    error_message = "knowledge_base.chunking: max_tokens must be 20 to 8192 and overlap_percentage 1 to 99."
  }
}

variable "invocation_logging" {
  description = "Model invocation logging to CloudWatch Logs, off by default. create = true makes an encrypted log group and turns on account-wide invocation logging. role_arn is an IAM role for Bedrock, created by the caller, that writes to the log group. Text data is logged by default; image and embedding data are off. Prompts and responses are sensitive: keep retention and access tight."
  type = object({
    create            = optional(bool, false)
    role_arn          = optional(string, null)
    retention_in_days = optional(number, 30)
    text_data         = optional(bool, true)
    image_data        = optional(bool, false)
    embedding_data    = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.invocation_logging.create || var.invocation_logging.role_arn != null
    error_message = "invocation_logging.create is true but invocation_logging.role_arn is null. Allowed: an IAM role ARN that Bedrock assumes to write logs."
  }

  validation {
    condition     = var.invocation_logging.role_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", coalesce(var.invocation_logging.role_arn, "null")))
    error_message = "invocation_logging.role_arn must be an IAM role ARN."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.invocation_logging.retention_in_days)
    error_message = "invocation_logging.retention_in_days must be one of the CloudWatch Logs retention values (0 never expires, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653). Got ${var.invocation_logging.retention_in_days}."
  }
}

variable "inference_profiles" {
  description = "Application inference profiles, map of key to profile, empty by default. Each profile is named <application>-<environment>-<name>-<key> and tracks usage and cost for one model through its tags. model_arn is a foundation model ARN (one Region) or a system-defined cross-Region inference profile ARN. Changing model_arn, description or the key replaces the profile and changes its ARN."
  type = map(object({
    model_arn   = string
    description = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.inference_profiles) : can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", key))])
    error_message = "inference_profiles keys ${jsonencode([for key in keys(var.inference_profiles) : key if !can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", key))])} are invalid. Allowed: lowercase letters, digits and single hyphens (^[a-z0-9]+(-[a-z0-9]+)*$)."
  }

  # The service pattern is ([0-9a-zA-Z][ _-]?)+ with at most 64 characters.
  validation {
    condition     = alltrue([for key in keys(var.inference_profiles) : length("${var.application}-${var.environment}-${var.name}-${key}") <= 64 && can(regex("^([0-9a-zA-Z][_-]?)+$", "${var.application}-${var.environment}-${var.name}-${key}"))])
    error_message = "inference_profiles names ${jsonencode([for key in keys(var.inference_profiles) : "${var.application}-${var.environment}-${var.name}-${key}" if !(length("${var.application}-${var.environment}-${var.name}-${key}") <= 64 && can(regex("^([0-9a-zA-Z][_-]?)+$", "${var.application}-${var.environment}-${var.name}-${key}")))])} are invalid. Allowed: at most 64 characters, starting with a letter or digit, with no two hyphens or underscores in a row."
  }

  validation {
    condition     = alltrue([for profile in values(var.inference_profiles) : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+:(:foundation-model/[a-z0-9.:-]+|[0-9]{12}:inference-profile/[a-z0-9.:-]+)$", profile.model_arn))])
    error_message = "inference_profiles model_arn is invalid for ${jsonencode({ for key, profile in var.inference_profiles : key => profile.model_arn if !can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+:(:foundation-model/[a-z0-9.:-]+|[0-9]{12}:inference-profile/[a-z0-9.:-]+)$", profile.model_arn)) })}. Allowed: arn:<partition>:bedrock:<region>::foundation-model/<model id> or arn:<partition>:bedrock:<region>:<account>:inference-profile/<system profile id>. An application profile cannot be copied."
  }

  validation {
    condition     = alltrue([for profile in values(var.inference_profiles) : profile.description == null ? true : length(profile.description) >= 1 && length(profile.description) <= 200])
    error_message = "inference_profiles descriptions must be null or 1 to 200 characters. Invalid: ${jsonencode([for key, profile in var.inference_profiles : key if profile.description == null ? false : !(length(profile.description) >= 1 && length(profile.description) <= 200)])}."
  }
}
