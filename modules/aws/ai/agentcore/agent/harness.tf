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
  aws_tools    = toset(concat(var.browser == null ? [] : ["browser"], var.code_interpreter == null ? [] : ["code_interpreter"]))

  guardrail_params = var.guardrail == null ? {} : {
    guardrailConfig = { guardrailIdentifier = var.guardrail.arn, guardrailVersion = var.guardrail.version, trace = var.guardrail.trace }
  }

  model_params = var.guardrail == null ? try(var.model.additional_params, null) : jsonencode(merge(try(jsondecode(var.model.additional_params), {}), local.guardrail_params))
}

resource "terraform_data" "new_agent" {
  input = var.jwt == null ? "iam" : "jwt"
}

resource "aws_bedrockagentcore_harness" "this" {
  count = local.is_harness ? 1 : 0

  harness_name          = local.agent_name
  execution_role_arn    = local.role_arn
  allowed_tools         = local.allowed_tools
  max_iterations        = coalesce(var.limits.max_iterations, 75)
  max_tokens            = var.limits.max_tokens
  timeout_seconds       = coalesce(var.limits.timeout_seconds, 3600)
  environment_variables = merge(var.environment_variables, { AGENT_NAME = local.agent_name })
  tags                  = local.tags

  truncation = [{
    strategy = "summarization"
    config = [{
      sliding_window = null
      summarization  = [{ preserve_recent_messages = 10, summary_ratio = 0.25, summarization_system_prompt = null }]
    }]
  }]

  system_prompt {
    text = var.system_prompt
  }

  model {
    dynamic "bedrock_model_config" {
      for_each = var.model.provider == "bedrock" ? [var.model] : []

      content {
        model_id          = bedrock_model_config.value.id
        api_format        = coalesce(bedrock_model_config.value.api_format, "converse_stream")
        max_tokens        = bedrock_model_config.value.max_tokens
        temperature       = bedrock_model_config.value.temperature
        top_p             = bedrock_model_config.value.top_p
        additional_params = local.model_params
      }
    }

    dynamic "openai_model_config" {
      for_each = var.model.provider == "openai" ? [var.model] : []

      content {
        model_id          = openai_model_config.value.id
        api_key_arn       = aws_bedrockagentcore_api_key_credential_provider.this["model"].credential_provider_arn
        api_format        = coalesce(openai_model_config.value.api_format, "responses")
        max_tokens        = openai_model_config.value.max_tokens
        temperature       = openai_model_config.value.temperature
        top_p             = openai_model_config.value.top_p
        additional_params = local.model_params
      }
    }

    dynamic "gemini_model_config" {
      for_each = var.model.provider == "gemini" ? [var.model] : []

      content {
        model_id          = gemini_model_config.value.id
        api_key_arn       = aws_bedrockagentcore_api_key_credential_provider.this["model"].credential_provider_arn
        max_tokens        = gemini_model_config.value.max_tokens
        temperature       = gemini_model_config.value.temperature
        top_k             = gemini_model_config.value.top_k
        top_p             = gemini_model_config.value.top_p
        additional_params = local.model_params
      }
    }

    dynamic "litellm_model_config" {
      for_each = var.model.provider == "litellm" ? [var.model] : []

      content {
        model_id          = litellm_model_config.value.id
        api_key_arn       = litellm_model_config.value.api_key == null ? null : aws_bedrockagentcore_api_key_credential_provider.this["model"].credential_provider_arn
        api_base          = litellm_model_config.value.api_base
        max_tokens        = litellm_model_config.value.max_tokens
        temperature       = litellm_model_config.value.temperature
        top_p             = litellm_model_config.value.top_p
        additional_params = local.model_params
      }
    }
  }

  environment {
    agentcore_runtime_environment {
      lifecycle_configuration = [{ idle_runtime_session_timeout = var.limits.idle_seconds, max_lifetime = var.limits.max_lifetime_seconds }]

      network_configuration {
        network_mode = var.network == null ? "PUBLIC" : "VPC"

        dynamic "network_mode_config" {
          for_each = var.network == null ? [] : [var.network]

          content {
            subnets         = network_mode_config.value.subnet_ids
            security_groups = network_mode_config.value.security_group_ids
          }
        }
      }
    }
  }

  dynamic "environment_artifact" {
    for_each = var.container == null ? [] : [var.container]

    content {
      container_configuration {
        container_uri = environment_artifact.value.image_uri
      }
    }
  }

  memory {
    dynamic "disabled" {
      for_each = var.memory == null ? [true] : []
      content {}
    }

    dynamic "agentcore_memory_configuration" {
      for_each = var.memory == null ? [] : [true]

      content {
        arn            = local.memory_arn
        messages_count = var.memory.messages

        dynamic "retrieval_config" {
          for_each = local.memory_search

          content {
            map_block_key   = retrieval_config.value.namespace
            strategy_id     = retrieval_config.value.strategy_id
            top_k           = 10
            relevance_score = 0.25
          }
        }
      }
    }
  }

  dynamic "tool" {
    for_each = local.gateway_arns

    content {
      type = "agentcore_gateway"
      name = tool.key

      config {
        agentcore_gateway {
          gateway_arn = tool.value

          outbound_auth {
            aws_iam = true
          }
        }
      }
    }
  }

  dynamic "tool" {
    for_each = var.mcp_servers

    content {
      type = "remote_mcp"
      name = tool.key

      config {
        remote_mcp {
          url     = tool.value.url
          headers = length(tool.value.headers) == 0 ? null : { for header, label in tool.value.headers : header => "$${${aws_bedrockagentcore_api_key_credential_provider.this[label].credential_provider_arn}}" }
        }
      }
    }
  }

  dynamic "tool" {
    for_each = local.aws_tools

    content {
      type = "agentcore_${tool.key}"
      name = tool.key

      dynamic "config" {
        for_each = [tool.key]

        content {
          dynamic "agentcore_browser" {
            for_each = config.value == "browser" ? [local.browser_arn] : []

            content {
              browser_arn = agentcore_browser.value
            }
          }

          dynamic "agentcore_code_interpreter" {
            for_each = config.value == "code_interpreter" ? [local.sandbox_arn] : []

            content {
              code_interpreter_arn = agentcore_code_interpreter.value
            }
          }
        }
      }
    }
  }

  dynamic "tool" {
    for_each = var.functions

    content {
      type = "inline_function"
      name = tool.key

      config {
        inline_function {
          description  = tool.value.description
          input_schema = tool.value.parameters
        }
      }
    }
  }

  dynamic "skill" {
    for_each = length(local.skills.aws) > 0 ? [sort(local.skills.aws)] : []

    content {
      aws_skills {
        paths = skill.value
      }
    }
  }

  dynamic "skill" {
    for_each = local.skills.s3

    content {
      s3 {
        uri = "s3://${skill.value.bucket}/${skill.value.prefix}"
      }
    }
  }

  dynamic "skill" {
    for_each = local.skills.git

    content {
      git {
        url  = skill.value.url
        path = skill.value.path

        dynamic "auth" {
          for_each = skill.value.api_key == null ? [] : [skill.value]

          content {
            credential_arn = aws_bedrockagentcore_api_key_credential_provider.this[auth.value.api_key].credential_provider_arn
            username       = auth.value.username
          }
        }
      }
    }
  }

  dynamic "skill" {
    for_each = sort(local.skills.paths)

    content {
      path = skill.value
    }
  }

  dynamic "authorizer_configuration" {
    for_each = var.jwt == null ? [] : [var.jwt]

    content {
      custom_jwt_authorizer {
        discovery_url    = authorizer_configuration.value.discovery_url
        allowed_audience = length(authorizer_configuration.value.audiences) == 0 ? null : authorizer_configuration.value.audiences
        allowed_clients  = length(authorizer_configuration.value.clients) == 0 ? null : authorizer_configuration.value.clients
        allowed_scopes   = length(authorizer_configuration.value.scopes) == 0 ? null : authorizer_configuration.value.scopes

        dynamic "custom_claim" {
          for_each = authorizer_configuration.value.claims

          content {
            inbound_token_claim_name       = custom_claim.key
            inbound_token_claim_value_type = custom_claim.value.value == null ? "STRING_ARRAY" : "STRING"

            authorizing_claim_match_value {
              claim_match_operator = custom_claim.value.value == null ? "CONTAINS_ANY" : "EQUALS"

              claim_match_value {
                match_value_string      = custom_claim.value.value
                match_value_string_list = custom_claim.value.value == null ? custom_claim.value.any_of : null
              }
            }
          }
        }
      }
    }
  }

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
      condition     = var.limits.max_tokens != null || self.max_tokens == null
      error_message = "limits.max_tokens is empty, but the agent has a limit of ${coalesce(self.max_tokens, 0)}, and AWS cannot remove it. Set a high number."
    }
  }

  depends_on = [module.role, aws_bedrockagentcore_memory_strategy.this]
}

resource "aws_cloudcontrolapi_resource" "endpoint" {
  for_each = { for name, endpoint in var.endpoints : name => endpoint if local.is_harness }

  type_name = "AWS::BedrockAgentCore::HarnessEndpoint"

  desired_state = jsonencode(merge(
    {
      HarnessId    = aws_bedrockagentcore_harness.this[0].harness_id
      EndpointName = each.key
      Tags         = [for key, value in merge(local.tags, { Name = "${local.rendered_name}-${each.key}" }) : { Key = key, Value = value }]
    },
    each.value.version == null ? {} : { TargetVersion = tostring(each.value.version) },
    each.value.description == null ? {} : { Description = each.value.description },
  ))

  lifecycle {
    replace_triggered_by = [aws_bedrockagentcore_harness.this[0].harness_id]
  }
}
