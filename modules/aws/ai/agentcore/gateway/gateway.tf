resource "terraform_data" "new_gateway" {
  input = { protocol = var.protocol, tool_search = var.mcp.tool_search }
}

resource "aws_bedrockagentcore_gateway" "this" {
  name            = local.gateway_name
  description     = var.description
  role_arn        = local.role_arn
  kms_key_arn     = var.kms_key_arn
  protocol_type   = var.protocol == "mcp" ? "MCP" : null
  authorizer_type = var.authorizer == "iam" ? "AWS_IAM" : "CUSTOM_JWT"
  exception_level = var.error_details ? "DEBUG" : null

  dynamic "authorizer_configuration" {
    for_each = var.jwt == null ? [] : [var.jwt]

    content {
      custom_jwt_authorizer {
        discovery_url    = authorizer_configuration.value.discovery_url
        allowed_audience = length(authorizer_configuration.value.audiences) > 0 ? authorizer_configuration.value.audiences : null
        allowed_clients  = length(authorizer_configuration.value.clients) > 0 ? authorizer_configuration.value.clients : null
        allowed_scopes   = length(authorizer_configuration.value.scopes) > 0 ? authorizer_configuration.value.scopes : null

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

  dynamic "protocol_configuration" {
    for_each = var.protocol == "mcp" ? [var.mcp] : []

    content {
      mcp {
        instructions       = protocol_configuration.value.instructions
        search_type        = protocol_configuration.value.tool_search ? "SEMANTIC" : null
        supported_versions = protocol_configuration.value.versions

        dynamic "session_configuration" {
          for_each = protocol_configuration.value.session_timeout_seconds == null ? [] : [protocol_configuration.value.session_timeout_seconds]

          content {
            session_timeout_in_seconds = session_configuration.value
          }
        }

        dynamic "streaming_configuration" {
          for_each = protocol_configuration.value.streaming ? [true] : []

          content {
            enable_response_streaming = true
          }
        }
      }
    }
  }

  dynamic "interceptor_configuration" {
    for_each = local.interceptors

    content {
      interception_points = [interceptor_configuration.value.point]

      interceptor {
        lambda {
          arn = interceptor_configuration.value.function_arn
        }
      }

      input_configuration {
        pass_request_headers = interceptor_configuration.value.pass_headers
      }
    }
  }

  dynamic "policy_engine_configuration" {
    for_each = aws_bedrockagentcore_policy_engine.this

    content {
      arn  = policy_engine_configuration.value.policy_engine_arn
      mode = var.policy_mode
    }
  }

  tags = local.tags

  depends_on = [time_sleep.role_rights, data.aws_kms_key.this]

  lifecycle {
    replace_triggered_by = [terraform_data.new_gateway]

    precondition {
      condition     = !var.mcp.tool_search || contains(local.tool_search_regions, data.aws_region.current.region)
      error_message = "mcp.tool_search does not exist in ${data.aws_region.current.region}. AWS has it in ${join(", ", local.tool_search_regions)}."
    }
  }
}

resource "aws_bedrockagentcore_resource_policy" "this" {
  count = length(var.shared_with) > 0 ? 1 : 0

  resource_arn = aws_bedrockagentcore_gateway.this.gateway_arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "CallGateway"
        Effect    = "Allow"
        Principal = { AWS = sort(distinct(values(var.shared_with)[*].role_arn)) }
        Action    = "bedrock-agentcore:InvokeGateway"
        Resource  = aws_bedrockagentcore_gateway.this.gateway_arn
      },
    ]
  })
}
