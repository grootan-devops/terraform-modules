variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag. Lowercase letters, digits and single hyphens, starting with a letter."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.application))
    error_message = "application is \"${var.application}\". Allowed: lowercase letters, digits and single hyphens, starting with a letter and not ending with a hyphen (^[a-z][a-z0-9]*(-[a-z0-9]+)*$)."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>. Lowercase letters, digits and single hyphens. The gateway takes the rendered name, hash-truncated to 40 characters; the harness takes the same name with underscores, because AWS allows no hyphens there."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name))
    error_message = "name is \"${var.name}\". Allowed: lowercase letters, digits and single hyphens, not starting or ending with a hyphen (^[a-z0-9]+(-[a-z0-9]+)*$)."
  }

  # Alarm names are <rendered>-<key> (key up to 39 characters, limit 255) and the Name tag is limited to 256.
  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 200, so alarm names (<rendered>-<alarm key>) stay within 255 characters."
  }
}

variable "tags" {
  description = "Caller tags for every taggable resource, merged under the four mandatory tags (Application, Environment, Name, ManagedBy), which cannot be overridden. At most 46 entries; provider default_tags count against the same 50-tag limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 tags per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed, symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT) KMS key that encrypts the managed memory and the gateway. Required. The key must be in the caller's account, partition and Region; aliases and AWS managed keys are not accepted. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key id>). Aliases and AWS managed keys are not accepted. Got \"${var.kms_key_arn}\"."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN set as the permissions boundary of every role the module creates. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn is \"${coalesce(var.permissions_boundary_arn, "null")}\". Allowed: null or an IAM policy ARN arn:<partition>:iam::<aws or account>:policy/<path><name>."
  }
}

variable "model" {
  description = "The model the agent runs on. provider is bedrock (default), openai, gemini or litellm. id is the model ID; for bedrock also an inference profile ID or ARN (ai/bedrock inference_profile_arns). invoke_arns lists the ARNs the agent role may invoke: required for bedrock and for litellm ids that start with bedrock/ (ai/bedrock inference_profile_invoke_arns). api_key_arn is an AgentCore Identity API key credential provider ARN: required for openai and gemini, optional for litellm, rejected for bedrock. Never pass the key itself. api_format is converse_stream (default), responses or chat_completions for bedrock, and responses or chat_completions for openai. api_base is litellm only and top_k gemini only. additional_params is a JSON object passed to the provider."
  type = object({
    provider          = optional(string, "bedrock")
    id                = string
    invoke_arns       = optional(list(string), [])
    api_key_arn       = optional(string)
    api_format        = optional(string)
    api_base          = optional(string)
    max_tokens        = optional(number)
    temperature       = optional(number)
    top_p             = optional(number)
    top_k             = optional(number)
    additional_params = optional(string)
  })
  nullable = false

  validation {
    condition     = contains(["bedrock", "openai", "gemini", "litellm"], var.model.provider)
    error_message = "model.provider is \"${var.model.provider}\". Allowed values: bedrock, openai, gemini, litellm."
  }

  validation {
    condition     = length(trimspace(var.model.id)) > 0
    error_message = "model.id is empty. Allowed: a model ID, or for bedrock an inference profile ID or ARN."
  }

  validation {
    condition     = (length(var.model.invoke_arns) > 0) == (var.model.provider == "bedrock" || (var.model.provider == "litellm" && startswith(var.model.id, "bedrock/")))
    error_message = "model.invoke_arns has ${length(var.model.invoke_arns)} entries for provider ${var.model.provider} and id \"${var.model.id}\". Allowed: at least one for bedrock and for litellm ids that start with bedrock/; none otherwise."
  }

  validation {
    condition     = alltrue([for arn in var.model.invoke_arns : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]*:(:foundation-model|[0-9]{12}:(inference-profile|application-inference-profile|provisioned-model|imported-model|custom-model-deployment))/[A-Za-z0-9.:/-]+$", arn))])
    error_message = "model.invoke_arns is ${jsonencode(var.model.invoke_arns)}. Allowed: Bedrock foundation model, inference profile, provisioned, imported or custom model deployment ARNs, without wildcards."
  }

  validation {
    condition     = contains(["openai", "gemini"], var.model.provider) ? var.model.api_key_arn != null : (var.model.provider == "bedrock" ? var.model.api_key_arn == null : true)
    error_message = "model.api_key_arn is ${var.model.api_key_arn == null ? "null" : "set"} for provider ${var.model.provider}. Allowed: set for openai and gemini, null for bedrock (it uses the agent role), either for litellm."
  }

  # The message does not repeat the value: a caller might paste a real key here by mistake.
  validation {
    condition     = var.model.api_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:bedrock-agentcore:[a-z0-9-]+:[0-9]{12}:token-vault/default/apikeycredentialprovider/[A-Za-z0-9_-]+$", var.model.api_key_arn))
    error_message = "model.api_key_arn is not a credential provider ARN. Allowed: arn:<partition>:bedrock-agentcore:<region>:<account>:token-vault/default/apikeycredentialprovider/<name>. Do not pass the API key itself."
  }

  validation {
    condition     = var.model.api_format == null ? true : contains(lookup({ bedrock = ["converse_stream", "responses", "chat_completions"], openai = ["responses", "chat_completions"] }, var.model.provider, []), var.model.api_format)
    error_message = "model.api_format is \"${coalesce(var.model.api_format, "null")}\" for provider ${var.model.provider}. Allowed: null; converse_stream, responses or chat_completions for bedrock; responses or chat_completions for openai."
  }

  validation {
    condition     = var.model.api_base == null ? true : var.model.provider == "litellm" && startswith(var.model.api_base, "https://")
    error_message = "model.api_base is \"${coalesce(var.model.api_base, "null")}\" for provider ${var.model.provider}. Allowed: null, or an https:// URL with provider litellm."
  }

  validation {
    condition     = var.model.top_k == null ? true : var.model.provider == "gemini" && var.model.top_k >= 0 && var.model.top_k <= 500
    error_message = "model.top_k is ${coalesce(var.model.top_k, 0)} for provider ${var.model.provider}. Allowed: null, or 0 to 500 with provider gemini."
  }

  validation {
    condition = (
      (var.model.temperature == null ? true : var.model.temperature >= 0 && var.model.temperature <= 2) &&
      (var.model.top_p == null ? true : var.model.top_p >= 0 && var.model.top_p <= 1) &&
      (var.model.max_tokens == null ? true : var.model.max_tokens >= 1 && floor(var.model.max_tokens) == var.model.max_tokens)
    )
    error_message = "model has temperature = ${jsonencode(var.model.temperature)}, top_p = ${jsonencode(var.model.top_p)}, max_tokens = ${jsonencode(var.model.max_tokens)}. Allowed: null, or temperature 0 to 2, top_p 0 to 1 and max_tokens a whole number >= 1."
  }

  validation {
    condition     = var.model.additional_params == null ? true : can(keys(jsondecode(var.model.additional_params))) && !contains(try(keys(jsondecode(var.model.additional_params)), []), "guardrailConfig")
    error_message = "model.additional_params must be null or a JSON object without guardrailConfig. Set the guardrail through the guardrail input, which also grants its permissions."
  }
}

variable "guardrail" {
  description = "Bedrock guardrail applied to every model call, null (default) for none. arn and version come from ai/bedrock (arn, guardrail_version). kms_key_arn is the key the guardrail is encrypted with (ai/bedrock kms_key_arn); null when it uses an AWS owned key. trace is disabled (default), enabled or enabled_full; traces can hold the blocked text. Needs model.provider bedrock with api_format converse_stream."
  type = object({
    arn         = string
    version     = string
    kms_key_arn = optional(string)
    trace       = optional(string, "disabled")
  })
  default = null

  validation {
    condition     = var.guardrail == null ? true : var.model.provider == "bedrock" && coalesce(var.model.api_format, "converse_stream") == "converse_stream"
    error_message = "guardrail is set with model.provider ${var.model.provider} and api_format ${coalesce(var.model.api_format, "null")}. Allowed: provider bedrock with api_format converse_stream (or null). Other models would run without the guardrail."
  }

  validation {
    condition     = var.guardrail == null ? true : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+:[0-9]{12}:guardrail/[a-z0-9-]+$", var.guardrail.arn))
    error_message = "guardrail.arn is \"${try(var.guardrail.arn, "null")}\". Allowed: arn:<partition>:bedrock:<region>:<account>:guardrail/<id>."
  }

  validation {
    condition     = var.guardrail == null ? true : can(regex("^([1-9][0-9]{0,7}|DRAFT)$", var.guardrail.version))
    error_message = "guardrail.version is \"${try(coalesce(var.guardrail.version), "null")}\". Allowed: a published version number, or DRAFT for testing. With ai/bedrock set guardrail.create_version = true to publish one."
  }

  validation {
    condition     = try(var.guardrail.kms_key_arn, null) == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.guardrail.kms_key_arn))
    error_message = "guardrail.kms_key_arn is \"${try(coalesce(var.guardrail.kms_key_arn), "null")}\". Allowed: null or a KMS key ARN."
  }

  validation {
    condition     = var.guardrail == null ? true : contains(["disabled", "enabled", "enabled_full"], var.guardrail.trace)
    error_message = "guardrail.trace is \"${try(var.guardrail.trace, "null")}\". Allowed values: disabled, enabled, enabled_full."
  }
}

variable "system_prompt" {
  description = "System prompt of the agent. Required by AWS. It is stored in plan and state: no secrets."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.system_prompt)) > 0
    error_message = "system_prompt is empty. Allowed: a non-empty string."
  }
}

variable "allowed_tools" {
  description = "Tools the agent may use. The default, todo_write, only lets it keep a task plan. The module adds @gateway (every gateway tool) when gateway.create is true, unless an entry already starts with @gateway, for example @gateway/orders___get_order. Built-in tools: read, write, edit, shell, web_fetch, subagent, retrieve_context, todo_write. \"*\" allows all of them, including shell and file writes, and any tool AWS adds later."
  type        = list(string)
  default     = ["todo_write"]
  nullable    = false

  # An empty or missing list means "every recommended built-in tool" to AWS, shell included.
  validation {
    condition     = length(var.allowed_tools) > 0 && alltrue([for tool in var.allowed_tools : length(tool) >= 1 && length(tool) <= 64])
    error_message = "allowed_tools is ${jsonencode(var.allowed_tools)}. Allowed: at least one entry, each 1 to 64 characters. AWS treats an empty list as every built-in tool, including shell."
  }

  validation {
    condition     = var.gateway.create || alltrue([for tool in var.allowed_tools : !startswith(tool, "@gateway")])
    error_message = "allowed_tools names @gateway but gateway.create is false. Allowed: @gateway entries only with a gateway."
  }
}

variable "limits" {
  description = "Limits for one invocation; null leaves the AWS default. max_iterations is the number of agent loop turns, max_tokens the total output tokens and timeout_seconds the run time."
  type = object({
    max_iterations  = optional(number)
    max_tokens      = optional(number)
    timeout_seconds = optional(number)
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for value in values(var.limits) : value == null ? true : value >= 1 && floor(value) == value])
    error_message = "limits is ${jsonencode(var.limits)}. Allowed: null or whole numbers >= 1."
  }
}

variable "memory" {
  description = "Conversation memory. mode is managed (default: AWS creates a memory with the agent, encrypted with kms_key_arn), existing (use arn, a memory you own) or disabled. event_expiry_days (managed only, null leaves the AWS default) is how long raw events are kept."
  type = object({
    mode              = optional(string, "managed")
    arn               = optional(string)
    event_expiry_days = optional(number)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["managed", "existing", "disabled"], var.memory.mode)
    error_message = "memory.mode is \"${var.memory.mode}\". Allowed values: managed, existing, disabled."
  }

  validation {
    condition     = (var.memory.mode == "existing") == (var.memory.arn != null)
    error_message = "memory.arn is ${var.memory.arn == null ? "null" : "set"} with mode ${var.memory.mode}. Allowed: set with mode existing, null otherwise."
  }

  validation {
    condition     = var.memory.arn == null ? true : can(regex("^arn:aws[a-z-]*:bedrock-agentcore:[a-z0-9-]+:[0-9]{12}:memory/[A-Za-z0-9_-]+$", var.memory.arn))
    error_message = "memory.arn is \"${coalesce(var.memory.arn, "null")}\". Allowed: arn:<partition>:bedrock-agentcore:<region>:<account>:memory/<id>."
  }

  validation {
    condition     = var.memory.event_expiry_days == null ? true : var.memory.mode == "managed" && var.memory.event_expiry_days >= 3 && var.memory.event_expiry_days <= 365 && floor(var.memory.event_expiry_days) == var.memory.event_expiry_days
    error_message = "memory.event_expiry_days is ${coalesce(var.memory.event_expiry_days, 0)} with mode ${var.memory.mode}. Allowed: null, or a whole number from 3 to 365 with mode managed."
  }
}

variable "network" {
  description = "Where the agent runs. null (default) uses the AWS public network mode: outbound internet access and no inbound path. Set subnet_ids and security_group_ids to run it in your VPC. The VPC then needs endpoints for ecr.dkr, ecr.api, s3 and bedrock-runtime, or a NAT gateway, and the security groups need egress on TCP 443."
  type = object({
    subnet_ids         = list(string)
    security_group_ids = list(string)
  })
  default = null

  validation {
    condition     = var.network == null ? true : length(var.network.subnet_ids) >= 1 && alltrue([for id in var.network.subnet_ids : can(regex("^subnet-([0-9a-f]{8}|[0-9a-f]{17})$", id))])
    error_message = "network.subnet_ids is ${jsonencode(try(var.network.subnet_ids, null))}. Allowed: at least one subnet ID."
  }

  validation {
    condition     = var.network == null ? true : length(var.network.security_group_ids) >= 1 && alltrue([for id in var.network.security_group_ids : can(regex("^sg-([0-9a-f]{8}|[0-9a-f]{17})$", id))])
    error_message = "network.security_group_ids is ${jsonencode(try(var.network.security_group_ids, null))}. Allowed: at least one security group ID."
  }
}

variable "jwt_authorizer" {
  description = "How callers authenticate to the agent. null (default) means IAM: attach invoke_policy_json to the callers. Set it to accept OAuth tokens instead, for example from Cognito. discovery_url ends in /.well-known/openid-configuration. Set at least one of allowed_audience, allowed_clients and allowed_scopes; without one any token of the issuer would pass."
  type = object({
    discovery_url    = string
    allowed_audience = optional(set(string), [])
    allowed_clients  = optional(set(string), [])
    allowed_scopes   = optional(set(string), [])
  })
  default = null

  validation {
    condition     = var.jwt_authorizer == null ? true : can(regex("^https://.+/\\.well-known/openid-configuration$", var.jwt_authorizer.discovery_url))
    error_message = "jwt_authorizer.discovery_url is \"${try(var.jwt_authorizer.discovery_url, "null")}\". Allowed: an https:// URL that ends in /.well-known/openid-configuration."
  }

  validation {
    condition     = var.jwt_authorizer == null ? true : length(var.jwt_authorizer.allowed_audience) + length(var.jwt_authorizer.allowed_clients) + length(var.jwt_authorizer.allowed_scopes) > 0
    error_message = "jwt_authorizer sets no allowed_audience, allowed_clients or allowed_scopes. Allowed: at least one entry in one of them."
  }
}

variable "gateway" {
  description = "AgentCore gateway that gives the agent tools, off by default. create = true needs at least one target. lambda_targets (map of target name to function) exposes Lambda functions; this is how the agent queries a vector knowledge base from ai/bedrock (examples/complete has the function). Each function has tools, a map of tool name to description and flat properties of type string, number, integer or boolean. knowledge_bases (map of target name to knowledge base) connects Bedrock knowledge bases of type MANAGED only, without a function; tools are Retrieve (default) and AgenticRetrieveStream. The agent sees tools as <target>___<tool>. Descriptions tell the model when to use a tool."
  type = object({
    create      = optional(bool, false)
    description = optional(string)
    lambda_targets = optional(map(object({
      lambda_arn  = string
      description = optional(string)
      tools = map(object({
        description = string
        properties = optional(map(object({
          type        = optional(string, "string")
          description = string
          required    = optional(bool, false)
        })), {})
      }))
    })), {})
    knowledge_bases = optional(map(object({
      arn         = string
      description = string
      tools       = optional(set(string), ["Retrieve"])
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.gateway.create == (length(var.gateway.lambda_targets) + length(var.gateway.knowledge_bases) > 0)
    error_message = "gateway.create is ${var.gateway.create} with ${length(var.gateway.lambda_targets)} lambda_targets and ${length(var.gateway.knowledge_bases)} knowledge_bases. Allowed: create = true with at least one target, or create = false with none."
  }

  validation {
    condition     = alltrue([for key in concat(keys(var.gateway.lambda_targets), keys(var.gateway.knowledge_bases)) : can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", key)) && length(key) <= 40]) && length(setintersection(keys(var.gateway.lambda_targets), keys(var.gateway.knowledge_bases))) == 0
    error_message = "gateway target names are ${jsonencode(concat(keys(var.gateway.lambda_targets), keys(var.gateway.knowledge_bases)))}. Allowed: lowercase letters, digits and single hyphens, at most 40 characters, each used once across lambda_targets and knowledge_bases."
  }

  validation {
    condition     = alltrue([for description in concat([var.gateway.description], [for target in values(var.gateway.lambda_targets) : target.description], [for target in values(var.gateway.knowledge_bases) : target.description]) : description == null ? true : length(description) >= 1 && length(description) <= 200])
    error_message = "gateway.description and target descriptions must be 1 to 200 characters. Invalid targets: ${jsonencode([for key, description in merge({ for key, target in var.gateway.lambda_targets : key => target.description }, { for key, target in var.gateway.knowledge_bases : key => target.description }) : key if description == null ? false : !(length(description) >= 1 && length(description) <= 200)])}."
  }

  validation {
    condition     = alltrue([for target in values(var.gateway.lambda_targets) : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_-]+)?$", target.lambda_arn))])
    error_message = "gateway.lambda_targets lambda_arn is invalid: ${jsonencode({ for key, target in var.gateway.lambda_targets : key => target.lambda_arn if !can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_-]+)?$", target.lambda_arn)) })}. Allowed: a Lambda function, version or alias ARN."
  }

  validation {
    condition     = alltrue([for target in values(var.gateway.lambda_targets) : length(target.tools) > 0 && alltrue([for name, tool in target.tools : can(regex("^[A-Za-z][A-Za-z0-9_-]{0,63}$", name)) && length(trimspace(tool.description)) > 0])])
    error_message = "gateway.lambda_targets tools are invalid for ${jsonencode([for key, target in var.gateway.lambda_targets : key if !(length(target.tools) > 0 && alltrue([for name, tool in target.tools : can(regex("^[A-Za-z][A-Za-z0-9_-]{0,63}$", name)) && length(trimspace(tool.description)) > 0]))])}. Allowed: at least one tool; names start with a letter and hold letters, digits, hyphens and underscores (at most 64 characters); descriptions are not empty."
  }

  validation {
    condition     = alltrue(flatten([for target in values(var.gateway.lambda_targets) : [for tool in values(target.tools) : [for property in values(tool.properties) : contains(["string", "number", "integer", "boolean"], property.type)]]]))
    error_message = "gateway.lambda_targets property types are invalid: ${jsonencode(distinct(flatten([for target in values(var.gateway.lambda_targets) : [for tool in values(target.tools) : [for property in values(tool.properties) : property.type if !contains(["string", "number", "integer", "boolean"], property.type)]]])))}. Allowed: string, number, integer, boolean."
  }

  validation {
    condition     = alltrue([for target in values(var.gateway.knowledge_bases) : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+:[0-9]{12}:knowledge-base/[A-Za-z0-9]+$", target.arn))])
    error_message = "gateway.knowledge_bases arn is invalid: ${jsonencode({ for key, target in var.gateway.knowledge_bases : key => target.arn if !can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+:[0-9]{12}:knowledge-base/[A-Za-z0-9]+$", target.arn)) })}. Allowed: arn:<partition>:bedrock:<region>:<account>:knowledge-base/<id>."
  }

  validation {
    condition     = alltrue([for target in values(var.gateway.knowledge_bases) : length(target.tools) > 0 && length(setsubtract(target.tools, ["Retrieve", "AgenticRetrieveStream"])) == 0])
    error_message = "gateway.knowledge_bases tools are invalid: ${jsonencode({ for key, target in var.gateway.knowledge_bases : key => target.tools })}. Allowed: one or both of Retrieve, AgenticRetrieveStream."
  }
}

variable "alarms" {
  description = "CloudWatch alarms on the gateway, off by default; they need gateway.create. disabled skips an alarm key; thresholds overrides a threshold. system_errors (5) and throttles (1) have defaults; user_errors and latency need a threshold. sns_topic_arn receives alarm and OK notifications."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.alarms.create || var.gateway.create
    error_message = "alarms.create is true but gateway.create is false. Allowed: alarms only with a gateway, because every alarm watches it."
  }

  validation {
    condition     = alltrue([for key in setunion(keys(var.alarms.thresholds), var.alarms.disabled) : contains(keys(local.alarm_catalogue), key)])
    error_message = "alarms.thresholds or alarms.disabled holds unknown keys: ${jsonencode([for key in setunion(keys(var.alarms.thresholds), var.alarms.disabled) : key if !contains(keys(local.alarm_catalogue), key)])}. Allowed: ${join(", ", keys(local.alarm_catalogue))}."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : value >= 0])
    error_message = "alarms.thresholds values must be >= 0. Negative: ${jsonencode([for key, value in var.alarms.thresholds : key if value < 0])}."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN (arn:<partition>:sns:<region>:<account>:<topic>)."
  }
}
