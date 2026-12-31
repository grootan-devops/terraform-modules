variable "application" {
  description = "First part of every name, <application>-<environment>-<name>. Changing it makes a new agent."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.application))
    error_message = "application takes lowercase letters, digits and single hyphens, and starts with a letter. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. Changes no default. Changing it makes a new agent."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name. Changing it makes a new agent."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name))
    error_message = "name takes lowercase letters, digits and single hyphens. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Extra tags, at most 46. Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags takes at most 46 entries: AWS allows 50 and this module adds 4. Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : try(can(regex("^[a-zA-Z0-9 ._:/=+@-]{1,128}$", key)) && !startswith(lower(key), "aws:") && can(regex("^[a-zA-Z0-9 ._:/=+@-]{0,256}$", value)), false)])
    error_message = "tags keys take 1 to 128 and values 0 to 256 letters, digits, spaces and . _ : / = + @ -, and keys must not start with aws:. Invalid keys: ${join(", ", [for key, value in var.tags : key if !try(can(regex("^[a-zA-Z0-9 ._:/=+@-]{1,128}$", key)) && !startswith(lower(key), "aws:") && can(regex("^[a-zA-Z0-9 ._:/=+@-]{0,256}$", value)), false)])}."
  }
}

variable "agent_name" {
  description = "Own name of the agent, when <application>_<environment>_<name> is too long for AWS: at most 40 characters for a harness and 48 for a runtime. Letters, digits and _. Changing it makes a new agent."
  type        = string
  default     = null

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9_]*$", coalesce(var.agent_name, "a"))) && length(coalesce(var.agent_name, replace("${var.application}-${var.environment}-${var.name}", "-", "_"))) <= (var.type == "harness" ? 40 : 48)
    error_message = "The name of the agent is \"${coalesce(var.agent_name, replace("${var.application}-${var.environment}-${var.name}", "-", "_"))}\", ${length(coalesce(var.agent_name, replace("${var.application}-${var.environment}-${var.name}", "-", "_")))} characters. Allowed: letters, digits and _, a letter first, at most 40 characters for a harness and 48 for a runtime. Set agent_name."
  }
}

variable "type" {
  description = "harness: AWS runs the agent, you give a model, a prompt and tools. runtime: AWS runs your own code. Changing it makes a new agent, the memory stays."
  type        = string
  default     = "harness"
  nullable    = false

  validation {
    condition     = contains(["harness", "runtime"], var.type)
    error_message = "type must be harness or runtime. Got \"${var.type}\"."
  }

  validation {
    condition     = var.type != "harness" || (var.model != null && var.system_prompt != null && var.runtime == null)
    error_message = "type harness needs model and system_prompt, and does not take runtime."
  }

  validation {
    condition     = var.type != "runtime" || var.runtime != null
    error_message = "type runtime needs runtime, with image_uri or code."
  }

  validation {
    condition = var.type != "runtime" || !anytrue([
      var.system_prompt != null, var.tools.builtin != null, var.tools.gateway != null, length(var.functions) > 0, var.skills != null,
      var.container != null, var.limits.max_iterations != null, var.limits.max_tokens != null, var.limits.timeout_seconds != null,
    ])
    error_message = "With type runtime your code does this itself, so these inputs must stay empty: ${join(", ", [for name, used in {
      system_prompt            = var.system_prompt != null
      tools                    = var.tools.builtin != null || var.tools.gateway != null
      functions                = length(var.functions) > 0
      skills                   = var.skills != null
      container                = var.container != null
      "limits.max_iterations"  = var.limits.max_iterations != null
      "limits.max_tokens"      = var.limits.max_tokens != null
      "limits.timeout_seconds" = var.limits.timeout_seconds != null
    } : name if used])}."
  }

  validation {
    condition = var.type != "runtime" || var.model == null ? true : alltrue([
      for value in [var.model.api_base, var.model.api_format, var.model.max_tokens, var.model.temperature, var.model.top_p, var.model.top_k, var.model.additional_params] : value == null
    ])
    error_message = "With type runtime your code calls the model, so model takes only provider, id, invoke_arns and api_key."
  }

  validation {
    condition = var.jwt == null || var.type != "harness" ? true : endswith(var.jwt.discovery_url, "/.well-known/openid-configuration") && alltrue([
      for name, claim in var.jwt.claims : !strcontains(name, "-") && alltrue([for value in concat(claim.value == null ? [] : [claim.value], tolist(claim.any_of)) : !strcontains(value, ":")])
    ])
    error_message = "For a harness CloudFormation takes only a jwt.discovery_url that ends with /.well-known/openid-configuration, names of claims without -, and values without a colon. Use type runtime for the others. Got \"${try(var.jwt.discovery_url, "")}\" and ${jsonencode(try(var.jwt.claims, {}))}."
  }
}

variable "model" {
  description = "The model. provider is bedrock, openai, gemini or litellm. invoke_arns are the ARNs that the role may call, from model_invoke_arns of ai/bedrock; empty works them out from a model or profile ID. The other fields are only for a harness. The README has every field."
  type = object({
    provider          = optional(string, "bedrock")
    id                = string
    invoke_arns       = optional(list(string), [])
    api_key           = optional(object({ secret_arn = string, json_key = optional(string, "api_key"), kms_key_arn = optional(string) }))
    api_base          = optional(string)
    api_format        = optional(string)
    max_tokens        = optional(number)
    temperature       = optional(number)
    top_p             = optional(number)
    top_k             = optional(number)
    additional_params = optional(string)
  })
  default = null

  validation {
    condition     = var.model == null ? true : contains(["bedrock", "openai", "gemini", "litellm"], var.model.provider) && can(regex("^\\S+$", var.model.id))
    error_message = "model.provider must be bedrock, openai, gemini or litellm, and model.id must not be empty or have spaces. Got \"${try(var.model.provider, "")}\" and \"${try(var.model.id, "")}\"."
  }

  validation {
    condition     = var.model == null ? true : (contains(["openai", "gemini"], var.model.provider) ? var.model.api_key != null : var.model.provider == "litellm" || var.model.api_key == null)
    error_message = "model.api_key is required for openai and gemini, and not allowed for bedrock, which uses the role. provider is \"${try(var.model.provider, "")}\"."
  }

  validation {
    condition     = var.model == null ? true : length(var.model.invoke_arns) > 0 || !can(regex("^(bedrock/)?arn:", var.model.id)) || !contains(["bedrock", "litellm"], var.model.provider)
    error_message = "model.id is an ARN, so model.invoke_arns is required. Take both from ai/bedrock: model_arns and model_invoke_arns."
  }

  validation {
    condition     = var.model == null ? true : alltrue([for arn in var.model.invoke_arns : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9*-]*:([0-9]{12})?:[a-z-]+/.+$", arn))])
    error_message = "model.invoke_arns must be ARNs of Bedrock models or inference profiles. Got ${jsonencode(try(var.model.invoke_arns, []))}."
  }

  validation {
    condition     = var.model == null ? true : var.model.api_format == null || contains(lookup({ bedrock = ["converse_stream", "responses", "chat_completions"], openai = ["responses", "chat_completions"] }, var.model.provider, []), coalesce(var.model.api_format, "none"))
    error_message = "model.api_format is converse_stream, responses or chat_completions for bedrock, responses or chat_completions for openai, and empty for the others. Got \"${try(coalesce(var.model.api_format), "")}\"."
  }

  validation {
    condition     = var.model == null ? true : (var.model.api_base == null || (var.model.provider == "litellm" && can(regex("^https://[^@\\s]+$", var.model.api_base)))) && (var.model.top_k == null || var.model.provider == "gemini")
    error_message = "model.api_base is an https address and works only with litellm, and model.top_k works only with gemini."
  }

  validation {
    condition = var.model == null ? true : (
      coalesce(var.model.max_tokens, 1) >= 1 && floor(coalesce(var.model.max_tokens, 1)) == coalesce(var.model.max_tokens, 1)
      && coalesce(var.model.temperature, 0) >= 0 && coalesce(var.model.temperature, 0) <= 2
      && coalesce(var.model.top_p, 0) >= 0 && coalesce(var.model.top_p, 0) <= 1
      && coalesce(var.model.top_k, 0) >= 0 && coalesce(var.model.top_k, 0) <= 500
    )
    error_message = "model.max_tokens must be a whole number from 1, temperature 0 to 2, top_p 0 to 1 and top_k 0 to 500."
  }

  validation {
    condition     = var.model == null ? true : var.model.additional_params == null || (can(keys(jsondecode(var.model.additional_params))) && !can(jsondecode(var.model.additional_params).guardrailConfig))
    error_message = "model.additional_params must be a JSON object, made with jsonencode, and without guardrailConfig: use the input guardrail."
  }

  validation {
    condition     = try(var.model.api_key, null) == null ? true : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", var.model.api_key.secret_arn)) && length(var.model.api_key.json_key) >= 1 && length(var.model.api_key.json_key) <= 128 && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", coalesce(var.model.api_key.kms_key_arn, "arn:aws:kms:eu-central-1:111122223333:key/a")))
    error_message = "model.api_key needs the ARN of a secret in Secrets Manager, never the key itself. json_key takes 1 to 128 characters, and kms_key_arn is the ARN of a KMS key."
  }
}

variable "guardrail" {
  description = "A Bedrock guardrail, from ai/bedrock: arn, version, and kms_key_arn when it has a key. A harness checks each model call with it. A runtime gets it as AGENT_GUARDRAIL_ARN and AGENT_GUARDRAIL_VERSION and must use it in the code. trace is enabled or disabled."
  type = object({
    arn         = string
    version     = string
    kms_key_arn = optional(string)
    trace       = optional(string, "disabled")
  })
  default = null

  validation {
    condition     = var.guardrail == null ? true : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+:[0-9]{12}:guardrail/[a-z0-9]+$", var.guardrail.arn)) && can(regex("^([1-9][0-9]{0,7}|DRAFT)$", var.guardrail.version)) && contains(["enabled", "disabled"], var.guardrail.trace)
    error_message = "guardrail needs the ARN of a guardrail, a version number or DRAFT, and trace enabled or disabled. Got ${jsonencode(var.guardrail)}."
  }

  validation {
    condition     = var.guardrail == null || var.type == "runtime" ? true : try(var.model.provider == "bedrock" && coalesce(var.model.api_format, "converse_stream") == "converse_stream", false)
    error_message = "guardrail works in a harness only with model.provider bedrock and api_format converse_stream. With other models it would be ignored."
  }
}

variable "system_prompt" {
  description = "What the agent is and how it works. Required for a harness. It is in the Terraform state: no secrets."
  type        = string
  default     = null

  validation {
    condition     = var.system_prompt == null ? true : length(trimspace(var.system_prompt)) > 0
    error_message = "system_prompt must not be empty."
  }
}

variable "tools" {
  description = "What a harness may use. builtin: tools of AWS, only todo_write by default; others are shell, read, write, edit, web_fetch, retrieve_context and subagent. gateway: names or patterns of tools of the own gateway, such as orders___*; empty allows all of them."
  type = object({
    builtin = optional(set(string))
    gateway = optional(set(string))
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.tools.builtin == null ? true : length(var.tools.builtin) > 0 && alltrue([for tool in var.tools.builtin : can(regex("^[a-z][a-z_]{0,62}$", tool))])
    error_message = "tools.builtin needs at least one name, such as todo_write, and takes no patterns: name each tool. An empty list or * would let AWS choose. Got ${jsonencode(var.tools.builtin)}."
  }

  validation {
    condition     = var.tools.gateway == null ? true : var.gateway != null && length(var.tools.gateway) > 0 && alltrue([for tool in var.tools.gateway : can(regex("^[a-zA-Z0-9_*?.-]{1,55}$", tool))])
    error_message = "tools.gateway needs gateway, and names or patterns of 1 to 55 letters, digits and _ - . * ?. Got ${jsonencode(var.tools.gateway)}."
  }
}

variable "functions" {
  description = "Functions that your own app runs, such as an approval, by name. The agent stops and gives the call to your app. parameters is a JSON schema, made with jsonencode. Only for a harness."
  type = map(object({
    description = string
    parameters  = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, function in var.functions : try(can(regex("^[a-zA-Z0-9_-]{1,63}$", name)) && length(function.description) >= 1 && length(function.description) <= 4096 && can(keys(jsondecode(function.parameters))), false)])
    error_message = "functions names take 1 to 63 letters, digits, _ and -, description 1 to 4096 characters, and parameters is a JSON schema made with jsonencode. Invalid: ${join(", ", [for name, function in var.functions : name if !try(can(regex("^[a-zA-Z0-9_-]{1,63}$", name)) && length(function.description) >= 1 && length(function.description) <= 4096 && can(keys(jsondecode(function.parameters))), false)])}."
  }
}

variable "skills" {
  description = "Skills of a harness: folders with a SKILL.md. aws: patterns of skills of AWS. s3: a bucket and a prefix that ends with /. git: an https repository, with a token from api_keys if it is private. paths: folders in your image, or made with InvokeAgentRuntimeCommand before the first call of a session."
  type = object({
    aws   = optional(set(string), [])
    s3    = optional(map(object({ bucket = string, prefix = string, kms_key_arn = optional(string) })), {})
    git   = optional(map(object({ url = string, path = optional(string), api_key = optional(string), username = optional(string) })), {})
    paths = optional(set(string), [])
  })
  default = null

  validation {
    condition     = var.skills == null ? true : length(var.skills.aws) + length(var.skills.s3) + length(var.skills.git) + length(var.skills.paths) > 0
    error_message = "skills needs at least one entry in aws, s3, git or paths. Leave it out for no skills."
  }

  validation {
    condition     = var.skills == null ? true : alltrue([for skill in values(var.skills.s3) : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", skill.bucket)) && can(regex("^[^/*?].*/$", skill.prefix))])
    error_message = "skills.s3 needs a bucket name and a prefix that ends with / and does not start with it. Got ${jsonencode({ for label, skill in try(var.skills.s3, {}) : label => "${skill.bucket}/${skill.prefix}" })}."
  }

  validation {
    condition     = var.skills == null ? true : alltrue([for skill in values(var.skills.git) : can(regex("^https://[^#@\\s]+$", skill.url)) && (skill.api_key == null ? skill.username == null : contains(keys(var.api_keys), skill.api_key))])
    error_message = "skills.git needs an https address without a name or password in it. api_key is a label of api_keys, and username needs api_key. Labels of api_keys: ${join(", ", keys(var.api_keys))}."
  }

  validation {
    condition     = var.skills == null ? true : alltrue([for path in var.skills.aws : can(regex("^[^/]", path)) && !strcontains(path, "..")])
    error_message = "skills.aws takes patterns such as core-skills/*, without a leading / and without \"..\"."
  }
}

variable "container" {
  description = "Own image for a harness, when the agent needs more programs: linux/arm64, from ECR. AWS does not run its start command."
  type = object({
    image_uri = string
  })
  default = null

  validation {
    condition     = var.container == null ? true : can(regex("^([0-9]{12}\\.dkr\\.ecr\\.[a-z0-9-]+\\.amazonaws\\.com(\\.cn)?|public\\.ecr\\.aws)/[a-z0-9][a-z0-9._/-]*(:[^:@]{1,300}(@sha256:[0-9a-f]{64})?|@sha256:[0-9a-f]{64})$", var.container.image_uri))
    error_message = "container.image_uri must be an image in ECR or public.ecr.aws, with a tag, a digest or both. Got \"${try(var.container.image_uri, "")}\"."
  }
}

variable "runtime" {
  description = "Your own agent code: image_uri (ECR, linux/arm64) or code (a zip in S3). protocol is http, mcp, a2a or agui. request_headers are headers of the caller that your code may read. The README has the variables that your code gets."
  type = object({
    image_uri       = optional(string)
    code            = optional(object({ bucket = string, prefix = string, version_id = optional(string), entry_point = list(string), runtime = string }))
    protocol        = optional(string, "http")
    request_headers = optional(set(string), [])
  })
  default = null

  validation {
    condition     = var.runtime == null ? true : (var.runtime.image_uri == null) != (var.runtime.code == null)
    error_message = "runtime needs exactly one of image_uri and code."
  }

  validation {
    condition     = try(var.runtime.image_uri, null) == null ? true : can(regex("^[0-9]{12}\\.dkr\\.ecr\\.[a-z0-9-]+\\.amazonaws\\.com(\\.cn)?/[a-z0-9][a-z0-9._/-]*(:[^:@]{1,300}(@sha256:[0-9a-f]{64})?|@sha256:[0-9a-f]{64})$", var.runtime.image_uri))
    error_message = "runtime.image_uri must be an image in a private ECR repository, with a tag, a digest or both. Got \"${try(coalesce(var.runtime.image_uri), "")}\"."
  }

  validation {
    condition     = try(var.runtime.code, null) == null ? true : contains(["PYTHON_3_12", "PYTHON_3_13", "PYTHON_3_14"], var.runtime.code.runtime) && contains([1, 2], length(var.runtime.code.entry_point)) && alltrue([for part in var.runtime.code.entry_point : length(part) >= 1 && length(part) <= 128]) && length(var.runtime.code.prefix) >= 1
    error_message = "runtime.code.runtime must be PYTHON_3_12, PYTHON_3_13 or PYTHON_3_14: AWS ends the others, use an image for Node.js. entry_point takes one or two parts, such as [\"main.py\"]. prefix is the key of the zip. Got ${jsonencode(try(var.runtime.code, null))}."
  }

  validation {
    condition     = var.runtime == null ? true : contains(["http", "mcp", "a2a", "agui"], var.runtime.protocol)
    error_message = "runtime.protocol must be http, mcp, a2a or agui. Got \"${try(var.runtime.protocol, "")}\"."
  }

  validation {
    condition = var.runtime == null ? true : length(var.runtime.request_headers) <= 20 && alltrue([
      for header in var.runtime.request_headers : can(regex("^[a-zA-Z0-9_-]{1,256}$", header)) && !startswith(lower(header), "x-amz-")
      && (!startswith(lower(header), "x-amzn-") || startswith(lower(header), "x-amzn-bedrock-agentcore-runtime-custom-"))
      && (lower(header) != "authorization" || var.jwt != null) && !contains(local.restricted_headers, lower(header))
    ])
    error_message = "runtime.request_headers takes at most 20 names with letters, digits, _ and -. Names with x-amz- and x-amzn- belong to AWS, except X-Amzn-Bedrock-AgentCore-Runtime-Custom-. Authorization needs jwt. AWS keeps standard headers such as User-Agent, Cookie, Origin and X-Forwarded-For to itself. Got ${jsonencode(try(var.runtime.request_headers, []))}."
  }
}

variable "environment_variables" {
  description = "Settings for your image or code. They are in the Terraform state: no secrets, use api_keys. Names that start with AGENT_ belong to this module. AWS takes 4 KB for all together, with those of the module."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.environment_variables) <= 30 && alltrue([for name, value in var.environment_variables : try(can(regex("^[a-zA-Z_][a-zA-Z0-9_]{0,99}$", name)) && !startswith(name, "AGENT_"), false)]) && try(sum([for name, value in merge(var.environment_variables, { AGENT_NAME = local.agent_name }) : length(name) + length(value)]) <= 4096, false)
    error_message = "environment_variables takes at most 30 names with letters, digits and _, not starting with AGENT_, and no null. All names and values together, with AGENT_NAME, have at most 4096 characters. Got ${join(", ", keys(var.environment_variables))}."
  }
}

variable "limits" {
  description = "Limits against long and expensive runs. idle_seconds (900) and max_lifetime_seconds (28800) are for each session. max_iterations (75), timeout_seconds (3600) and max_tokens are for each call of a harness. max_tokens has no default, and AWS keeps the last value when you remove it."
  type = object({
    idle_seconds         = optional(number, 900)
    max_lifetime_seconds = optional(number, 28800)
    max_iterations       = optional(number)
    timeout_seconds      = optional(number)
    max_tokens           = optional(number)
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for value in [var.limits.idle_seconds, var.limits.max_lifetime_seconds] : value >= 60 && value <= 28800 && floor(value) == value]) && var.limits.idle_seconds <= var.limits.max_lifetime_seconds
    error_message = "limits.idle_seconds and max_lifetime_seconds must be whole numbers from 60 to 28800, and idle_seconds not above max_lifetime_seconds. Got ${var.limits.idle_seconds} and ${var.limits.max_lifetime_seconds}."
  }

  validation {
    condition     = alltrue([for value in [var.limits.max_iterations, var.limits.timeout_seconds, var.limits.max_tokens] : value == null ? true : value >= 1 && floor(value) == value])
    error_message = "limits.max_iterations, timeout_seconds and max_tokens must be whole numbers from 1. Got ${jsonencode(var.limits)}."
  }
}

variable "network" {
  description = "Runs the agent in your VPC. Subnets in two zones or more, in zones that AgentCore supports, and your own security groups. The module opens no port. Null uses the network of AWS."
  type = object({
    subnet_ids         = set(string)
    security_group_ids = set(string)
  })
  default = null

  validation {
    condition     = var.network == null ? true : length(var.network.subnet_ids) >= 2 && length(var.network.subnet_ids) <= 16 && length(var.network.security_group_ids) >= 1 && length(var.network.security_group_ids) <= 16
    error_message = "network needs 2 to 16 subnet_ids, in more than one zone, and 1 to 16 security_group_ids."
  }

  validation {
    condition     = var.network == null ? true : alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]) && alltrue([for id in var.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "network takes IDs such as subnet-0123456789abcdef0 and sg-0123456789abcdef0."
  }
}

variable "jwt" {
  description = "Callers show a token of your login service in place of IAM. Give at least one of audiences, clients, scopes and claims: the name of a claim with value for an exact match, or any_of for a claim that is a list. In this module turning it on or off makes a new agent."
  type = object({
    discovery_url = string
    audiences     = optional(set(string), [])
    clients       = optional(set(string), [])
    scopes        = optional(set(string), [])
    claims = optional(map(object({
      value  = optional(string)
      any_of = optional(set(string), [])
    })), {})
  })
  default = null

  validation {
    condition     = var.jwt == null ? true : can(regex("^https://[^\\s?#]+/\\.well-known/(openid-configuration|oauth-authorization-server)(/[^\\s?#]+)?$", var.jwt.discovery_url))
    error_message = "jwt.discovery_url must start with https:// and contain /.well-known/openid-configuration or /.well-known/oauth-authorization-server. Got \"${try(var.jwt.discovery_url, "")}\"."
  }

  validation {
    condition     = var.jwt == null ? true : length(var.jwt.audiences) + length(var.jwt.clients) + length(var.jwt.scopes) + length(var.jwt.claims) > 0
    error_message = "jwt needs audiences, clients, scopes or claims. Without them every token of the login service would work."
  }

  validation {
    condition = var.jwt == null ? true : alltrue([
      for name, claim in var.jwt.claims : can(regex("^[A-Za-z0-9_.:-]{1,255}$", name)) && (claim.value != null) != (length(claim.any_of) > 0)
      && alltrue([for value in concat(claim.value == null ? [] : [claim.value], tolist(claim.any_of)) : can(regex("^[A-Za-z0-9_.:-]{1,255}$", value))])
    ])
    error_message = "jwt.claims needs exactly one of value and any_of for each claim. Names and values take 1 to 255 letters, digits and _ . : -. Got ${jsonencode(try(var.jwt.claims, {}))}."
  }
}

variable "api_keys" {
  description = "API keys for MCP servers, private git skills and your code, by label. Each is a secret of yours in Secrets Manager: the module never reads the value. json_key is the name of the key inside the secret. kms_key_arn is the key of the secret, when it has its own."
  type = map(object({
    secret_arn  = string
    json_key    = optional(string, "api_key")
    kms_key_arn = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.api_keys) : can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && length("${var.application}-${var.environment}-${var.name}-agent-${label}") <= 128]) && !contains(keys(var.api_keys), "model")
    error_message = "api_keys labels take lowercase letters, digits and single hyphens. The name with the label takes at most 128 characters, and the label model belongs to model.api_key. Got ${join(", ", keys(var.api_keys))}."
  }

  validation {
    condition = alltrue([
      for key in values(var.api_keys) :
      can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", key.secret_arn)) && length(key.json_key) >= 1 && length(key.json_key) <= 128
      && (key.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", key.kms_key_arn)))
    ])
    error_message = "api_keys need the ARN of a secret in Secrets Manager, never the key itself. json_key takes 1 to 128 characters, and kms_key_arn is the ARN of a KMS key."
  }
}

variable "gateway" {
  description = "Turns on a gateway of its own for this agent: tools from Lambda, OpenAPI, MCP servers, knowledge bases and others behind one address. The fields are the inputs of ai/agentcore/gateway with the same names, see its README. It takes only IAM, and only protocol mcp. Null is off."
  type = object({
    targets = map(object({
      description = optional(string)
      lambda = optional(object({
        arn = string
        tools = optional(map(object({
          description   = string
          input_schema  = optional(string)
          output_schema = optional(string)
        })))
        s3 = optional(object({ uri = string, bucket_owner = optional(string), kms_key_arn = optional(string) }))
      }))
      openapi = optional(object({
        schema = optional(string)
        s3     = optional(object({ uri = string, bucket_owner = optional(string), kms_key_arn = optional(string) }))
      }))
      smithy = optional(object({
        schema    = optional(string)
        actions   = optional(set(string))
        resources = optional(list(string))
        s3        = optional(object({ uri = string, bucket_owner = optional(string), kms_key_arn = optional(string) }))
      }))
      api_gateway = optional(object({
        rest_api_id = string
        stage       = string
        methods     = map(set(string))
        tool_names  = optional(map(object({ path = string, method = string, description = optional(string) })))
      }))
      mcp_server = optional(object({
        url         = string
        live_list   = optional(bool)
        tool_schema = optional(string)
        s3          = optional(object({ uri = string, bucket_owner = optional(string), kms_key_arn = optional(string) }))
      }))
      knowledge_base = optional(object({
        arn          = string
        description  = optional(string)
        results      = optional(number)
        rerank       = optional(bool)
        user_context = optional(bool)
        agentic      = optional(object({ max_steps = optional(number), answer = optional(bool) }))
      }))
      web_search = optional(object({
        include_domains = optional(set(string))
        exclude_domains = optional(set(string))
      }))
      login = optional(object({
        type          = optional(string)
        label         = optional(string)
        header        = optional(string)
        query         = optional(string)
        prefix        = optional(string)
        scopes        = optional(set(string))
        grant         = optional(string)
        return_url    = optional(string)
        parameters    = optional(map(string))
        service       = optional(string)
        region        = optional(string)
        resource_arns = optional(list(string))
      }))
      forward = optional(object({
        request_headers  = optional(set(string))
        response_headers = optional(set(string))
        query_parameters = optional(set(string))
      }))
      private_network = optional(object({
        vpc_id                     = optional(string)
        subnet_ids                 = optional(set(string))
        security_group_ids         = optional(set(string))
        ip_address_type            = optional(string)
        routing_domain             = optional(string)
        resource_configuration_arn = optional(string)
      }))
    }))
    api_keys = optional(map(object({ secret_arn = string, json_key = optional(string), kms_key_arn = optional(string) })))
    oauth_clients = optional(map(object({
      client_id             = string
      secret_arn            = string
      json_key              = optional(string)
      client_authentication = optional(string)
      kms_key_arn           = optional(string)
      discovery_url         = optional(string)
      endpoints             = optional(object({ issuer = string, authorization = string, token = string }))
      token_exchange        = optional(object({ grant = optional(string), actor_token = optional(string), actor_scopes = optional(set(string)) }))
    })))
    mcp = optional(object({
      instructions            = optional(string)
      tool_search             = optional(bool)
      versions                = optional(set(string))
      streaming               = optional(bool)
      session_timeout_seconds = optional(number)
    }))
    policies      = optional(map(string))
    policy_mode   = optional(string)
    policy_checks = optional(string)
    rate_limits = optional(map(object({
      description = optional(string)
      by          = list(string)
      limits = list(object({
        match               = optional(map(string))
        requests_per_second = optional(number)
        requests_per_minute = optional(number)
        connections         = optional(number)
      }))
    })))
    interceptors = optional(object({
      request  = optional(object({ function_arn = string, pass_headers = optional(bool) }))
      response = optional(object({ function_arn = string, pass_headers = optional(bool) }))
    }))
    gateway_name        = optional(string)
    error_details       = optional(bool)
    role                = optional(object({ arn = string }))
    managed_policy_arns = optional(list(string))
    logs                = optional(object({ create = optional(bool), retention_in_days = optional(number) }))
    traces              = optional(bool)
    alarms = optional(object({
      create        = optional(bool)
      sns_topic_arn = optional(string)
      disabled      = optional(set(string))
      thresholds    = optional(map(number))
    }))
  })
  default = null

  validation {
    condition     = var.gateway == null ? true : length(var.gateway.targets) > 0
    error_message = "gateway.targets needs at least one target. Leave gateway out for no gateway."
  }
}

variable "gateways" {
  description = "Gateways that exist already, by label, also of another account that shares them with this agent. They must take IAM. tools allows only some tools of a harness, by name or pattern; empty allows all of them."
  type = map(object({
    arn   = string
    tools = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for gateway in values(var.gateways) : can(regex("^arn:aws[a-z-]*:bedrock-agentcore:[a-z0-9-]+:[0-9]{12}:gateway/[a-zA-Z0-9-]+$", gateway.arn))])
    error_message = "gateways[*].arn must be the ARN of an AgentCore gateway. Got ${jsonencode({ for label, gateway in var.gateways : label => gateway.arn })}."
  }

  validation {
    condition = alltrue([
      for label in concat(keys(var.gateways), keys(var.mcp_servers)) : can(regex("^[a-zA-Z0-9_-]{1,63}$", label)) && !contains(["gateway", "browser", "code_interpreter"], label)
    ]) && length(distinct(concat(keys(var.gateways), keys(var.mcp_servers), keys(var.functions)))) == length(var.gateways) + length(var.mcp_servers) + length(var.functions)
    error_message = "Labels of gateways, mcp_servers and functions are names of tools: 1 to 63 letters, digits, _ and -, each only once, and not gateway, browser or code_interpreter. Got ${join(", ", concat(keys(var.gateways), keys(var.mcp_servers), keys(var.functions)))}."
  }

  validation {
    condition     = alltrue(flatten([for label, entry in merge(var.gateways, var.mcp_servers) : [for tool in entry.tools : can(regex("^[a-zA-Z0-9_*?.-]+$", tool)) && length("@${label}/${tool}") <= 64]]))
    error_message = "tools of gateways and mcp_servers take names or patterns with letters, digits and _ - . * ?, and @<label>/<tool> at most 64 characters. Use a shorter pattern such as orders___*."
  }
}

variable "mcp_servers" {
  description = "MCP servers by address, by label. headers: name of a header to a label of api_keys; the secret holds the whole value, such as Bearer abc. tools allows only some tools of a harness, by name or pattern; empty allows all of them."
  type = map(object({
    url     = string
    headers = optional(map(string), {})
    tools   = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for server in values(var.mcp_servers) : can(regex("^https://[^@\\s]+$", server.url))])
    error_message = "mcp_servers[*].url must start with https:// and must not have a name or password in it. Invalid: ${join(", ", [for label, server in var.mcp_servers : label if !can(regex("^https://[^@\\s]+$", server.url))])}."
  }

  validation {
    condition     = alltrue(flatten([for server in values(var.mcp_servers) : [for header, label in server.headers : can(regex("^[a-zA-Z0-9_-]{1,128}$", header)) && contains(keys(var.api_keys), label)]]))
    error_message = "mcp_servers[*].headers needs a header name and a label of api_keys, never the key itself. Labels of api_keys: ${join(", ", keys(var.api_keys))}."
  }
}

variable "memory" {
  description = "Memory of conversations. Null is off. {} keeps the messages for 30 days. messages is how many of the last ones a harness gets with each call, null lets AWS choose. strategies make long-term memory, by label: type is semantic, summary, user_preference or episodic. A harness searches all of them; search = false leaves one out, top_k and relevance_score set how much it finds. prompts are your own instructions and need model. existing takes a memory that you have, also of another agent. access limits what this agent may do with it, shared_with lets other accounts in. The README has every field."
  type = object({
    existing = optional(object({
      arn         = string
      kms_key_arn = optional(string)
      strategies = optional(map(object({
        strategy_id     = string
        namespace       = string
        search          = optional(bool, true)
        top_k           = optional(number)
        relevance_score = optional(number)
      })), {})
    }))
    access         = optional(object({ write = optional(bool, true), actor_ids = optional(set(string), []), namespaces = optional(set(string), []) }), {})
    name           = optional(string)
    retention_days = optional(number, 30)
    messages       = optional(number)
    strategies = optional(map(object({
      type                 = string
      namespace            = optional(string)
      reflection_namespace = optional(string)
      search               = optional(bool, true)
      top_k                = optional(number)
      relevance_score      = optional(number)
      prompts              = optional(object({ extraction = optional(string), consolidation = string, reflection = optional(string) }))
    })), {})
    model               = optional(object({ id = string, invoke_arns = optional(list(string), []) }))
    role                = optional(object({ arn = string }))
    managed_policy_arns = optional(list(string), [])
    shared_with = optional(map(object({
      role_arn   = string
      write      = optional(bool, false)
      actor_ids  = optional(set(string), [])
      namespaces = optional(set(string), [])
    })), {})
  })
  default = null

  validation {
    condition = try(var.memory.existing, null) == null ? true : (
      can(regex("^arn:aws[a-z-]*:bedrock-agentcore:[a-z0-9-]+:[0-9]{12}:memory/.+$", var.memory.existing.arn)) && length(var.memory.strategies) + length(var.memory.shared_with) == 0
      && var.memory.name == null && var.memory.model == null && var.memory.role == null && var.memory.retention_days == 30
    )
    error_message = "memory.existing needs the ARN of an AgentCore memory, and besides it only messages and access: the other fields of memory belong to the module that made it."
  }

  validation {
    condition     = var.memory == null ? true : var.memory.retention_days >= 7 && var.memory.retention_days <= 365 && floor(var.memory.retention_days) == var.memory.retention_days && can(regex("^[a-zA-Z][a-zA-Z0-9_]{0,47}$", coalesce(var.memory.name, "a")))
    error_message = "memory.retention_days must be a whole number from 7 to 365, and memory.name 1 to 48 letters, digits and _, a letter first. Got ${try(var.memory.retention_days, 0)} and \"${try(coalesce(var.memory.name), "")}\"."
  }

  validation {
    condition = var.memory == null ? true : length(var.memory.strategies) <= 6 && alltrue([
      for label, strategy in var.memory.strategies : can(regex("^[a-z][a-z0-9_]{0,47}$", label)) && contains(["semantic", "summary", "user_preference", "episodic"], strategy.type)
    ])
    error_message = "memory.strategies takes at most 6 labels with lowercase letters, digits and _, and type semantic, summary, user_preference or episodic. Got ${jsonencode({ for label, strategy in try(var.memory.strategies, {}) : label => strategy.type })}."
  }

  validation {
    condition     = var.memory == null ? true : length(distinct([for strategy in values(var.memory.strategies) : strategy.type if strategy.prompts == null])) == length([for strategy in values(var.memory.strategies) : strategy.type if strategy.prompts == null])
    error_message = "memory.strategies takes each type only once without prompts. Give the second one its own prompts."
  }

  validation {
    condition     = try(var.memory.messages, null) == null ? true : var.type == "harness" && var.memory.messages >= 1 && floor(var.memory.messages) == var.memory.messages
    error_message = "memory.messages must be a whole number from 1, and is only for a harness. Got ${try(coalesce(var.memory.messages), 0)}."
  }

  validation {
    condition = var.memory == null ? true : alltrue([
      for strategy in values(var.memory.strategies) : (strategy.namespace == null ? true : can(regex("^/.*/$", strategy.namespace)))
      && (strategy.type != "summary" || strategy.namespace == null ? true : strcontains(strategy.namespace, "{sessionId}"))
      && (strategy.reflection_namespace == null ? strategy.type != "episodic" || strategy.namespace == null : strategy.type == "episodic" && strategy.namespace != null && can(regex("^/.*/$", strategy.reflection_namespace)) && startswith(coalesce(strategy.namespace, "-"), strategy.reflection_namespace))
    ])
    error_message = "memory.strategies namespaces start and end with /. summary needs {sessionId}. episodic takes namespace and reflection_namespace together, and namespace starts with reflection_namespace."
  }

  validation {
    condition = var.memory == null ? true : alltrue([
      for strategy in values(var.memory.strategies) : strategy.prompts == null ? true : (strategy.type != "summary") == (strategy.prompts.extraction != null) && (strategy.type == "episodic") == (strategy.prompts.reflection != null)
    ])
    error_message = "memory.strategies prompts need every step of the type: consolidation for summary; extraction and consolidation for semantic and user_preference; extraction, consolidation and reflection for episodic."
  }

  validation {
    condition = var.memory == null ? true : anytrue([for strategy in values(var.memory.strategies) : strategy.prompts != null]) == (var.memory.model != null) && (
      var.memory.model == null ? var.memory.role == null && length(var.memory.managed_policy_arns) == 0 : (length(var.memory.model.invoke_arns) > 0 || !startswith(var.memory.model.id, "arn:")) && (var.memory.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.memory.role.arn)))
    )
    error_message = "memory.model is required with prompts and is only for them, and so are memory.role and memory.managed_policy_arns. A model.id that is an ARN needs invoke_arns, and role.arn is the ARN of a role."
  }

  validation {
    condition     = var.memory == null ? true : alltrue([for reader in values(var.memory.shared_with) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9_+=,.@/-]+$", reader.role_arn))])
    error_message = "memory.shared_with[*].role_arn must be the ARN of one role, without *. Got ${jsonencode({ for label, reader in try(var.memory.shared_with, {}) : label => reader.role_arn })}."
  }

  validation {
    condition = var.memory == null ? true : alltrue([
      for strategy in concat(values(var.memory.strategies), var.memory.existing == null ? [] : values(var.memory.existing.strategies)) :
      (var.type == "harness" || (strategy.search && strategy.top_k == null && strategy.relevance_score == null))
      && (strategy.top_k == null ? true : strategy.top_k >= 1 && strategy.top_k <= 100 && floor(strategy.top_k) == strategy.top_k)
      && (strategy.relevance_score == null ? true : strategy.relevance_score >= 0 && strategy.relevance_score <= 1)
    ])
    error_message = "memory strategies take top_k as a whole number from 1 to 100 and relevance_score from 0 to 1. They and search are only for a harness: the code of a runtime says itself what it searches."
  }

  validation {
    condition = var.memory == null ? true : var.memory.existing == null ? true : alltrue([
      for strategy in values(var.memory.existing.strategies) : can(regex("^/.*/$", strategy.namespace)) && !strcontains(strategy.namespace, "{memoryStrategyId}") && can(regex("^[a-zA-Z0-9_-]+$", strategy.strategy_id))
    ]) && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", coalesce(var.memory.existing.kms_key_arn, "arn:aws:kms:eu-central-1:111122223333:key/a")))
    error_message = "memory.existing.strategies takes the output memory_strategies of the agent that made the memory: strategy_id, and a namespace that starts and ends with /, with this ID in place of {memoryStrategyId}. kms_key_arn is the ARN of a KMS key. Got ${jsonencode(try(var.memory.existing, null))}."
  }

  validation {
    condition     = var.memory == null ? true : var.type == "runtime" || var.memory.access.write
    error_message = "memory.access.write = false is only for a runtime: a harness saves every message in its memory. To let a harness only read, give it a tool that searches the memory."
  }

  validation {
    condition = var.memory == null ? true : alltrue(flatten([for limit in concat([var.memory.access], values(var.memory.shared_with)) : [
      [for id in limit.actor_ids : can(regex("^[a-zA-Z0-9][a-zA-Z0-9_/:*-]*$", id))],
      [for namespace in limit.namespaces : can(regex("^/([a-zA-Z0-9_/:*-]*[/*])?$", namespace))],
    ]]))
    error_message = "memory.access and memory.shared_with take actor_ids such as support_*, and namespaces that start with / and end with / or *, such as /strategies/*/actors/support_*. AWS replaces no {actorId} there. Got ${jsonencode(try({ access = var.memory.access, shared_with = var.memory.shared_with }, null))}."
  }
}

variable "memories" {
  description = "More memories for the code of a runtime, by label, also of other accounts. The role may read them, and with write = true also write. The code finds them in AGENT_MEMORIES. strategies is the output memory_strategies of the agent that made the memory. actor_ids and namespaces limit the rights. kms_key_arn is the key of the memory, only if a call asks for it. AWS lets a harness have only one memory, see the README."
  type = map(object({
    arn         = string
    write       = optional(bool, false)
    strategies  = optional(map(object({ strategy_id = string, namespace = string })), {})
    actor_ids   = optional(set(string), [])
    namespaces  = optional(set(string), [])
    kms_key_arn = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.memories) == 0 || var.type == "runtime"
    error_message = "memories is only for type runtime: AWS lets a harness have one memory. Give a harness a tool that searches the others, see the README."
  }

  validation {
    condition = alltrue([
      for label, memory in var.memories : can(regex("^[a-z][a-z0-9]{0,31}$", label)) && can(regex("^arn:aws[a-z-]*:bedrock-agentcore:[a-z0-9-]+:[0-9]{12}:memory/.+$", memory.arn))
      && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", coalesce(memory.kms_key_arn, "arn:aws:kms:eu-central-1:111122223333:key/a")))
    ])
    error_message = "memories labels take 1 to 32 lowercase letters and digits, arn is the ARN of an AgentCore memory, and kms_key_arn the ARN of a KMS key. Got ${jsonencode({ for label, memory in var.memories : label => memory.arn })}."
  }

  validation {
    condition = alltrue(flatten([for memory in values(var.memories) : [
      [for id in memory.actor_ids : can(regex("^[a-zA-Z0-9][a-zA-Z0-9_/:*-]*$", id))],
      [for namespace in memory.namespaces : can(regex("^/([a-zA-Z0-9_/:*-]*[/*])?$", namespace))],
    ]]))
    error_message = "memories[*].actor_ids are IDs such as reports_*, and namespaces start with / and end with / or *, such as /strategies/*/actors/reports_*. AWS replaces no {actorId} there. Got ${jsonencode({ for label, memory in var.memories : label => { actor_ids = memory.actor_ids, namespaces = memory.namespaces } })}."
  }
}

variable "browser" {
  description = "A browser for web pages. Null is off, {} is the one of AWS. recording (S3), signing or in_vpc makes an own one. existing takes one that you have. Changing a setting makes a new browser."
  type = object({
    existing            = optional(object({ arn = string }))
    recording           = optional(object({ bucket = string, prefix = optional(string, "browser-recordings"), kms_key_arn = optional(string) }))
    signing             = optional(bool, false)
    in_vpc              = optional(bool, false)
    role                = optional(object({ arn = string }))
    managed_policy_arns = optional(list(string), [])
  })
  default = null

  validation {
    condition     = try(var.browser.existing, null) == null ? true : can(regex("^arn:aws[a-z-]*:bedrock-agentcore:[a-z0-9-]+:[0-9]{12}:browser-custom/.+$", var.browser.existing.arn)) && var.browser.recording == null && !var.browser.signing && !var.browser.in_vpc && var.browser.role == null
    error_message = "browser.existing needs the ARN of an own browser, and no other field of browser."
  }

  validation {
    condition     = var.browser == null ? true : (!var.browser.in_vpc || var.network != null) && (var.browser.recording != null || (var.browser.role == null && length(var.browser.managed_policy_arns) == 0))
    error_message = "browser.in_vpc needs network. browser.role and managed_policy_arns are for the recording and need recording."
  }

  validation {
    condition     = try(var.browser.recording, null) == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.browser.recording.bucket)) && can(regex("^[^/*?][^*?]*[^/*?]$", var.browser.recording.prefix)) && (var.browser.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.browser.role.arn)))
    error_message = "browser.recording needs a bucket name and a prefix without / at the start and end, and role.arn is the ARN of a role. Got ${jsonencode(try(var.browser.recording, null))}."
  }
}

variable "code_interpreter" {
  description = "A sandbox that runs code. Null is off, {} is the one of AWS. internet, in_vpc or role makes an own one. role is a role of yours for code that uses AWS. existing takes one that you have. Changing a setting makes a new one."
  type = object({
    existing = optional(object({ arn = string }))
    internet = optional(bool, false)
    in_vpc   = optional(bool, false)
    role     = optional(object({ arn = string }))
  })
  default = null

  validation {
    condition     = try(var.code_interpreter.existing, null) == null ? true : can(regex("^arn:aws[a-z-]*:bedrock-agentcore:[a-z0-9-]+:[0-9]{12}:code-interpreter-custom/.+$", var.code_interpreter.existing.arn)) && !var.code_interpreter.internet && !var.code_interpreter.in_vpc && var.code_interpreter.role == null
    error_message = "code_interpreter.existing needs the ARN of an own code interpreter, and no other field of code_interpreter."
  }

  validation {
    condition     = var.code_interpreter == null ? true : !(var.code_interpreter.internet && var.code_interpreter.in_vpc) && (!var.code_interpreter.in_vpc || var.network != null) && (var.code_interpreter.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.code_interpreter.role.arn)))
    error_message = "code_interpreter takes internet or in_vpc, not both, and in_vpc needs network. In a VPC your routes decide about the internet. role.arn is the ARN of a role."
  }
}

variable "endpoints" {
  description = "Named addresses that stay on one version of the agent, by name, next to DEFAULT, which always runs the newest one. version null takes the newest version at the first apply and stays there."
  type = map(object({
    version     = optional(number)
    description = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, endpoint in var.endpoints : can(regex("^[a-zA-Z][a-zA-Z0-9_]{0,47}$", name)) && upper(name) != "DEFAULT" && (endpoint.version == null ? true : endpoint.version >= 1 && endpoint.version <= 99999 && floor(endpoint.version) == endpoint.version)])
    error_message = "endpoints names take 1 to 48 letters, digits and _, a letter first, and not DEFAULT, which AWS makes. version is a whole number from 1. Got ${jsonencode({ for name, endpoint in var.endpoints : name => endpoint.version })}."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : length(coalesce(endpoint.description, "a")) <= 256])
    error_message = "endpoints[*].description takes at most 256 characters."
  }
}

variable "evaluation" {
  description = "Scores for the answers. evaluators are your own, by label: a model with instructions and ratings, or a Lambda function. online scores real conversations all the time: builtin evaluators of AWS and all of your own. Each score costs a model call. The README has every field."
  type = object({
    evaluators = optional(map(object({
      level        = optional(string, "session")
      description  = optional(string)
      instructions = optional(string)
      ratings      = optional(map(object({ definition = string, value = optional(number) })), {})
      model = optional(object({
        id          = string
        invoke_arns = optional(list(string), [])
        max_tokens  = optional(number)
        temperature = optional(number)
        top_p       = optional(number)
      }))
      lambda = optional(object({ arn = string, timeout_seconds = optional(number, 60) }))
    })), {})
    online = optional(object({
      enabled                 = optional(bool, true)
      builtin                 = optional(set(string), [])
      sampling_percent        = optional(number, 10)
      session_timeout_minutes = optional(number, 15)
      filters = optional(list(object({
        key      = string
        operator = optional(string, "Equals")
        text     = optional(string)
        number   = optional(number)
        flag     = optional(bool)
      })), [])
      log_group_names = optional(list(string))
      service_name    = optional(string)
      endpoint        = optional(string, "DEFAULT")
    }))
    role                = optional(object({ arn = string }))
    managed_policy_arns = optional(list(string), [])
  })
  default = null

  validation {
    condition     = var.evaluation == null ? true : length(var.evaluation.evaluators) > 0 || var.evaluation.online != null
    error_message = "evaluation needs evaluators or online. Leave it out for no evaluation."
  }

  validation {
    condition = var.evaluation == null ? true : alltrue([
      for label, evaluator in var.evaluation.evaluators : can(regex("^[a-z][a-z0-9_]*$", label)) && length("${coalesce(var.agent_name, replace("${var.application}-${var.environment}-${var.name}", "-", "_"))}_${label}") <= 48
      && contains(["session", "trace", "tool_call"], evaluator.level) && length(coalesce(evaluator.description, "a")) <= 200
    ])
    error_message = "evaluation.evaluators labels take lowercase letters, digits and _, and <agent name>_<label> at most 48 characters. level is session, trace or tool_call, and description at most 200 characters. Got ${join(", ", keys(try(var.evaluation.evaluators, {})))}."
  }

  validation {
    condition = var.evaluation == null ? true : alltrue([
      for evaluator in values(var.evaluation.evaluators) : evaluator.lambda != null
      ? evaluator.model == null && evaluator.instructions == null && length(evaluator.ratings) == 0 && can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:.+$", evaluator.lambda.arn)) && evaluator.lambda.timeout_seconds >= 1 && evaluator.lambda.timeout_seconds <= 300
      : evaluator.model != null && can(regex("\\{[a-z_]+\\}", evaluator.instructions)) && length(evaluator.ratings) >= 2 && contains([0, length(evaluator.ratings)], length([for rating in evaluator.ratings : rating if rating.value != null]))
    ])
    error_message = "evaluation.evaluators need either lambda, with an ARN and timeout_seconds from 1 to 300, or model, instructions with a placeholder such as {context}, and at least two ratings, all with a value or none."
  }

  validation {
    condition     = var.evaluation == null ? true : alltrue([for evaluator in values(var.evaluation.evaluators) : evaluator.model == null ? true : length(evaluator.model.invoke_arns) > 0 || !startswith(evaluator.model.id, "arn:")])
    error_message = "evaluation.evaluators[*].model.id is an ARN, so invoke_arns is required."
  }

  validation {
    condition = var.evaluation == null ? true : alltrue([
      for evaluator in values(var.evaluation.evaluators) : evaluator.model == null ? true :
      (evaluator.model.max_tokens == null ? true : evaluator.model.max_tokens >= 1 && floor(evaluator.model.max_tokens) == evaluator.model.max_tokens)
      && alltrue([for value in [evaluator.model.temperature, evaluator.model.top_p] : value == null ? true : value >= 0 && value <= 1])
    ])
    error_message = "evaluation.evaluators[*].model takes max_tokens as a whole number from 1, and temperature and top_p from 0 to 1. Got ${jsonencode({ for label, evaluator in try(var.evaluation.evaluators, {}) : label => evaluator.model })}."
  }

  validation {
    condition = try(var.evaluation.online, null) == null ? true : length(var.evaluation.online.filters) <= 5 && alltrue([
      for filter in var.evaluation.online.filters : can(regex("^[a-zA-Z0-9._-]{1,256}$", filter.key)) && length([for value in [filter.text != null, filter.number != null, filter.flag != null] : value if value]) == 1
      && contains(concat(["Equals", "NotEquals"], filter.text != null ? ["Contains", "NotContains"] : filter.number != null ? ["GreaterThan", "GreaterThanOrEqual", "LessThan", "LessThanOrEqual"] : []), filter.operator)
      && (filter.text == null ? true : length(filter.text) >= 1 && length(filter.text) <= 1024)
    ])
    error_message = "evaluation.online.filters takes at most 5, each with a key of letters, digits and . _ -, and exactly one of text (1 to 1024 characters), number and flag. operator is Equals or NotEquals, with text also Contains or NotContains, with number also GreaterThan, GreaterThanOrEqual, LessThan or LessThanOrEqual. Got ${jsonencode(try(var.evaluation.online.filters, []))}."
  }

  validation {
    condition = try(var.evaluation.online, null) == null ? true : (
      alltrue([for name in var.evaluation.online.builtin : can(regex("^Builtin\\.[a-zA-Z0-9_-]+$", name))]) && length(var.evaluation.online.builtin) + length(var.evaluation.evaluators) >= 1 && length(var.evaluation.online.builtin) + length(var.evaluation.evaluators) <= 10
      && var.evaluation.online.sampling_percent >= 0.01 && var.evaluation.online.sampling_percent <= 100 && var.evaluation.online.session_timeout_minutes >= 1 && var.evaluation.online.session_timeout_minutes <= 60
      && (var.evaluation.online.log_group_names == null ? true : length(var.evaluation.online.log_group_names) >= 1 && length(var.evaluation.online.log_group_names) <= 10)
    )
    error_message = "evaluation.online needs 1 to 10 evaluators, builtin such as Builtin.Helpfulness and your own together, sampling_percent 0.01 to 100, session_timeout_minutes 1 to 60 and at most 10 log_group_names. Got ${jsonencode(try(var.evaluation.online, null))}."
  }

  validation {
    condition     = try(var.evaluation.online, null) == null ? true : !anytrue([for evaluator in values(var.evaluation.evaluators) : can(regex("\\{(assertions|expected_response|expected_tool_trajectory)\\}", evaluator.instructions))])
    error_message = "evaluation.online cannot use evaluators with {assertions}, {expected_response} or {expected_tool_trajectory}: a real conversation has no right answer to compare with. Take online away, or change ${join(", ", [for label, evaluator in try(var.evaluation.evaluators, {}) : label if can(regex("\\{(assertions|expected_response|expected_tool_trajectory)\\}", evaluator.instructions))])}."
  }

  validation {
    condition     = var.evaluation == null ? true : (var.evaluation.online != null || (var.evaluation.role == null && length(var.evaluation.managed_policy_arns) == 0)) && (var.evaluation.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.evaluation.role.arn)))
    error_message = "evaluation.role and managed_policy_arns are for online and need it, and role.arn is the ARN of a role."
  }

  validation {
    condition     = var.evaluation == null ? true : var.evaluation.online == null ? true : contains(concat(["DEFAULT"], keys(var.endpoints)), var.evaluation.online.endpoint)
    error_message = "evaluation.online.endpoint must be DEFAULT or a name of endpoints. Got \"${try(var.evaluation.online.endpoint, "")}\", names: ${join(", ", keys(var.endpoints))}."
  }

  validation {
    condition     = try(var.evaluation.online.service_name, null) == null ? true : var.evaluation.online.log_group_names != null && can(regex("^[a-zA-Z0-9._-]{1,256}$", var.evaluation.online.service_name))
    error_message = "evaluation.online.service_name is for traces that your own app writes: it needs log_group_names, and has 1 to 256 letters, digits, dots, _ and -. Got ${jsonencode(try(var.evaluation.online.service_name, null))}."
  }
}

variable "shared_with" {
  description = "Roles of other accounts that may call this agent, by label. A runtime gets a policy. For a harness the module makes a role in this account that they assume, in caller_role_arn. Does not work with jwt."
  type = map(object({
    role_arn = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for caller in values(var.shared_with) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9_+=,.@/-]+$", caller.role_arn))])
    error_message = "shared_with[*].role_arn must be the ARN of one role, without *. Got ${jsonencode({ for label, caller in var.shared_with : label => caller.role_arn })}."
  }

  validation {
    condition     = length(var.shared_with) == 0 || var.jwt == null
    error_message = "shared_with works with IAM and not with jwt. With jwt everybody with a valid token can call the agent, also from another account."
  }
}

variable "encryption" {
  description = "Key for the memory, own evaluators, own gateway and logs: customer_key uses kms_key_arn, aws_key uses a key of AWS. The agent itself takes no key."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key. Needed as soon as something is stored: memory, own evaluators, own gateway or logs. The key of a memory cannot be changed later."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias or ID. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = var.encryption == "aws_key" ? var.kms_key_arn == null : var.kms_key_arn != null || !local.stores_data
    error_message = "kms_key_arn is needed, because the module stores data: memory, own evaluators, own gateway or logs. Or set encryption = \"aws_key\", without kms_key_arn."
  }
}

variable "role" {
  description = "Own role for the agent, in place of the one that the module makes. The README lists the rights that it needs."
  type = object({
    arn = string
  })
  default = null

  validation {
    condition     = var.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.role.arn)) && length(var.managed_policy_arns) + length(var.inline_policies) == 0
    error_message = "role.arn must be the ARN of a role, and managed_policy_arns and inline_policies are only for the role of the module. Got \"${try(var.role.arn, "")}\"."
  }
}

variable "managed_policy_arns" {
  description = "More policies for the role of the agent, for example for tables or buckets that the code uses."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "inline_policies" {
  description = "Name to JSON of own policies for the role of the agent, such as writer_policy_json of database/dynamodb. The name run-agent is taken."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for name, policy in var.inline_policies : name != "run-agent" && can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", name)) && can(keys(jsondecode(policy)))])
    error_message = "inline_policies must be JSON policies with a name of 1 to 128 letters, digits and _ + = , . @ -, other than run-agent."
  }
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary for every role that the module makes."
  type        = string
  default     = null
}

variable "logs" {
  description = "Logs that AWS sends to log groups of this module, off by default. types: application and usage (only runtime) and memory; empty takes all that fit. The agent always writes its own log group, see the README."
  type = object({
    create            = optional(bool, false)
    types             = optional(set(string))
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_in_days)
    error_message = "logs.retention_in_days must be a value of CloudWatch: 0 (never ends), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365 or more. Got ${var.logs.retention_in_days}."
  }

  validation {
    condition     = length(setsubtract(var.logs.types == null ? [] : var.logs.types, local.log_types)) == 0
    error_message = "logs.types: ${join(", ", setsubtract(var.logs.types == null ? [] : var.logs.types, local.log_types))} is not possible here. Possible: ${join(", ", local.log_types)}. application and usage need type runtime, memory needs a memory of this module."
  }

  validation {
    condition     = !var.logs.create || length(local.log_types) > 0
    error_message = "logs.create needs type runtime or a memory of this module. A harness writes its own log group, see the README."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. disabled turns off single alarms, thresholds changes their limits. The README lists the keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds)), keys(local.metric_alarms))) == 0
    error_message = "alarms has unknown keys: ${join(", ", setsubtract(concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds)), keys(local.metric_alarms)))}. Allowed: ${join(", ", keys(local.metric_alarms))}."
  }
}

variable "uncompared_settings" {
  description = "Settings of a harness that the module does not compare with AWS, by their name in AWS, such as Model. Only when AWS writes a value in another way than the code, and the plan stops although nothing is wrong."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(setsubtract(var.uncompared_settings, ["ExecutionRoleArn", "SystemPrompt", "AllowedTools", "MaxIterations", "MaxTokens", "TimeoutSeconds", "EnvironmentVariables", "EnvironmentArtifact", "Tools", "Skills", "Model", "Memory", "Environment", "AuthorizerConfiguration"])) == 0
    error_message = "uncompared_settings takes ExecutionRoleArn, SystemPrompt, AllowedTools, MaxIterations, MaxTokens, TimeoutSeconds, EnvironmentVariables, EnvironmentArtifact, Tools, Skills, Model, Memory, Environment and AuthorizerConfiguration. Got ${jsonencode(var.uncompared_settings)}."
  }

  validation {
    condition     = length(var.uncompared_settings) == 0 || var.type == "harness"
    error_message = "uncompared_settings is only for type harness."
  }
}
