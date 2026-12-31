locals {
  gateway_urls = merge(
    var.gateway == null ? {} : { gateway = one(module.gateway[*].url) },
    { for label, gateway in var.gateways : label => "https://${element(split("/", gateway.arn), 1)}.gateway.bedrock-agentcore.${split(":", gateway.arn)[3]}.${data.aws_partition.current.dns_suffix}/mcp" },
  )

  part_variables = merge(
    { AGENT_NAME = local.agent_name },
    var.model == null ? {} : { AGENT_MODEL_ID = var.model.id },
    var.guardrail == null ? {} : { AGENT_GUARDRAIL_ARN = var.guardrail.arn, AGENT_GUARDRAIL_VERSION = var.guardrail.version },
    var.memory == null ? {} : { AGENT_MEMORY_ID = local.makes_memory ? aws_bedrockagentcore_memory.this[0].id : local.memory_arn },
    length(local.memory_strategies) == 0 ? {} : { AGENT_MEMORY_STRATEGIES = jsonencode(local.memory_strategies) },
    length(var.memories) == 0 ? {} : { AGENT_MEMORIES = jsonencode({ for label, memory in var.memories : label => {
      id         = memory.arn
      write      = memory.write
      strategies = { for name, strategy in memory.strategies : name => { strategy_id = strategy.strategy_id, namespace = strategy.namespace } }
    } }) },
    length(local.gateway_urls) == 0 ? {} : { AGENT_GATEWAYS = jsonencode(local.gateway_urls) },
    var.browser == null ? {} : { AGENT_BROWSER_ID = element(split("/", local.browser_arn), 1) },
    var.code_interpreter == null ? {} : { AGENT_CODE_INTERPRETER_ID = element(split("/", local.sandbox_arn), 1) },
    length(local.api_keys) == 0 ? {} : { AGENT_API_KEYS = jsonencode({ for label, provider in aws_bedrockagentcore_api_key_credential_provider.this : label => provider.name }) },
    length(var.mcp_servers) == 0 ? {} : { AGENT_MCP_SERVERS = jsonencode({ for label, server in var.mcp_servers : label => { url = server.url, headers = server.headers } }) },
    local.online == null ? {} : { UNIFIED_TRACES_DESTINATION_ENABLED = "true" },
  )
}

resource "aws_bedrockagentcore_agent_runtime" "this" {
  count = local.is_harness ? 0 : 1

  agent_runtime_name      = local.agent_name
  description             = "Agent ${local.rendered_name}"
  role_arn                = local.role_arn
  environment_variables   = merge(var.environment_variables, local.part_variables)
  lifecycle_configuration = [{ idle_runtime_session_timeout = var.limits.idle_seconds, max_lifetime = var.limits.max_lifetime_seconds }]
  tags                    = local.tags

  agent_runtime_artifact {
    dynamic "container_configuration" {
      for_each = var.runtime.code == null ? [var.runtime.image_uri] : []

      content {
        container_uri = container_configuration.value
      }
    }

    dynamic "code_configuration" {
      for_each = var.runtime.code == null ? [] : [var.runtime.code]

      content {
        entry_point = code_configuration.value.entry_point
        runtime     = code_configuration.value.runtime

        code {
          s3 {
            bucket     = code_configuration.value.bucket
            prefix     = code_configuration.value.prefix
            version_id = code_configuration.value.version_id
          }
        }
      }
    }
  }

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

  protocol_configuration {
    server_protocol = upper(var.runtime.protocol)
  }

  dynamic "request_header_configuration" {
    for_each = length(var.runtime.request_headers) == 0 ? [] : [var.runtime.request_headers]

    content {
      request_header_allowlist = request_header_configuration.value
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
      condition     = sum([for name, value in merge(var.environment_variables, local.part_variables) : length(name) + length(value)]) <= 4096
      error_message = "The runtime takes 4 KB of environment variables: names and values of environment_variables, and the AGENT_ variables of the module for ${join(", ", keys(local.part_variables))}. Use fewer or shorter environment_variables, or fewer mcp_servers, gateways, memories and api_keys."
    }
  }

  depends_on = [time_sleep.role_rights]
}

resource "aws_bedrockagentcore_agent_runtime_endpoint" "this" {
  for_each = { for name, endpoint in var.endpoints : name => endpoint if !local.is_harness }

  agent_runtime_id      = aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_id
  name                  = each.key
  agent_runtime_version = each.value.version == null ? null : tostring(each.value.version)
  description           = each.value.description
  tags                  = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
