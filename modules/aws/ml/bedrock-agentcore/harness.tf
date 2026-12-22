resource "aws_bedrockagentcore_harness" "this" {
  harness_name       = local.harness_name
  execution_role_arn = aws_iam_role.harness.arn
  allowed_tools      = local.allowed_tools
  max_iterations     = var.limits.max_iterations
  max_tokens         = var.limits.max_tokens
  timeout_seconds    = var.limits.timeout_seconds

  model {
    dynamic "bedrock_model_config" {
      for_each = var.model.provider == "bedrock" ? [var.model] : []

      content {
        model_id          = bedrock_model_config.value.id
        api_format        = local.api_format
        max_tokens        = bedrock_model_config.value.max_tokens
        temperature       = bedrock_model_config.value.temperature
        top_p             = bedrock_model_config.value.top_p
        additional_params = local.additional_params
      }
    }

    dynamic "openai_model_config" {
      for_each = var.model.provider == "openai" ? [var.model] : []

      content {
        model_id          = openai_model_config.value.id
        api_key_arn       = openai_model_config.value.api_key_arn
        api_format        = local.api_format
        max_tokens        = openai_model_config.value.max_tokens
        temperature       = openai_model_config.value.temperature
        top_p             = openai_model_config.value.top_p
        additional_params = local.additional_params
      }
    }

    dynamic "gemini_model_config" {
      for_each = var.model.provider == "gemini" ? [var.model] : []

      content {
        model_id          = gemini_model_config.value.id
        api_key_arn       = gemini_model_config.value.api_key_arn
        max_tokens        = gemini_model_config.value.max_tokens
        temperature       = gemini_model_config.value.temperature
        top_p             = gemini_model_config.value.top_p
        top_k             = gemini_model_config.value.top_k
        additional_params = local.additional_params
      }
    }

    dynamic "litellm_model_config" {
      for_each = var.model.provider == "litellm" ? [var.model] : []

      content {
        model_id          = litellm_model_config.value.id
        api_key_arn       = litellm_model_config.value.api_key_arn
        api_base          = litellm_model_config.value.api_base
        max_tokens        = litellm_model_config.value.max_tokens
        temperature       = litellm_model_config.value.temperature
        top_p             = litellm_model_config.value.top_p
        additional_params = local.additional_params
      }
    }
  }

  system_prompt {
    text = var.system_prompt
  }

  dynamic "tool" {
    for_each = var.gateway.create ? [local.gateway.gateway_arn] : []

    content {
      name = local.gateway_tool_name
      type = "agentcore_gateway"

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

  # Always set: when it is missing AWS creates a memory with an AWS owned key.
  memory {
    dynamic "managed_memory_configuration" {
      for_each = var.memory.mode == "managed" ? [1] : []

      content {
        encryption_key_arn    = data.aws_kms_key.this.arn
        event_expiry_duration = var.memory.event_expiry_days
      }
    }

    dynamic "agentcore_memory_configuration" {
      for_each = var.memory.mode == "existing" ? [var.memory.arn] : []

      content {
        arn = agentcore_memory_configuration.value
      }
    }

    dynamic "disabled" {
      for_each = var.memory.mode == "disabled" ? [1] : []

      content {}
    }
  }

  environment {
    agentcore_runtime_environment {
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

  dynamic "authorizer_configuration" {
    for_each = var.jwt_authorizer == null ? [] : [var.jwt_authorizer]

    content {
      custom_jwt_authorizer {
        discovery_url    = authorizer_configuration.value.discovery_url
        allowed_audience = length(authorizer_configuration.value.allowed_audience) > 0 ? authorizer_configuration.value.allowed_audience : null
        allowed_clients  = length(authorizer_configuration.value.allowed_clients) > 0 ? authorizer_configuration.value.allowed_clients : null
        allowed_scopes   = length(authorizer_configuration.value.allowed_scopes) > 0 ? authorizer_configuration.value.allowed_scopes : null
      }
    }
  }

  tags = local.tags

  lifecycle {
    precondition {
      condition     = var.guardrail == null ? true : split(":", var.guardrail.arn)[3] == local.region
      error_message = "guardrail.arn ${try(var.guardrail.arn, "null")} must be in Region ${local.region}, where the agent calls the model."
    }

    precondition {
      condition     = var.model.api_key_arn == null ? true : split(":", var.model.api_key_arn)[3] == local.region && split(":", var.model.api_key_arn)[4] == local.account
      error_message = "model.api_key_arn must be in Region ${local.region} and account ${local.account}, where the agent is created."
    }
  }

  depends_on = [
    aws_iam_role_policy.harness,
    aws_bedrockagentcore_gateway_target.lambda,
    aws_bedrockagentcore_gateway_target.knowledge_base,
  ]
}
