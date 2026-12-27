variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -, a letter first. A change makes a new gateway with a new address."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.application))
    error_message = "application must start with a lowercase letter and have only lowercase letters, digits and single -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change makes a new gateway with a new address."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change makes a new gateway with a new address."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name))
    error_message = "name must have only lowercase letters, digits and single -, and no - at the start or end. Got \"${var.name}\"."
  }

  validation {
    condition     = var.gateway_name != null || length("${var.application}-${var.environment}-${var.name}") <= 48
    error_message = "The name ${var.application}-${var.environment}-${var.name} has ${length("${var.application}-${var.environment}-${var.name}")} characters. The module takes at most 48 for a gateway: use a shorter name, or set gateway_name."
  }
}

variable "gateway_name" {
  description = "Own name of the gateway in place of <application>-<environment>-<name>, when that is longer than 48 characters. A change makes a new gateway with a new address."
  type        = string
  default     = null

  validation {
    condition     = var.gateway_name == null ? true : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.gateway_name)) && length(var.gateway_name) <= 48
    error_message = "gateway_name must be at most 48 lowercase letters, digits and single -, a letter first and no - at the end. Got \"${coalesce(var.gateway_name, "null")}\"."
  }
}

variable "tags" {
  description = "Additional tags of everything that the module creates. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 ._:/=+@-]{1,128}$", key)) && can(regex("^[a-zA-Z0-9 ._:/=+@-]{0,256}$", value)) && !startswith(lower(key), "aws:")])
    error_message = "tags keys (1 to 128) and values (up to 256) take letters, digits, spaces and . _ : / = + @ -, and keys must not start with aws:. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 ._:/=+@-]{1,128}$", key)) && can(regex("^[a-zA-Z0-9 ._:/=+@-]{0,256}$", value)) && !startswith(lower(key), "aws:"))])}."
  }
}

variable "description" {
  description = "What the gateway is for, at most 200 characters."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) >= 1 && length(var.description) <= 200
    error_message = "description must have 1 to 200 characters. Got ${length(coalesce(var.description, "-"))}."
  }
}

variable "protocol" {
  description = "mcp puts the tools of all targets behind one address. http sends each request to one agent runtime, and takes only runtime targets. A change makes a new gateway with a new address."
  type        = string
  default     = "mcp"
  nullable    = false

  validation {
    condition     = contains(["mcp", "http"], var.protocol)
    error_message = "protocol must be mcp or http. Got \"${var.protocol}\"."
  }
}

variable "mcp" {
  description = "Settings of a gateway with protocol mcp: instructions for the agent, tool_search (find tools with words; costs extra, and a change makes a new gateway), versions of MCP, streaming of answers, and session_timeout_seconds (900 to 28800) to turn on sessions."
  type = object({
    instructions            = optional(string)
    tool_search             = optional(bool, false)
    versions                = optional(set(string), ["2025-03-26", "2025-06-18", "2025-11-25"])
    streaming               = optional(bool, false)
    session_timeout_seconds = optional(number)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.mcp.instructions == null ? true : length(var.mcp.instructions) >= 1 && length(var.mcp.instructions) <= 2048
    error_message = "mcp.instructions must have 1 to 2048 characters. Got ${length(coalesce(var.mcp.instructions, "-"))}."
  }

  validation {
    condition     = length(var.mcp.versions) > 0 && alltrue([for version in var.mcp.versions : contains(["2025-03-26", "2025-06-18", "2025-11-25", "2026-07-28"], version)])
    error_message = "mcp.versions takes at least one of 2025-03-26, 2025-06-18, 2025-11-25 and 2026-07-28. Got: ${join(", ", var.mcp.versions)}."
  }

  validation {
    condition     = var.mcp.session_timeout_seconds == null ? true : var.mcp.session_timeout_seconds >= 900 && var.mcp.session_timeout_seconds <= 28800 && floor(var.mcp.session_timeout_seconds) == var.mcp.session_timeout_seconds
    error_message = "mcp.session_timeout_seconds must be a whole number from 900 to 28800. Got ${coalesce(var.mcp.session_timeout_seconds, 0)}."
  }

  validation {
    condition     = var.protocol == "mcp" || var.mcp.instructions == null && !var.mcp.tool_search && !var.mcp.streaming && var.mcp.session_timeout_seconds == null
    error_message = "mcp works only with protocol mcp. Got protocol \"${var.protocol}\": leave mcp out."
  }
}

variable "error_details" {
  description = "Send the reason of an error to the caller. Good while you build, off in production, because it shows inside details."
  type        = bool
  default     = false
  nullable    = false
}

variable "authorizer" {
  description = "How callers log in: iam (requests signed with an AWS role) or jwt (a token of your identity provider, with the input jwt). A change makes a new gateway with a new address."
  type        = string
  default     = "iam"
  nullable    = false

  validation {
    condition     = contains(["iam", "jwt"], var.authorizer)
    error_message = "authorizer must be iam or jwt. Got \"${var.authorizer}\". The module has no gateway without login."
  }
}

variable "jwt" {
  description = "Which tokens the gateway takes when authorizer is jwt: discovery_url of the identity provider, and at least one of audiences, clients, scopes and claims (claim name to value for an exact match, or any_of for a claim that is a list)."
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
    condition     = (var.authorizer == "jwt") == (var.jwt != null)
    error_message = "jwt is ${var.jwt == null ? "not set" : "set"} and authorizer is \"${var.authorizer}\". Set jwt only together with authorizer = \"jwt\"."
  }

  validation {
    condition     = var.jwt == null ? true : can(regex("^https://[^\\s?#]+/\\.well-known/(openid-configuration|oauth-authorization-server)(/[^\\s?#]+)?$", var.jwt.discovery_url))
    error_message = "jwt.discovery_url must start with https:// and contain /.well-known/openid-configuration or /.well-known/oauth-authorization-server. Got \"${try(var.jwt.discovery_url, "null")}\"."
  }

  validation {
    condition     = var.jwt == null ? true : length(var.jwt.audiences) + length(var.jwt.clients) + length(var.jwt.scopes) + length(var.jwt.claims) > 0
    error_message = "jwt needs at least one of audiences, clients, scopes and claims. Without it every token of the identity provider would open the gateway."
  }

  validation {
    condition     = var.jwt == null ? true : alltrue([for key, claim in var.jwt.claims : can(regex("^[A-Za-z0-9_.:-]{1,255}$", key)) && (claim.value != null) != (length(claim.any_of) > 0)])
    error_message = "jwt.claims: the key is the name of the claim (letters, digits, _ . : -), with exactly one of value and any_of. Invalid keys: ${join(", ", [for key, claim in try(var.jwt.claims, {}) : key if !(can(regex("^[A-Za-z0-9_.:-]{1,255}$", key)) && (claim.value != null) != (length(claim.any_of) > 0))])}."
  }
}

variable "targets" {
  description = "What the gateway offers, by label. The label is part of every tool name: <label>___<tool>. Each target has exactly one of lambda, openapi, smithy, api_gateway, mcp_server, knowledge_base, web_search, or runtime with protocol http. login says how the gateway logs in at the target. See the README for every field."
  type = map(object({
    description = optional(string)

    lambda = optional(object({
      arn = string
      tools = optional(map(object({
        description   = string
        input_schema  = optional(string, "{\"type\":\"object\"}")
        output_schema = optional(string)
      })), {})
      s3 = optional(object({ uri = string, bucket_owner = optional(string), kms_key_arn = optional(string) }))
    }))

    openapi = optional(object({
      schema = optional(string)
      s3     = optional(object({ uri = string, bucket_owner = optional(string), kms_key_arn = optional(string) }))
    }))

    smithy = optional(object({
      schema    = optional(string)
      s3        = optional(object({ uri = string, bucket_owner = optional(string), kms_key_arn = optional(string) }))
      actions   = optional(set(string), [])
      resources = optional(list(string), [])
    }))

    api_gateway = optional(object({
      rest_api_id = string
      stage       = string
      methods     = map(set(string))
      tool_names = optional(map(object({
        path        = string
        method      = string
        description = optional(string)
      })), {})
    }))

    mcp_server = optional(object({
      url         = string
      live_list   = optional(bool, false)
      tool_schema = optional(string)
      s3          = optional(object({ uri = string, bucket_owner = optional(string), kms_key_arn = optional(string) }))
    }))

    knowledge_base = optional(object({
      arn          = string
      description  = optional(string)
      results      = optional(number)
      user_context = optional(bool, false)
      rerank       = optional(bool, true)
      agentic      = optional(object({ max_steps = optional(number), answer = optional(bool, true) }))
    }))

    web_search = optional(object({
      include_domains = optional(set(string), [])
      exclude_domains = optional(set(string), [])
    }))

    runtime = optional(object({
      arn      = string
      endpoint = optional(string, "DEFAULT")
    }))

    login = optional(object({
      type          = optional(string, "role")
      label         = optional(string)
      header        = optional(string)
      query         = optional(string)
      prefix        = optional(string)
      scopes        = optional(set(string), [])
      grant         = optional(string, "client_credentials")
      return_url    = optional(string)
      parameters    = optional(map(string), {})
      service       = optional(string)
      region        = optional(string)
      resource_arns = optional(list(string), [])
    }), {})

    forward = optional(object({
      request_headers  = optional(set(string), [])
      response_headers = optional(set(string), [])
      query_parameters = optional(set(string), [])
    }), {})

    private_network = optional(object({
      vpc_id                     = optional(string)
      subnet_ids                 = optional(set(string), [])
      security_group_ids         = optional(set(string), [])
      ip_address_type            = optional(string, "IPV4")
      routing_domain             = optional(string)
      resource_configuration_arn = optional(string)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.targets) : can(regex("^[a-zA-Z0-9]+(-[a-zA-Z0-9]+)*$", label)) && length(label) <= 100])
    error_message = "targets labels take at most 100 letters, digits and single -. Invalid: ${join(", ", [for label in keys(var.targets) : label if !(can(regex("^[a-zA-Z0-9]+(-[a-zA-Z0-9]+)*$", label)) && length(label) <= 100)])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : length([for part in [target.lambda, target.openapi, target.smithy, target.api_gateway, target.mcp_server, target.knowledge_base, target.web_search, target.runtime] : true if part != null]) == 1])
    error_message = "targets need exactly one of lambda, openapi, smithy, api_gateway, mcp_server, knowledge_base, web_search and runtime. Invalid: ${join(", ", [for label, target in var.targets : label if length([for part in [target.lambda, target.openapi, target.smithy, target.api_gateway, target.mcp_server, target.knowledge_base, target.web_search, target.runtime] : true if part != null]) != 1])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : (target.runtime != null) == (var.protocol == "http")])
    error_message = "protocol is \"${var.protocol}\". A gateway with protocol http takes only runtime targets, and one with mcp takes every other kind. Use two gateways for both. Invalid: ${join(", ", [for label, target in var.targets : label if(target.runtime != null) != (var.protocol == "http")])}."
  }

  validation {
    condition     = var.protocol == "mcp" || alltrue([for label in keys(var.targets) : !contains(["mcp", "a2a", "responses", "converse"], label)])
    error_message = "targets of a gateway with protocol http must not be named mcp, a2a, responses or converse: AWS uses these paths itself."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : target.description == null ? true : length(target.description) >= 1 && length(target.description) <= 200])
    error_message = "targets description must have 1 to 200 characters. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.description == null ? true : length(target.description) >= 1 && length(target.description) <= 200)])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : target.lambda == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[a-zA-Z0-9_-]+(:[a-zA-Z0-9_$-]+)?$", target.lambda.arn)) && (length(target.lambda.tools) > 0) != (target.lambda.s3 != null)])
    error_message = "targets lambda needs the ARN of a function and exactly one of tools and s3. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.lambda == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[a-zA-Z0-9_-]+(:[a-zA-Z0-9_$-]+)?$", target.lambda.arn)) && (length(target.lambda.tools) > 0) != (target.lambda.s3 != null))])}."
  }

  validation {
    condition = alltrue(flatten([for target in values(var.targets) : [for name, tool in try(target.lambda.tools, {}) : [for text in compact([tool.input_schema, tool.output_schema]) :
      can(regex("^[a-zA-Z0-9_-]{1,64}$", name)) && try(jsondecode(text).type == "object" && length(setsubtract(keys(jsondecode(text)), ["type", "description", "properties", "required"])) == 0, false)
    ]]]))
    error_message = "targets lambda.tools: a tool name takes 1 to 64 letters, digits, _ and -, and each schema is JSON with type object and only type, description, properties and required. Invalid tools: ${join(", ", distinct(flatten([for label, target in var.targets : [for name, tool in try(target.lambda.tools, {}) : [for text in compact([tool.input_schema, tool.output_schema]) : "${label}.${name}" if !(can(regex("^[a-zA-Z0-9_-]{1,64}$", name)) && try(jsondecode(text).type == "object" && length(setsubtract(keys(jsondecode(text)), ["type", "description", "properties", "required"])) == 0, false))]]])))}."
  }

  validation {
    condition     = alltrue(flatten([for target in values(var.targets) : [for tool in values(try(target.lambda.tools, {})) : [for text in compact([tool.input_schema, tool.output_schema]) : try(length(setsubtract(flatten(regexall("\"((?:[^\"\\\\]|\\\\.)*)\"\\s*:\\s*[^{\\s]", text)), ["type", "description", "required"])) == 0 && length(setsubtract(try(jsondecode(text).required, []), keys(try(jsondecode(text).properties, {})))) == 0 && alltrue([for property in values(try(jsondecode(text).properties, {})) : contains(["string", "number", "integer", "boolean", "object", "array"], property.type)]), false)]]]))
    error_message = "targets lambda.tools: AWS takes only type (string, number, integer, boolean, object, array), description, properties, required and items in a schema. enum, default, minimum and others are refused: write them into the description. Every name in required must be in properties. Invalid targets: ${join(", ", [for label, target in var.targets : label if !alltrue(flatten([for tool in values(try(target.lambda.tools, {})) : [for text in compact([tool.input_schema, tool.output_schema]) : try(length(setsubtract(flatten(regexall("\"((?:[^\"\\\\]|\\\\.)*)\"\\s*:\\s*[^{\\s]", text)), ["type", "description", "required"])) == 0 && length(setsubtract(try(jsondecode(text).required, []), keys(try(jsondecode(text).properties, {})))) == 0 && alltrue([for property in values(try(jsondecode(text).properties, {})) : contains(["string", "number", "integer", "boolean", "object", "array"], property.type)]), false)]]))])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : alltrue([for part in [target.openapi, target.smithy] : part == null ? true : (part.schema != null) != (part.s3 != null)])])
    error_message = "targets openapi and smithy need exactly one of schema and s3. Invalid: ${join(", ", [for label, target in var.targets : label if !alltrue([for part in [target.openapi, target.smithy] : part == null ? true : (part.schema != null) != (part.s3 != null)])])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : target.smithy == null ? true : (length(target.smithy.actions) > 0) == (length(target.smithy.resources) > 0) && alltrue([for action in target.smithy.actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9*]+$", action)) && !endswith(action, ":*")])])
    error_message = "targets smithy: set actions, such as dynamodb:GetItem and never a whole service, together with resources. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.smithy == null ? true : (length(target.smithy.actions) > 0) == (length(target.smithy.resources) > 0) && alltrue([for action in target.smithy.actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9*]+$", action)) && !endswith(action, ":*")]))])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : target.api_gateway == null ? true : can(regex("^[a-z0-9]{1,64}$", target.api_gateway.rest_api_id)) && can(regex("^[a-zA-Z0-9_-]{1,128}$", target.api_gateway.stage)) && length(target.api_gateway.methods) > 0 && alltrue([for path, methods in target.api_gateway.methods : startswith(path, "/") && length(methods) > 0 && alltrue([for method in methods : contains(["GET", "DELETE", "HEAD", "OPTIONS", "PATCH", "PUT", "POST"], method)])])])
    error_message = "targets api_gateway needs rest_api_id, stage and methods: a path that starts with / to a list of GET, DELETE, HEAD, OPTIONS, PATCH, PUT and POST. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.api_gateway == null ? true : can(regex("^[a-z0-9]{1,64}$", target.api_gateway.rest_api_id)) && can(regex("^[a-zA-Z0-9_-]{1,128}$", target.api_gateway.stage)) && length(target.api_gateway.methods) > 0 && alltrue([for path, methods in target.api_gateway.methods : startswith(path, "/") && length(methods) > 0 && alltrue([for method in methods : contains(["GET", "DELETE", "HEAD", "OPTIONS", "PATCH", "PUT", "POST"], method)])]))])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : target.api_gateway == null ? true : alltrue([for tool in values(target.api_gateway.tool_names) : startswith(tool.path, "/") && !strcontains(tool.path, "*") && contains(["GET", "DELETE", "HEAD", "OPTIONS", "PATCH", "PUT", "POST"], tool.method)])])
    error_message = "targets api_gateway.tool_names need one exact path without * and one method. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.api_gateway == null ? true : alltrue([for tool in values(target.api_gateway.tool_names) : startswith(tool.path, "/") && !strcontains(tool.path, "*") && contains(["GET", "DELETE", "HEAD", "OPTIONS", "PATCH", "PUT", "POST"], tool.method)]))])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : target.mcp_server == null ? true : startswith(target.mcp_server.url, "https://") && length([for part in [target.mcp_server.live_list ? "live" : null, target.mcp_server.tool_schema, target.mcp_server.s3 == null ? null : "s3"] : true if part != null]) <= 1])
    error_message = "targets mcp_server needs a url that starts with https://, and at most one of live_list, tool_schema and s3. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.mcp_server == null ? true : startswith(target.mcp_server.url, "https://") && length([for part in [target.mcp_server.live_list ? "live" : null, target.mcp_server.tool_schema, target.mcp_server.s3 == null ? null : "s3"] : true if part != null]) <= 1)])}."
  }

  validation {
    condition     = !var.mcp.tool_search || alltrue([for target in values(var.targets) : !try(target.mcp_server.live_list, false)])
    error_message = "targets mcp_server.live_list does not work together with mcp.tool_search: the search needs a stored list of tools. Invalid: ${join(", ", [for label, target in var.targets : label if try(target.mcp_server.live_list, false)])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : !try(target.mcp_server.live_list, false) || target.login.grant != "authorization_code"])
    error_message = "targets mcp_server.live_list does not work with login.grant authorization_code: nobody has agreed yet when AWS asks for the list. Use tool_schema or s3. Invalid: ${join(", ", [for label, target in var.targets : label if try(target.mcp_server.live_list, false) && target.login.grant == "authorization_code"])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : target.knowledge_base == null ? true : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+:[0-9]{12}:knowledge-base/[0-9A-Za-z]{10}$", target.knowledge_base.arn)) && coalesce(target.knowledge_base.results, 1) >= 1 && coalesce(target.knowledge_base.results, 1) <= 100 && try(coalesce(target.knowledge_base.agentic.max_steps, 1), 1) >= 1])
    error_message = "targets knowledge_base needs the ARN of a managed knowledge base, results from 1 to 100 and agentic.max_steps from 1. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.knowledge_base == null ? true : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+:[0-9]{12}:knowledge-base/[0-9A-Za-z]{10}$", target.knowledge_base.arn)) && coalesce(target.knowledge_base.results, 1) >= 1 && coalesce(target.knowledge_base.results, 1) <= 100 && try(coalesce(target.knowledge_base.agentic.max_steps, 1), 1) >= 1)])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : target.web_search == null ? true : length(target.web_search.include_domains) <= 500 && length(target.web_search.exclude_domains) <= 500 && alltrue([for domain in setunion(target.web_search.include_domains, target.web_search.exclude_domains) : can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)+$", domain))])])
    error_message = "targets web_search: domains look like example.com, at most 500 in each list. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.web_search == null ? true : length(target.web_search.include_domains) <= 500 && length(target.web_search.exclude_domains) <= 500 && alltrue([for domain in setunion(target.web_search.include_domains, target.web_search.exclude_domains) : can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)+$", domain))]))])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : target.runtime == null ? true : can(regex("^arn:aws[a-z-]*:bedrock-agentcore:[a-z0-9-]+:[0-9]{12}:runtime/[a-zA-Z0-9_-]+$", target.runtime.arn)) && can(regex("^[a-zA-Z][a-zA-Z0-9_]{0,47}$", target.runtime.endpoint))])
    error_message = "targets runtime needs the ARN of an agent runtime without its endpoint, and an endpoint name of letters, digits and _. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.runtime == null ? true : can(regex("^arn:aws[a-z-]*:bedrock-agentcore:[a-z0-9-]+:[0-9]{12}:runtime/[a-zA-Z0-9_-]+$", target.runtime.arn)) && can(regex("^[a-zA-Z][a-zA-Z0-9_]{0,47}$", target.runtime.endpoint)))])}."
  }

  validation {
    condition = alltrue([for target in values(var.targets) : alltrue([for s3 in [try(target.lambda.s3, null), try(target.openapi.s3, null), try(target.smithy.s3, null), try(target.mcp_server.s3, null)] :
      s3 == null ? true : can(regex("^s3://[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/.+$", s3.uri)) && can(regex("^[0-9]{12}$", coalesce(s3.bucket_owner, "000000000000"))) && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]{36}$", coalesce(s3.kms_key_arn, "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111")))
    ])])
    error_message = "targets s3 needs uri like s3://bucket/file.json, bucket_owner as an account ID of 12 digits and kms_key_arn as a key ARN. Invalid: ${join(", ", [for label, target in var.targets : label if !alltrue([for s3 in [try(target.lambda.s3, null), try(target.openapi.s3, null), try(target.smithy.s3, null), try(target.mcp_server.s3, null)] : s3 == null ? true : can(regex("^s3://[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/.+$", s3.uri)) && can(regex("^[0-9]{12}$", coalesce(s3.bucket_owner, "000000000000"))) && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]{36}$", coalesce(s3.kms_key_arn, "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111")))])])}."
  }

  validation {
    condition = alltrue([for target in values(var.targets) : contains(
      target.openapi != null || target.mcp_server != null ? ["role", "api_key", "oauth", "none"] :
      target.api_gateway != null ? ["role", "api_key", "none"] :
      target.smithy != null ? ["role", "oauth"] :
      target.runtime != null ? ["role", "oauth", "caller", "token"] : ["role"],
    target.login.type)])
    error_message = "targets login.type does not fit the target. openapi and mcp_server take role, api_key, oauth and none; api_gateway role, api_key and none; smithy role and oauth; runtime role, oauth, caller and token; lambda, knowledge_base and web_search only role. Got: ${join(", ", [for label, target in var.targets : "${label} = ${target.login.type}"])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : target.login.type == "api_key" ? contains(keys(var.api_keys), coalesce(target.login.label, "-")) : target.login.type == "oauth" ? contains(keys(var.oauth_clients), coalesce(target.login.label, "-")) : target.login.label == null])
    error_message = "targets login.label must be a label of api_keys for type api_key, a label of oauth_clients for type oauth, and must be left out for the others. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.login.type == "api_key" ? contains(keys(var.api_keys), coalesce(target.login.label, "-")) : target.login.type == "oauth" ? contains(keys(var.oauth_clients), coalesce(target.login.label, "-")) : target.login.label == null)])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : target.login.type == "role" && (target.openapi != null || target.mcp_server != null) ? can(regex("^[a-z0-9-]{1,64}$", target.login.service)) : target.login.service == null && target.login.region == null && length(target.login.resource_arns) == 0])
    error_message = "targets openapi and mcp_server with login.type role need login.service, the AWS service that checks the signature: bedrock-agentcore, execute-api or lambda. For a server outside AWS use api_key, oauth or none. Other logins take no service, region or resource_arns. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.login.type == "role" && (target.openapi != null || target.mcp_server != null) ? can(regex("^[a-z0-9-]{1,64}$", target.login.service)) : target.login.service == null && target.login.region == null && length(target.login.resource_arns) == 0)])}."
  }

  validation {
    condition     = var.role != null || length(var.managed_policy_arns) > 0 || alltrue([for target in values(var.targets) : target.login.type != "role" || (target.login.service == null || length(target.login.resource_arns) > 0) && (target.smithy == null ? true : length(target.smithy.actions) > 0)])
    error_message = "targets with login.type role need to say what the role may call: login.resource_arns for openapi and mcp_server, actions and resources for smithy. Or give the rights with managed_policy_arns or an own role. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.login.type != "role" || (target.login.service == null || length(target.login.resource_arns) > 0) && (target.smithy == null ? true : length(target.smithy.actions) > 0))])}."
  }

  validation {
    condition     = alltrue(flatten([for target in values(var.targets) : [for arn in target.login.resource_arns : can(regex("^arn:aws[a-z-]*:(bedrock-agentcore:[a-z0-9-]+:[0-9]{12}:(runtime|gateway)/[a-zA-Z0-9_-]+|execute-api:[a-z0-9-]+:[0-9]{12}:[a-z0-9]+/.+|lambda:[a-z0-9-]+:[0-9]{12}:function:[a-zA-Z0-9_-]+(:[a-zA-Z0-9_-]+)?)$", arn))]]))
    error_message = "targets login.resource_arns takes ARNs of an agent runtime, a gateway, an API of API Gateway (arn:aws:execute-api:<region>:<account>:<api>/<stage>/*) or a Lambda function. Invalid targets: ${join(", ", [for label, target in var.targets : label if !alltrue([for arn in target.login.resource_arns : can(regex("^arn:aws[a-z-]*:(bedrock-agentcore:[a-z0-9-]+:[0-9]{12}:(runtime|gateway)/[a-zA-Z0-9_-]+|execute-api:[a-z0-9-]+:[0-9]{12}:[a-z0-9]+/.+|lambda:[a-z0-9-]+:[0-9]{12}:function:[a-zA-Z0-9_-]+(:[a-zA-Z0-9_-]+)?)$", arn))])])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : target.login.type == "api_key" ? !(target.login.header != null && target.login.query != null) && length(coalesce(target.login.header, target.login.query, "-")) <= 64 && length(coalesce(target.login.prefix, "-")) <= 64 : target.login.header == null && target.login.query == null && target.login.prefix == null])
    error_message = "targets login: header, query and prefix belong to type api_key, at most one of header and query, and each has at most 64 characters. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.login.type == "api_key" ? !(target.login.header != null && target.login.query != null) && length(coalesce(target.login.header, target.login.query, "-")) <= 64 && length(coalesce(target.login.prefix, "-")) <= 64 : target.login.header == null && target.login.query == null && target.login.prefix == null)])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : contains(target.smithy != null ? ["client_credentials"] : target.runtime != null ? ["client_credentials", "token_exchange"] : ["client_credentials", "authorization_code", "token_exchange"], target.login.grant) && (target.login.grant == "authorization_code") == (target.login.return_url != null) && (target.login.type == "oauth" || target.login.grant == "client_credentials" && length(target.login.scopes) == 0 && length(target.login.parameters) == 0)])
    error_message = "targets login: scopes, grant, return_url and parameters belong to type oauth. grant is client_credentials, authorization_code (only openapi and mcp_server, together with return_url) or token_exchange (not smithy). Invalid: ${join(", ", [for label, target in var.targets : label if !(contains(target.smithy != null ? ["client_credentials"] : target.runtime != null ? ["client_credentials", "token_exchange"] : ["client_credentials", "authorization_code", "token_exchange"], target.login.grant) && (target.login.grant == "authorization_code") == (target.login.return_url != null) && (target.login.type == "oauth" || target.login.grant == "client_credentials" && length(target.login.scopes) == 0 && length(target.login.parameters) == 0))])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : target.login.grant != "token_exchange" || var.authorizer == "jwt" && try(var.oauth_clients[target.login.label].token_exchange != null, false)])
    error_message = "targets login.grant token_exchange swaps the token of the caller, so it needs authorizer jwt and token_exchange in the entry of oauth_clients. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.login.grant != "token_exchange" || var.authorizer == "jwt" && try(var.oauth_clients[target.login.label].token_exchange != null, false))])}."
  }

  validation {
    condition     = alltrue([for target in values(var.targets) : target.login.type == "caller" ? var.authorizer == "iam" : target.login.type == "token" ? var.authorizer == "jwt" : true])
    error_message = "targets login.type caller passes on the AWS role of the caller and needs authorizer iam. token passes on the token of the caller and needs authorizer jwt. Got authorizer \"${var.authorizer}\". Invalid: ${join(", ", [for label, target in var.targets : label if !(target.login.type == "caller" ? var.authorizer == "iam" : target.login.type == "token" ? var.authorizer == "jwt" : true)])}."
  }

  validation {
    condition = alltrue([for target in values(var.targets) : length(target.forward.request_headers) <= 10 && length(target.forward.response_headers) <= 10 && length(target.forward.query_parameters) <= 10 && alltrue([for header in setunion(target.forward.request_headers, target.forward.response_headers) :
      can(regex("^[a-zA-Z0-9_-]+$", header)) && !contains(["authorization", "proxy-authorization", "cookie", "set-cookie", "host", "content-type", "content-length"], lower(header)) && (!startswith(lower(header), "x-amzn-") || startswith(lower(header), "x-amzn-bedrock-agentcore-runtime-custom-"))
    ])])
    error_message = "targets forward takes at most 10 request headers, 10 response headers and 10 query parameters. Header names have letters, digits, _ and -. Authorization, Cookie, Host, Content-Type and X-Amzn- headers are not allowed. Invalid: ${join(", ", [for label, target in var.targets : label if !(length(target.forward.request_headers) <= 10 && length(target.forward.response_headers) <= 10 && length(target.forward.query_parameters) <= 10 && alltrue([for header in setunion(target.forward.request_headers, target.forward.response_headers) : can(regex("^[a-zA-Z0-9_-]+$", header)) && !contains(["authorization", "proxy-authorization", "cookie", "set-cookie", "host", "content-type", "content-length"], lower(header)) && (!startswith(lower(header), "x-amzn-") || startswith(lower(header), "x-amzn-bedrock-agentcore-runtime-custom-"))]))])}."
  }

  validation {
    condition = alltrue([for target in values(var.targets) : target.private_network == null ? true : (target.openapi != null || target.mcp_server != null) && contains(["IPV4", "IPV6"], target.private_network.ip_address_type) && (
      target.private_network.resource_configuration_arn != null
      ? target.private_network.vpc_id == null && length(target.private_network.subnet_ids) + length(target.private_network.security_group_ids) == 0 && target.private_network.routing_domain == null
      : target.private_network.vpc_id != null && length(target.private_network.subnet_ids) > 0 && length(target.private_network.security_group_ids) >= 1 && length(target.private_network.security_group_ids) <= 5
    )])
    error_message = "targets private_network works for openapi and mcp_server. Set vpc_id, subnet_ids and 1 to 5 security_group_ids, or only resource_configuration_arn. ip_address_type is IPV4 or IPV6. Invalid: ${join(", ", [for label, target in var.targets : label if !(target.private_network == null ? true : (target.openapi != null || target.mcp_server != null) && contains(["IPV4", "IPV6"], target.private_network.ip_address_type) && (target.private_network.resource_configuration_arn != null ? target.private_network.vpc_id == null && length(target.private_network.subnet_ids) + length(target.private_network.security_group_ids) == 0 && target.private_network.routing_domain == null : target.private_network.vpc_id != null && length(target.private_network.subnet_ids) > 0 && length(target.private_network.security_group_ids) >= 1 && length(target.private_network.security_group_ids) <= 5))])}."
  }
}

variable "api_keys" {
  description = "API keys that targets use to log in, by label. secret_arn is a secret of your own with JSON, json_key the field in it that has the key, and kms_key_arn the own key of the secret, if it has one."
  type = map(object({
    secret_arn  = string
    json_key    = optional(string, "api_key")
    kms_key_arn = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.api_keys) : can(regex("^[a-zA-Z0-9_-]{1,64}$", label))])
    error_message = "api_keys labels take 1 to 64 letters, digits, _ and -. Invalid: ${join(", ", [for label in keys(var.api_keys) : label if !can(regex("^[a-zA-Z0-9_-]{1,64}$", label))])}."
  }

  validation {
    condition     = alltrue([for key in values(var.api_keys) : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+-[a-zA-Z0-9]{6}$", key.secret_arn)) && length(key.json_key) >= 1 && length(key.json_key) <= 128 && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]{36}$", coalesce(key.kms_key_arn, "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111")))])
    error_message = "api_keys need the full ARN of a secret in secret_arn, never the key itself, a json_key of 1 to 128 characters, and kms_key_arn as a key ARN. Invalid: ${join(", ", [for label, key in var.api_keys : label if !(can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+-[a-zA-Z0-9]{6}$", key.secret_arn)) && length(key.json_key) >= 1 && length(key.json_key) <= 128 && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]{36}$", coalesce(key.kms_key_arn, "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"))))])}."
  }
}

variable "oauth_clients" {
  description = "OAuth clients that targets use to log in, by label: client_id, secret_arn with json_key for the client secret, and discovery_url or endpoints of the identity provider. client_authentication says how the client secret is sent: CLIENT_SECRET_BASIC in a header or CLIENT_SECRET_POST in the body; left out, AWS decides. token_exchange is for the grant of the same name, which passes on who the user is."
  type = map(object({
    client_id             = string
    secret_arn            = string
    json_key              = optional(string, "client_secret")
    client_authentication = optional(string)
    kms_key_arn           = optional(string)
    discovery_url         = optional(string)
    endpoints             = optional(object({ issuer = string, authorization = string, token = string }))
    token_exchange = optional(object({
      grant        = optional(string, "TOKEN_EXCHANGE")
      actor_token  = optional(string, "NONE")
      actor_scopes = optional(set(string), [])
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.oauth_clients) : can(regex("^[a-zA-Z0-9_-]{1,64}$", label))])
    error_message = "oauth_clients labels take 1 to 64 letters, digits, _ and -. Invalid: ${join(", ", [for label in keys(var.oauth_clients) : label if !can(regex("^[a-zA-Z0-9_-]{1,64}$", label))])}."
  }

  validation {
    condition     = alltrue([for client in values(var.oauth_clients) : length(client.client_id) >= 1 && length(client.client_id) <= 256 && can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+-[a-zA-Z0-9]{6}$", client.secret_arn)) && length(client.json_key) >= 1 && length(client.json_key) <= 128 && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]{36}$", coalesce(client.kms_key_arn, "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111")))])
    error_message = "oauth_clients need a client_id of 1 to 256 characters, the full ARN of a secret in secret_arn, never the client secret itself, a json_key of 1 to 128 characters, and kms_key_arn as a key ARN. Invalid: ${join(", ", [for label, client in var.oauth_clients : label if !(length(client.client_id) >= 1 && length(client.client_id) <= 256 && can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+-[a-zA-Z0-9]{6}$", client.secret_arn)) && length(client.json_key) >= 1 && length(client.json_key) <= 128 && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]{36}$", coalesce(client.kms_key_arn, "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"))))])}."
  }

  validation {
    condition     = alltrue([for client in values(var.oauth_clients) : (client.discovery_url != null) != (client.endpoints != null) && alltrue([for url in compact([client.discovery_url, try(client.endpoints.authorization, null), try(client.endpoints.token, null)]) : startswith(url, "https://")])])
    error_message = "oauth_clients need exactly one of discovery_url and endpoints, and each address starts with https://. Invalid: ${join(", ", [for label, client in var.oauth_clients : label if !((client.discovery_url != null) != (client.endpoints != null) && alltrue([for url in compact([client.discovery_url, try(client.endpoints.authorization, null), try(client.endpoints.token, null)]) : startswith(url, "https://")]))])}."
  }

  validation {
    condition     = alltrue([for client in values(var.oauth_clients) : client.token_exchange == null ? true : contains(["TOKEN_EXCHANGE", "JWT_AUTHORIZATION_GRANT"], client.token_exchange.grant) && contains(["NONE", "M2M", "AWS_IAM_ID_TOKEN_JWT"], client.token_exchange.actor_token) && (client.token_exchange.grant == "TOKEN_EXCHANGE" || client.token_exchange.actor_token == "NONE") && (client.token_exchange.actor_token == "M2M" || length(client.token_exchange.actor_scopes) == 0)])
    error_message = "oauth_clients token_exchange: grant is TOKEN_EXCHANGE or JWT_AUTHORIZATION_GRANT, actor_token is NONE, M2M or AWS_IAM_ID_TOKEN_JWT and works only with TOKEN_EXCHANGE, and actor_scopes only with M2M. Invalid: ${join(", ", [for label, client in var.oauth_clients : label if !(client.token_exchange == null ? true : contains(["TOKEN_EXCHANGE", "JWT_AUTHORIZATION_GRANT"], client.token_exchange.grant) && contains(["NONE", "M2M", "AWS_IAM_ID_TOKEN_JWT"], client.token_exchange.actor_token) && (client.token_exchange.grant == "TOKEN_EXCHANGE" || client.token_exchange.actor_token == "NONE") && (client.token_exchange.actor_token == "M2M" || length(client.token_exchange.actor_scopes) == 0))])}."
  }

  validation {
    condition     = alltrue([for client in values(var.oauth_clients) : client.client_authentication == null ? true : contains(["CLIENT_SECRET_BASIC", "CLIENT_SECRET_POST"], client.client_authentication)])
    error_message = "oauth_clients client_authentication must be null, CLIENT_SECRET_BASIC or CLIENT_SECRET_POST. Invalid: ${join(", ", [for label, client in var.oauth_clients : label if !(client.client_authentication == null ? true : contains(["CLIENT_SECRET_BASIC", "CLIENT_SECRET_POST"], client.client_authentication))])}."
  }
}

variable "policies" {
  description = "Cedar policies, by label: who may call which tool with which arguments. The module replaces {gateway_arn} in the text with the ARN of the gateway. The first policy turns on the policy engine."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for label in keys(var.policies) : can(regex("^[A-Za-z][A-Za-z0-9_]{0,47}$", label))])
    error_message = "policies labels are part of the names in AWS: a letter first, then letters, digits and _, at most 48. Invalid: ${join(", ", [for label in keys(var.policies) : label if !can(regex("^[A-Za-z][A-Za-z0-9_]{0,47}$", label))])}."
  }

  validation {
    condition     = alltrue([for text in values(var.policies) : can(regex("(permit|forbid)\\s*\\(", text)) && length(text) >= 35 && length(text) <= 10000])
    error_message = "policies must be Cedar text with permit(...) or forbid(...), 35 to 10000 characters. Invalid: ${join(", ", [for label, text in var.policies : label if !(can(regex("(permit|forbid)\\s*\\(", text)) && length(text) >= 35 && length(text) <= 10000)])}."
  }

  validation {
    condition     = alltrue([for text in values(var.policies) : !can(regex("BedrockGuardrails::|when\\s+guardrails|temporal\\s*\\{", text))])
    error_message = "policies take only Cedar. Guardrails and rules over time need the language Dogwood, which the AWS provider cannot send. The README has the command. Invalid: ${join(", ", [for label, text in var.policies : label if can(regex("BedrockGuardrails::|when\\s+guardrails|temporal\\s*\\{", text))])}."
  }
}

variable "policy_mode" {
  description = "LOG_ONLY checks the policies and blocks nothing. ENFORCE blocks every call that no policy permits. Apply once with LOG_ONLY, look at the results, then change to ENFORCE."
  type        = string
  default     = "LOG_ONLY"
  nullable    = false

  validation {
    condition     = contains(["LOG_ONLY", "ENFORCE"], var.policy_mode)
    error_message = "policy_mode must be LOG_ONLY or ENFORCE. Got \"${var.policy_mode}\"."
  }

  validation {
    condition     = var.policy_mode == "LOG_ONLY" || length(var.policies) > 0
    error_message = "policy_mode ENFORCE needs at least one entry in policies: without a policy that permits a call, the gateway would block everything."
  }

  validation {
    condition     = var.policy_mode == "LOG_ONLY" || length(var.policies) == 0 || anytrue([for text in values(var.policies) : can(regex("permit\\s*\\(", text))])
    error_message = "policy_mode ENFORCE needs at least one policy with permit(...): with only forbid(...) the gateway would block everything."
  }
}

variable "policy_checks" {
  description = "schema checks that each policy fits the tools of the gateway. strict also refuses a policy that allows too much, blocks too much or has no effect."
  type        = string
  default     = "schema"
  nullable    = false

  validation {
    condition     = contains(["schema", "strict"], var.policy_checks)
    error_message = "policy_checks must be schema or strict. Got \"${var.policy_checks}\"."
  }
}

variable "rules" {
  description = "Routing rules of a gateway with protocol http, by label. The lowest priority wins. paths are target labels and principals are ARNs of AWS roles or users (* allowed). Without both, the rule fits every request. Send it to one target, or split it between two with weights that add up to 100."
  type = map(object({
    priority    = number
    description = optional(string)
    paths       = optional(list(string), [])
    principals  = optional(list(string), [])
    target      = optional(string)
    split       = optional(map(number), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.rules) == 0 || var.protocol == "http"
    error_message = "rules work only with protocol http. Got protocol \"${var.protocol}\"."
  }

  validation {
    condition     = length(var.rules) <= 20 && length(distinct([for rule in values(var.rules) : rule.priority])) == length(var.rules) && alltrue([for rule in values(var.rules) : rule.priority >= 1 && rule.priority <= 1000000 && floor(rule.priority) == rule.priority])
    error_message = "rules: at most 20, each with its own priority, a whole number from 1 to 1000000. Got ${length(var.rules)} rules with the priorities ${join(", ", [for rule in values(var.rules) : rule.priority])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.rules) : (rule.target != null) != (length(rule.split) > 0) && alltrue([for label in concat(rule.paths, keys(rule.split), rule.target == null ? [] : [rule.target]) : contains(keys(var.targets), label)])])
    error_message = "rules need exactly one of target and split, and paths, target and split take labels of targets. Invalid: ${join(", ", [for label, rule in var.rules : label if !((rule.target != null) != (length(rule.split) > 0) && alltrue([for name in concat(rule.paths, keys(rule.split), rule.target == null ? [] : [rule.target]) : contains(keys(var.targets), name)]))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.rules) : length(rule.split) == 0 || length(rule.split) == 2 && sum(concat([0], values(rule.split))) == 100 && alltrue([for label, weight in rule.split : weight >= 1 && weight <= 99 && floor(weight) == weight && length(label) <= 64])])
    error_message = "rules split takes exactly two targets, with labels of at most 64 characters and whole weights from 1 to 99 that add up to 100. Invalid: ${join(", ", [for label, rule in var.rules : label if !(length(rule.split) == 0 || length(rule.split) == 2 && sum(concat([0], values(rule.split))) == 100 && alltrue([for name, weight in rule.split : weight >= 1 && weight <= 99 && floor(weight) == weight && length(name) <= 64]))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.rules) : length(rule.paths) <= 10 && length(rule.principals) <= 100 && (length(rule.principals) == 0 || var.authorizer == "iam") && alltrue([for arn in rule.principals : can(regex("^arn:aws[a-zA-Z-]*:(iam::([0-9]{12}|\\*):(user|role)|sts::([0-9]{12}|\\*):assumed-role)/[a-zA-Z0-9_+=,.@*?/-]+$", arn))]) && (rule.description == null ? true : length(rule.description) >= 1 && length(rule.description) <= 256)])
    error_message = "rules take at most 10 paths and 100 principals, which are ARNs of AWS roles or users and need authorizer iam, and a description of 1 to 256 characters. Invalid: ${join(", ", [for label, rule in var.rules : label if !(length(rule.paths) <= 10 && length(rule.principals) <= 100 && (length(rule.principals) == 0 || var.authorizer == "iam") && alltrue([for arn in rule.principals : can(regex("^arn:aws[a-zA-Z-]*:(iam::([0-9]{12}|\\*):(user|role)|sts::([0-9]{12}|\\*):assumed-role)/[a-zA-Z0-9_+=,.@*?/-]+$", arn))]) && (rule.description == null ? true : length(rule.description) >= 1 && length(rule.description) <= 256))])}."
  }
}

variable "rate_limits" {
  description = "How many requests are allowed, by label. by is what to count: target, tool, caller, or a claim of the token such as $.context.jwt.team. Each limit names values for these in match (left out or * means every value, each with its own count) and sets requests_per_second, requests_per_minute or connections. 0 blocks."
  type = map(object({
    description = optional(string)
    by          = list(string)
    limits = list(object({
      match               = optional(map(string), {})
      requests_per_second = optional(number)
      requests_per_minute = optional(number)
      connections         = optional(number)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.rate_limits) <= 50 && alltrue([for label, limit in var.rate_limits : can(regex("^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,62}[a-zA-Z0-9]$", label)) && length(coalesce(limit.description, "-")) <= 512])
    error_message = "rate_limits: at most 50, with labels of 2 to 64 letters, digits, _ . and - that start and end with a letter or digit, and a description of at most 512 characters. Invalid: ${join(", ", [for label, limit in var.rate_limits : label if !(can(regex("^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,62}[a-zA-Z0-9]$", label)) && length(coalesce(limit.description, "-")) <= 512)])}."
  }

  validation {
    condition     = alltrue([for limit in values(var.rate_limits) : length(limit.by) >= 1 && length(limit.by) <= 10 && length(distinct(limit.by)) == length(limit.by) && alltrue([for key in limit.by : contains(["target", "tool", "caller"], key) || can(regex(var.authorizer == "iam" ? "^\\$\\.context\\.iam\\.sourceIdentity$" : "^\\$\\.context\\.jwt\\.[a-zA-Z_][a-zA-Z0-9_.-]{0,61}[a-zA-Z0-9_]$", key))])])
    error_message = "rate_limits by takes 1 to 10 different names: target, tool, caller, $.context.iam.sourceIdentity (authorizer iam) and $.context.jwt.<claim> (authorizer jwt). Got: ${join("; ", [for label, limit in var.rate_limits : "${label} = ${join(", ", limit.by)}"])}."
  }

  validation {
    condition     = length(distinct([for limit in values(var.rate_limits) : join(" ", limit.by)])) == length(var.rate_limits)
    error_message = "rate_limits must not have two entries with the same by: put all limits into one entry."
  }

  validation {
    condition = alltrue([for limit in values(var.rate_limits) : length(limit.limits) >= 1 && length(limit.limits) <= 1000 && alltrue([for entry in limit.limits :
      (entry.requests_per_second == null || entry.requests_per_minute == null) && length([for rate in [entry.requests_per_second, entry.requests_per_minute, entry.connections] : rate if rate != null]) > 0 && alltrue([for rate in [entry.requests_per_second, entry.requests_per_minute, entry.connections] : rate == null ? true : rate >= 0 && rate <= 10000000 && floor(rate) == rate])
    ])])
    error_message = "rate_limits limits: 1 to 1000 entries, each with one of requests_per_second and requests_per_minute, or connections, as whole numbers from 0 to 10000000. Invalid: ${join(", ", [for label, limit in var.rate_limits : label if !(length(limit.limits) >= 1 && length(limit.limits) <= 1000 && alltrue([for entry in limit.limits : (entry.requests_per_second == null || entry.requests_per_minute == null) && length([for rate in [entry.requests_per_second, entry.requests_per_minute, entry.connections] : rate if rate != null]) > 0 && alltrue([for rate in [entry.requests_per_second, entry.requests_per_minute, entry.connections] : rate == null ? true : rate >= 0 && rate <= 10000000 && floor(rate) == rate])]))])}."
  }

  validation {
    condition = alltrue([for limit in values(var.rate_limits) : alltrue([for entry in limit.limits :
      length(setsubtract(keys(entry.match), limit.by)) == 0 && alltrue([for index, key in limit.by : index == 0 || lookup(entry.match, key, "*") == "*" || lookup(entry.match, limit.by[max(index - 1, 0)], "*") != "*"]) && alltrue([for key, value in entry.match : length(value) >= 1 && length(value) <= 256 && (key != "target" || value == "*" || contains(keys(var.targets), value)) && (key != "tool" || value == "*" || value == "x_amz_bedrock_agentcore_search" || strcontains(value, "___") && contains(keys(var.targets), split("___", value)[0]))])
    ]) && length(distinct([for entry in limit.limits : join(" ", [for key in limit.by : lookup(entry.match, key, "*")])])) == length(limit.limits)])
    error_message = "rate_limits match: only names from by, a target must be a label of targets, a tool is <target>___<tool>, no two limits for the same values, and after a name that is left out or * all later ones in by must be left out or *. Invalid: ${join(", ", [for label, limit in var.rate_limits : label if !(alltrue([for entry in limit.limits : length(setsubtract(keys(entry.match), limit.by)) == 0 && alltrue([for index, key in limit.by : index == 0 || lookup(entry.match, key, "*") == "*" || lookup(entry.match, limit.by[max(index - 1, 0)], "*") != "*"]) && alltrue([for key, value in entry.match : length(value) >= 1 && length(value) <= 256 && (key != "target" || value == "*" || contains(keys(var.targets), value)) && (key != "tool" || value == "*" || value == "x_amz_bedrock_agentcore_search" || strcontains(value, "___") && contains(keys(var.targets), split("___", value)[0]))])]) && length(distinct([for entry in limit.limits : join(" ", [for key in limit.by : lookup(entry.match, key, "*")])])) == length(limit.limits))])}."
  }
}

variable "interceptors" {
  description = "Your own Lambda functions in the way: request runs before the target is called, response before the answer goes back. pass_headers also gives them the headers, with the token of the caller."
  type = object({
    request  = optional(object({ function_arn = string, pass_headers = optional(bool, false) }))
    response = optional(object({ function_arn = string, pass_headers = optional(bool, false) }))
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for part in [var.interceptors.request, var.interceptors.response] : part == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[a-zA-Z0-9_-]+(:[a-zA-Z0-9_$-]+)?$", part.function_arn))])
    error_message = "interceptors function_arn must be the ARN of a Lambda function. Got: ${join(", ", [for part in [var.interceptors.request, var.interceptors.response] : part.function_arn if part != null])}."
  }
}

variable "shared_with" {
  description = "Roles of other accounts that may call the gateway, by label. Only exact role ARNs, and only with authorizer iam. Their own policy must allow it too."
  type        = map(object({ role_arn = string }))
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.shared_with) == 0 || var.authorizer == "iam"
    error_message = "shared_with works only with authorizer iam. With jwt the token decides who may call, from every account: give the other side a client in your identity provider."
  }

  validation {
    condition     = alltrue([for share in values(var.shared_with) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[a-zA-Z0-9+=,.@_/-]+$", share.role_arn))])
    error_message = "shared_with role_arn must be the exact ARN of one role, not * and not a whole account. Invalid: ${join(", ", [for label, share in var.shared_with : label if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[a-zA-Z0-9+=,.@_/-]+$", share.role_arn))])}."
  }
}

variable "encryption" {
  description = "Encryption at rest of the gateway, the policies and the logs: customer_key uses kms_key_arn, aws_key uses a key of AWS. A change makes a new policy engine, not a new gateway."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\". AWS always encrypts, so there is no off."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key. Required while encryption is customer_key. Create it with security/kms and pass its arn. The README has the key policy."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an ID or alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is \"${coalesce(var.kms_key_arn, "null")}\" and encryption is \"${var.encryption}\". Set kms_key_arn with customer_key, and leave it out with aws_key."
  }
}

variable "role" {
  description = "Own role of the gateway in place of the one that the module makes. The README lists the rights that it needs."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role. Got \"${try(coalesce(var.role.arn, "null"), "null")}\"."
  }
}

variable "managed_policy_arns" {
  description = "More policies for the role that the module makes, such as the rights of a Smithy target."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies. Invalid: ${join(", ", [for arn in var.managed_policy_arns : coalesce(arn, "null") if !can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])}."
  }

  validation {
    condition     = var.role == null || length(var.managed_policy_arns) == 0
    error_message = "managed_policy_arns belong to the role of the module. With an own role, attach them there."
  }
}

variable "permissions_boundary_arn" {
  description = "Policy that limits what the role of the module can do."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn)) && var.role == null
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy, and belongs to the role of the module, not to an own role. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "logs" {
  description = "Log of the requests, with questions and answers in it. Off by default. retention_in_days 0 never deletes."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_in_days)
    error_message = "logs.retention_in_days must be 0 (never deletes) or a value of CloudWatch: 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.logs.retention_in_days}."
  }
}

variable "traces" {
  description = "Send the steps of each request to X-Ray, also the decisions of the policies. Needs CloudWatch Transaction Search in the account."
  type        = bool
  default     = false
  nullable    = false
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. disabled skips single alarms, thresholds changes them. user_errors, latency and denied need an entry in thresholds. The README lists every alarm."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["system_errors", "throttled", "user_errors", "latency", "denied"])) == 0
    error_message = "alarms.disabled and alarms.thresholds take system_errors, throttled, user_errors, latency and denied. Unknown: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["system_errors", "throttled", "user_errors", "latency", "denied"]))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold >= 0, false)])
    error_message = "alarms.thresholds must be 0 or more. Got: ${join(", ", [for key, threshold in var.alarms.thresholds : "${key} = ${coalesce(threshold, "null")}"])}."
  }

  validation {
    condition     = !contains(keys(var.alarms.thresholds), "denied") || length(var.policies) > 0
    error_message = "alarms.thresholds denied counts calls that a policy blocked, and needs policies."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:.+$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }
}
