locals {
  tool_patterns = merge(
    var.gateway == null ? {} : { gateway = var.tools.gateway == null ? [] : tolist(var.tools.gateway) },
    { for label, gateway in var.gateways : label => tolist(gateway.tools) },
    { for label, server in var.mcp_servers : label => tolist(server.tools) },
    var.browser == null ? {} : { browser = [] },
    var.code_interpreter == null ? {} : { code_interpreter = [] },
    { for name in keys(var.functions) : name => [] },
  )

  allowed_tools = concat(
    sort(var.tools.builtin == null ? ["todo_write"] : tolist(var.tools.builtin)),
    flatten([for label, patterns in local.tool_patterns : length(patterns) == 0 ? ["@${label}"] : [for pattern in sort(patterns) : "@${label}/${pattern}"]]),
  )

  gateway_arns = merge(var.gateway == null ? {} : { gateway = local.gateway_arn }, { for label, gateway in var.gateways : label => gateway.arn })

  guardrail_params = var.guardrail == null ? {} : {
    guardrailConfig = { guardrailIdentifier = var.guardrail.arn, guardrailVersion = var.guardrail.version, trace = var.guardrail.trace }
  }

  model_params = var.guardrail == null ? try(var.model.additional_params, null) : jsonencode(merge(try(jsondecode(var.model.additional_params), {}), local.guardrail_params))
}

resource "terraform_data" "new_agent" {
  input = "${var.jwt == null ? "iam" : "jwt"}:${local.agent_name}"
}

locals {
  model_kinds = { bedrock = "BedrockModelConfig", openai = "OpenAiModelConfig", gemini = "GeminiModelConfig", litellm = "LiteLlmModelConfig" }

  harness_tools = concat(
    [for label, arn in local.gateway_arns : { Type = "agentcore_gateway", Name = label, Config = { AgentCoreGateway = { GatewayArn = arn, OutboundAuth = { AwsIam = {} } } } }],
    [for label, server in var.mcp_servers : {
      Type = "remote_mcp"
      Name = label
      Config = { RemoteMcp = { for key, value in {
        Url     = server.url
        Headers = length(server.headers) == 0 ? null : { for header, api_key in server.headers : header => "$${${aws_bedrockagentcore_api_key_credential_provider.this[api_key].credential_provider_arn}}" }
      } : key => value if value != null } }
    }],
    var.browser == null ? [] : [{ Type = "agentcore_browser", Name = "browser", Config = { AgentCoreBrowser = { BrowserArn = local.browser_arn } } }],
    var.code_interpreter == null ? [] : [{ Type = "agentcore_code_interpreter", Name = "code_interpreter", Config = { AgentCoreCodeInterpreter = { CodeInterpreterArn = local.sandbox_arn } } }],
    [for name, function in var.functions : { Type = "inline_function", Name = name, Config = { InlineFunction = { Description = function.description, InputSchema = jsondecode(function.parameters) } } }],
  )

  harness_skills = concat(
    length(local.skills.aws) == 0 ? [] : [{ AwsSkills = { Paths = sort(local.skills.aws) } }],
    [for skill in local.skills.s3 : { S3 = { Uri = "s3://${skill.bucket}/${skill.prefix}" } }],
    [for skill in local.skills.git : { Git = { for key, value in {
      Url  = skill.url
      Path = skill.path
      Auth = skill.api_key == null ? null : { for key, value in {
        CredentialArn = aws_bedrockagentcore_api_key_credential_provider.this[skill.api_key].credential_provider_arn
        Username      = skill.username
      } : key => value if value != null }
    } : key => value if value != null } }],
    [for path in sort(local.skills.paths) : { Path = path }],
  )

  harness_login = var.jwt == null ? null : { CustomJWTAuthorizer = { for key, value in {
    DiscoveryUrl    = var.jwt.discovery_url
    AllowedAudience = length(var.jwt.audiences) == 0 ? null : sort(var.jwt.audiences)
    AllowedClients  = length(var.jwt.clients) == 0 ? null : sort(var.jwt.clients)
    AllowedScopes   = length(var.jwt.scopes) == 0 ? null : sort(var.jwt.scopes)
    CustomClaims = length(var.jwt.claims) == 0 ? null : [for name, claim in var.jwt.claims : {
      InboundTokenClaimName      = name
      InboundTokenClaimValueType = claim.value == null ? "STRING_ARRAY" : "STRING"
      AuthorizingClaimMatchValue = {
        ClaimMatchOperator = claim.value == null ? "CONTAINS_ANY" : "EQUALS"
        ClaimMatchValue    = { for key, value in { MatchValueString = claim.value, MatchValueStringList = claim.value == null ? sort(claim.any_of) : null } : key => value if value != null }
      }
    }]
  } : key => value if value != null } }

  harness_memory = { for key, value in {
    Disabled = var.memory == null ? {} : null
    AgentCoreMemoryConfiguration = var.memory == null ? null : { for key, value in {
      Arn             = local.memory_arn
      MessagesCount   = var.memory.messages
      RetrievalConfig = length(local.known_strategies) == 0 ? null : local.memory_searches
    } : key => value if value != null }
  } : key => value if value != null }
}

resource "aws_cloudcontrolapi_resource" "harness" {
  count = local.is_harness ? 1 : 0

  type_name = "AWS::BedrockAgentCore::Harness"

  desired_state = jsonencode({ for key, value in {
    HarnessName          = local.agent_name
    ExecutionRoleArn     = local.role_arn
    SystemPrompt         = [{ Text = var.system_prompt }]
    AllowedTools         = local.allowed_tools
    Tools                = local.harness_tools
    Skills               = local.harness_skills
    MaxIterations        = coalesce(var.limits.max_iterations, 75)
    MaxTokens            = var.limits.max_tokens
    TimeoutSeconds       = coalesce(var.limits.timeout_seconds, 3600)
    EnvironmentVariables = merge(var.environment_variables, { AGENT_NAME = local.agent_name })
    Memory               = local.harness_memory
    Truncation           = { Strategy = "summarization", Config = { Summarization = { PreserveRecentMessages = 10, SummaryRatio = 0.25 } } }
    Tags                 = [for name, tag in merge(data.aws_default_tags.current.tags, local.tags) : { Key = name, Value = tag }]

    Model = { (local.model_kinds[var.model.provider]) = { for key, value in {
      ModelId          = var.model.id
      ApiKeyArn        = local.model_key == null ? null : aws_bedrockagentcore_api_key_credential_provider.this["model"].credential_provider_arn
      ApiBase          = var.model.api_base
      ApiFormat        = var.model.provider == "bedrock" ? coalesce(var.model.api_format, "converse_stream") : var.model.provider == "openai" ? coalesce(var.model.api_format, "responses") : null
      MaxTokens        = var.model.max_tokens
      Temperature      = var.model.temperature
      TopP             = var.model.top_p
      TopK             = var.model.top_k
      AdditionalParams = local.model_params == null ? null : jsondecode(local.model_params)
    } : key => value if value != null } }

    Environment = { AgentCoreRuntimeEnvironment = {
      LifecycleConfiguration = { IdleRuntimeSessionTimeout = var.limits.idle_seconds, MaxLifetime = var.limits.max_lifetime_seconds }
      NetworkConfiguration = { for key, value in {
        NetworkMode       = var.network == null ? "PUBLIC" : "VPC"
        NetworkModeConfig = var.network == null ? null : { Subnets = sort(var.network.subnet_ids), SecurityGroups = sort(var.network.security_group_ids) }
      } : key => value if value != null }
    } }

    EnvironmentArtifact     = var.container == null ? null : { ContainerConfiguration = { ContainerUri = var.container.image_uri } }
    AuthorizerConfiguration = local.harness_login
  } : key => value if value != null })

  lifecycle {
    replace_triggered_by = [terraform_data.new_agent]

    precondition {
      condition     = split(":", local.role_arn)[4] == local.account_id
      error_message = "role.arn must be a role of this account, ${local.account_id}. Got ${local.role_arn}."
    }

    precondition {
      condition     = alltrue([for tool in local.allowed_tools : length(tool) <= 64])
      error_message = "Names of tools with their label take at most 64 characters. Too long: ${join(", ", [for tool in local.allowed_tools : tool if length(tool) > 64])}."
    }

    postcondition {
      condition     = var.limits.max_tokens != null || try(jsondecode(self.properties).MaxTokens, null) == null
      error_message = "limits.max_tokens is empty, but the agent has a limit of ${try(jsondecode(self.properties).MaxTokens, 0)}, and AWS cannot remove it. Set a high number."
    }
  }

  depends_on = [time_sleep.role_rights, aws_bedrockagentcore_memory_strategy.this]
}

resource "terraform_data" "harness_runtime" {
  count = local.is_harness ? 1 : 0

  input = {
    arn  = try(jsondecode(aws_cloudcontrolapi_resource.harness[0].properties).Environment.AgentCoreRuntimeEnvironment.AgentRuntimeArn, null)
    id   = try(jsondecode(aws_cloudcontrolapi_resource.harness[0].properties).Environment.AgentCoreRuntimeEnvironment.AgentRuntimeId, null)
    name = try(jsondecode(aws_cloudcontrolapi_resource.harness[0].properties).Environment.AgentCoreRuntimeEnvironment.AgentRuntimeName, null)
  }

  lifecycle {
    ignore_changes       = [input]
    replace_triggered_by = [aws_cloudcontrolapi_resource.harness[0].id]

    precondition {
      condition     = length(local.other_settings) == 0
      error_message = "The harness ${local.agent_name} has other settings in AWS than in the code: ${join(", ", local.other_settings)}. An apply failed, or somebody changed it by hand, and a new apply does not repair it. See \"When AWS and the code differ\" in the README. If AWS only writes a value in another way, set uncompared_settings = ${jsonencode(local.other_settings)}."
    }
  }
}

locals {
  other_settings = [for key, same in local.same_settings : key if !same && !contains(var.uncompared_settings, key)]

  wanted = local.is_harness ? jsondecode(aws_cloudcontrolapi_resource.harness[0].desired_state) : null
  actual = local.is_harness ? jsondecode(aws_cloudcontrolapi_resource.harness[0].properties) : null

  same_settings = !can(local.actual.HarnessName) ? {} : merge(
    { for key in ["ExecutionRoleArn", "SystemPrompt", "AllowedTools", "MaxIterations", "MaxTokens", "TimeoutSeconds", "EnvironmentVariables", "EnvironmentArtifact"] : key =>
      jsonencode(try(local.wanted[key], null)) == jsonencode(try(local.actual[key], null)) if key != "MaxTokens" || can(local.wanted.MaxTokens)
    },
    {
      Tools = length(local.wanted.Tools) == length(try(local.actual.Tools, [])) && alltrue(flatten([for index, tool in local.wanted.Tools : [
        for kind, config in tool.Config : [for key, value in config : try(tool.Name == local.actual.Tools[index].Name && jsonencode(value) == jsonencode(local.actual.Tools[index].Config[kind][key]), false)]
      ]]))
      Skills = length(local.wanted.Skills) == length(try(local.actual.Skills, [])) && alltrue(flatten([for index, skill in local.wanted.Skills : [
        for kind, source in skill : kind == "Path" ? [try(source == local.actual.Skills[index].Path, false)] : [for key, value in source : try(jsonencode(value) == jsonencode(local.actual.Skills[index][kind][key]), false) if key != "Auth"]
      ]]))
      Model = alltrue(flatten([for kind, config in local.wanted.Model : [
        for key, value in config : try(contains(["Temperature", "TopP"], key) ? abs(value - local.actual.Model[kind][key]) < 0.001 : jsonencode(value) == jsonencode(local.actual.Model[kind][key]), false)
      ]]))
      Memory = var.memory == null ? !can(local.actual.Memory.AgentCoreMemoryConfiguration.Arn) && !can(local.actual.Memory.ManagedMemoryConfiguration.Arn) : alltrue(concat(
        [for key in ["Arn", "MessagesCount"] : jsonencode(try(local.wanted.Memory.AgentCoreMemoryConfiguration[key], null)) == jsonencode(try(local.actual.Memory.AgentCoreMemoryConfiguration[key], null)) if can(local.wanted.Memory.AgentCoreMemoryConfiguration[key])],
        !can(local.wanted.Memory.AgentCoreMemoryConfiguration.RetrievalConfig) ? [] : [
          jsonencode(keys(local.wanted.Memory.AgentCoreMemoryConfiguration.RetrievalConfig)) == jsonencode(try(keys(local.actual.Memory.AgentCoreMemoryConfiguration.RetrievalConfig), [])),
          alltrue([for namespace, search in try(local.wanted.Memory.AgentCoreMemoryConfiguration.RetrievalConfig, {}) : try(
            search.TopK == local.actual.Memory.AgentCoreMemoryConfiguration.RetrievalConfig[namespace].TopK && abs(search.RelevanceScore - local.actual.Memory.AgentCoreMemoryConfiguration.RetrievalConfig[namespace].RelevanceScore) < 0.001, false
          )]),
        ],
      ))
      Environment = try(
        jsonencode(local.wanted.Environment.AgentCoreRuntimeEnvironment.LifecycleConfiguration) == jsonencode(local.actual.Environment.AgentCoreRuntimeEnvironment.LifecycleConfiguration)
        && local.wanted.Environment.AgentCoreRuntimeEnvironment.NetworkConfiguration.NetworkMode == local.actual.Environment.AgentCoreRuntimeEnvironment.NetworkConfiguration.NetworkMode
        && alltrue([for key in ["Subnets", "SecurityGroups"] : sort(try(local.wanted.Environment.AgentCoreRuntimeEnvironment.NetworkConfiguration.NetworkModeConfig[key], [])) == sort(try(local.actual.Environment.AgentCoreRuntimeEnvironment.NetworkConfiguration.NetworkModeConfig[key], []))])
      , false)
      AuthorizerConfiguration = var.jwt == null ? !can(local.actual.AuthorizerConfiguration.CustomJWTAuthorizer.DiscoveryUrl) : try(
        local.wanted.AuthorizerConfiguration.CustomJWTAuthorizer.DiscoveryUrl == local.actual.AuthorizerConfiguration.CustomJWTAuthorizer.DiscoveryUrl
        && alltrue([for key in ["AllowedAudience", "AllowedClients", "AllowedScopes"] : sort(try(local.wanted.AuthorizerConfiguration.CustomJWTAuthorizer[key], [])) == sort(try(local.actual.AuthorizerConfiguration.CustomJWTAuthorizer[key], []))])
        && length(try(local.wanted.AuthorizerConfiguration.CustomJWTAuthorizer.CustomClaims, [])) == length(try(local.actual.AuthorizerConfiguration.CustomJWTAuthorizer.CustomClaims, []))
      , false)
    },
  )
}

resource "aws_cloudcontrolapi_resource" "endpoint" {
  for_each = { for name, endpoint in var.endpoints : name => endpoint if local.is_harness }

  type_name = "AWS::BedrockAgentCore::HarnessEndpoint"

  desired_state = jsonencode(merge(
    {
      HarnessId    = local.agent_id
      EndpointName = each.key
      Tags         = [for key, value in merge(data.aws_default_tags.current.tags, local.tags, { Name = "${local.rendered_name}-${each.key}" }) : { Key = key, Value = value }]
    },
    each.value.version == null ? {} : { TargetVersion = tostring(each.value.version) },
    each.value.description == null ? {} : { Description = each.value.description },
  ))

  lifecycle {
    replace_triggered_by = [aws_cloudcontrolapi_resource.harness[0].id]
  }
}
