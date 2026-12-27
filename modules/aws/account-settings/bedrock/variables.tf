variable "application" {
  description = "First part of the names of the log group, role and alarms. The settings themselves take no names and no tags."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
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
  description = "Last part of <application>-<environment>-<name>. All three together have at most 90 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 90
    error_message = "The name <application>-<environment>-<name> must be at most 90 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the log group, role and alarms. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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
  description = "Key for the log group of invocation_logs and for the token vault: customer_key uses kms_key_arn, aws_key uses a key of AWS."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your key. Needed only with encryption customer_key, and when logs go to CloudWatch or manage_token_vault_key is true. The token vault takes no multi-Region key (mrk-). Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key" && (var.manage_token_vault_key || var.invocation_logs.create && var.invocation_logs.cloudwatch)) == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key and logs go to CloudWatch or manage_token_vault_key is true. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = !var.manage_token_vault_key || !strcontains(coalesce(var.kms_key_arn, "null"), ":key/mrk-")
    error_message = "kms_key_arn is a multi-Region key, which the token vault of AgentCore does not take. Use a key without mrk-. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "use_case" {
  description = "Form of Anthropic for Claude models older than Opus 4.7, once per account or once in the management account of the organization. Null sends nothing. It is company data and lands in the Terraform state; the README shows how to send it by hand. intended_users is internal, external or both. A sent form cannot be changed or deleted."
  type = object({
    company_name    = string
    company_website = string
    intended_users  = string
    industry        = string
    other_industry  = optional(string, "")
    description     = string
  })
  default   = null
  sensitive = true

  validation {
    condition     = var.use_case == null ? true : try(alltrue([for text in [var.use_case.company_name, var.use_case.company_website, var.use_case.industry] : length(trimspace(text)) > 0 && length(text) <= 128]) && length(var.use_case.other_industry) <= 128, false)
    error_message = "use_case company_name, company_website and industry need 1 to 128 characters, and other_industry at most 128."
  }

  validation {
    condition     = var.use_case == null ? true : try(length(trimspace(var.use_case.description)) > 0 && length(var.use_case.description) <= 8192, false)
    error_message = "use_case.description needs 1 to 8192 characters."
  }

  validation {
    condition     = var.use_case == null ? true : try(contains(["internal", "external", "both"], var.use_case.intended_users), false)
    error_message = "use_case.intended_users must be internal, external or both."
  }
}

variable "model_agreements" {
  description = "Models of other providers whose terms and prices you accept for the account: model ID to { accept_terms = true }. This is a purchase agreement in AWS Marketplace. Read the terms first, see the README. Removing an entry cancels the agreement. A model ID is such as anthropic.claude-haiku-4-5-20251001-v1:0."
  type        = map(object({ accept_terms = bool }))
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for model in keys(var.model_agreements) : length(model) <= 140 && can(regex("^[a-z0-9-]{1,63}[.][a-z0-9-]{1,63}([a-z0-9-]{1,63}[.]){0,2}[a-z0-9-]{1,63}(:[a-z0-9-]{1,63}){0,2}(/[a-z0-9]{12})?$", model))])
    error_message = "model_agreements keys must be model IDs such as anthropic.claude-haiku-4-5-20251001-v1:0. Got ${join(", ", keys(var.model_agreements))}."
  }

  validation {
    condition     = alltrue([for agreement in values(var.model_agreements) : try(agreement.accept_terms, false) == true])
    error_message = "model_agreements needs accept_terms = true for each model: you accept its terms and prices. Remove a model that you do not accept. Not accepted: ${join(", ", [for model, agreement in var.model_agreements : model if try(agreement.accept_terms, false) != true])}."
  }
}

variable "invocation_logs" {
  description = "Logs of every model call of the account in this Region, with prompts and answers, off by default: set create = true. types are text, image, embedding and video. cloudwatch = true writes to an encrypted log group for retention_in_days (3). s3_bucket = { name, prefix } writes files to your bucket. large_data_bucket takes images and texts above 100 KB, which CloudWatch Logs does not accept."
  type = object({
    create            = optional(bool, false)
    types             = optional(set(string), ["text", "image", "embedding"])
    cloudwatch        = optional(bool, true)
    retention_in_days = optional(number, 3)
    large_data_bucket = optional(object({
      name   = string
      prefix = optional(string, null)
    }), null)
    s3_bucket = optional(object({
      name   = string
      prefix = optional(string, null)
    }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.invocation_logs.create || var.invocation_logs.cloudwatch || var.invocation_logs.s3_bucket != null
    error_message = "invocation_logs needs a target: cloudwatch = true, s3_bucket or both."
  }

  validation {
    condition     = var.invocation_logs.large_data_bucket == null || var.invocation_logs.cloudwatch
    error_message = "invocation_logs.large_data_bucket belongs to the CloudWatch logs and needs cloudwatch = true. s3_bucket keeps large data by itself."
  }

  validation {
    condition     = length(var.invocation_logs.types) > 0 && length(setsubtract(var.invocation_logs.types, ["text", "image", "embedding", "video"])) == 0
    error_message = "invocation_logs.types takes text, image, embedding and video, at least one. Got ${jsonencode(var.invocation_logs.types)}."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.invocation_logs.retention_in_days)
    error_message = "invocation_logs.retention_in_days must be 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.invocation_logs.retention_in_days}."
  }

  validation {
    condition     = alltrue([for bucket in [var.invocation_logs.large_data_bucket, var.invocation_logs.s3_bucket] : bucket == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", bucket.name))])
    error_message = "invocation_logs.large_data_bucket.name and s3_bucket.name must be names of S3 buckets, not ARNs. Got ${jsonencode([for bucket in [var.invocation_logs.large_data_bucket, var.invocation_logs.s3_bucket] : bucket.name if bucket != null])}."
  }

  validation {
    condition     = alltrue([for bucket in [var.invocation_logs.large_data_bucket, var.invocation_logs.s3_bucket] : try(bucket.prefix, null) == null ? true : length(bucket.prefix) <= 1000 && can(regex("^[A-Za-z0-9!_.*'()-]+(/[A-Za-z0-9!_.*'()-]+)*$", bucket.prefix))])
    error_message = "invocation_logs prefix must be such as bedrock or logs/bedrock, without / at the start and end. Leave it out for none. Got ${jsonencode([for bucket in [var.invocation_logs.large_data_bucket, var.invocation_logs.s3_bucket] : try(bucket.prefix, null) if bucket != null])}."
  }
}

variable "role" {
  description = "Your own role for the CloudWatch logs of invocation_logs. Null lets the module create one that can write only to its log group."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role."
  }
}

variable "managed_policy_arns" {
  description = "More IAM policies for the role that the module creates."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.managed_policy_arns) == 0 || var.role == null && alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies, and does not work with your own role."
  }
}

variable "permissions_boundary_arn" {
  description = "Policy that limits the role that the module creates."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || var.role == null && can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy, and does not work with your own role. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "enforced_guardrail" {
  description = "Guardrail that AWS applies to every model call of the account through the bedrock-runtime endpoint in this Region. The bedrock-mantle endpoint has no guardrails. Null forces none. arn and version (a number, not DRAFT) come from ai/bedrock. Each caller needs bedrock:ApplyGuardrail on it, or its model calls fail. system_prompts and messages are COMPREHENSIVE (check everything) or SELECTIVE (only what the caller tagged). included_models and excluded_models limit it to models, by model ID."
  type = object({
    arn             = string
    version         = string
    system_prompts  = optional(string, "COMPREHENSIVE")
    messages        = optional(string, "COMPREHENSIVE")
    included_models = optional(set(string), [])
    excluded_models = optional(set(string), [])
  })
  default = null

  validation {
    condition     = var.enforced_guardrail == null ? true : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]{1,20}:[0-9]{12}:guardrail/[a-z0-9]+$", var.enforced_guardrail.arn))
    error_message = "enforced_guardrail.arn must be the ARN of a guardrail, without a version. Got \"${try(coalesce(var.enforced_guardrail.arn), "null")}\"."
  }

  validation {
    condition     = var.enforced_guardrail == null ? true : can(regex("^[1-9][0-9]{0,7}$", var.enforced_guardrail.version))
    error_message = "enforced_guardrail.version must be the number of a published version. DRAFT is not possible. Got \"${try(coalesce(var.enforced_guardrail.version), "null")}\"."
  }

  validation {
    condition     = var.enforced_guardrail == null ? true : length(setsubtract([var.enforced_guardrail.system_prompts, var.enforced_guardrail.messages], ["COMPREHENSIVE", "SELECTIVE"])) == 0
    error_message = "enforced_guardrail.system_prompts and messages must be COMPREHENSIVE or SELECTIVE. Got \"${try(var.enforced_guardrail.system_prompts, "")}\" and \"${try(var.enforced_guardrail.messages, "")}\"."
  }

  validation {
    condition     = var.enforced_guardrail == null ? true : alltrue([for model in setunion(var.enforced_guardrail.included_models, var.enforced_guardrail.excluded_models) : can(regex("^[a-z0-9-]{1,63}[.][a-z0-9-]{1,63}(:[a-z0-9-]{1,63}){0,2}(/[a-z0-9]{12})?$", model))]) && length(setintersection(var.enforced_guardrail.included_models, var.enforced_guardrail.excluded_models)) == 0
    error_message = "enforced_guardrail included_models and excluded_models must be model IDs such as amazon.nova-lite-v1:0, and no model may be in both. Leave included_models empty for all models. Got ${jsonencode([try(var.enforced_guardrail.included_models, []), try(var.enforced_guardrail.excluded_models, [])])}."
  }
}

variable "manage_token_vault_key" {
  description = "Set the key of the token vault of AgentCore Identity in this Region, which keeps the access tokens of your agents: kms_key_arn with encryption customer_key, a key of AWS with aws_key. false leaves the vault alone, also after true: the key stays in use."
  type        = bool
  default     = false
  nullable    = false
}

variable "alarms" {
  description = "CloudWatch alarms for lost logs of invocation_logs, off by default. Keys are cloudwatch_delivery, s3_delivery and large_data_delivery, each only with its target. The threshold is the number of failures in 5 minutes, 1 by default. disabled skips single keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.alarms.create || var.invocation_logs.create
    error_message = "alarms watch the logs of invocation_logs and need invocation_logs.create = true."
  }

  validation {
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["cloudwatch_delivery", "s3_delivery", "large_data_delivery"])) == 0
    error_message = "alarms.thresholds and alarms.disabled take only cloudwatch_delivery, s3_delivery and large_data_delivery. Got ${join(", ", setunion(keys(var.alarms.thresholds), var.alarms.disabled))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold >= 1, false)])
    error_message = "alarms.thresholds are numbers of failures, 1 or more. Got ${jsonencode(var.alarms.thresholds)}."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be the ARN of a standard SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }
}
