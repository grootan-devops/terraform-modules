provider "aws" {
  region = "us-east-1"
}

variables {
  application = "gateway-sbx"
  environment = "dev"
  name        = "tools"
}

run "setup" {
  state_key = "setup"

  module {
    source = "./tests/sandbox/key-and-login"
  }
}

run "defaults" {
  state_key = "defaults"

  variables {
    name       = "plain"
    encryption = "aws_key"
  }

  assert {
    condition     = can(regex("^gateway-sbx-dev-plain-[0-9a-z]{10}$", output.id)) && startswith(output.url, "https://")
    error_message = "AWS must create a gateway with its own key."
  }
}

run "complete" {
  variables {
    kms_key_arn = run.setup.kms_key_arn
    mcp         = { instructions = "Test only.", streaming = true, session_timeout_seconds = 900 }

    api_keys = { shop = { secret_arn = run.setup.secret_arns["api"], kms_key_arn = run.setup.kms_key_arn } }

    oauth_clients = {
      crm    = { client_id = "sandbox", secret_arn = run.setup.secret_arns["client"], kms_key_arn = run.setup.kms_key_arn, endpoints = { issuer = "https://login.example.com", authorization = "https://login.example.com/authorize", token = "https://login.example.com/token" } }
      header = { client_id = "sandbox", client_authentication = "CLIENT_SECRET_BASIC", secret_arn = run.setup.secret_arns["client"], kms_key_arn = run.setup.kms_key_arn, endpoints = { issuer = "https://login.example.com", authorization = "https://login.example.com/authorize", token = "https://login.example.com/token" } }
      body   = { client_id = "sandbox", client_authentication = "CLIENT_SECRET_POST", secret_arn = run.setup.secret_arns["client"], kms_key_arn = run.setup.kms_key_arn, endpoints = { issuer = "https://login.example.com", authorization = "https://login.example.com/authorize", token = "https://login.example.com/token" } }
    }

    targets = {
      web = { web_search = { exclude_domains = ["example.net"] } }
      parts = {
        openapi = {
          schema = jsonencode({
            openapi = "3.0.3"
            info    = { title = "Parts", version = "1.0.0" }
            servers = [{ url = "https://parts.example.com" }]
            paths = {
              "/parts" = {
                get = {
                  operationId = "listParts"
                  description = "Lists parts."
                  responses   = { "200" = { description = "Parts", content = { "application/json" = { schema = { type = "object" } } } } }
                }
              }
            }
          })
        }
        login = { type = "api_key", label = "shop", header = "x-api-key" }
      }
    }

    policies    = { parts_only = "permit(principal, action == AgentCore::Action::\"parts___listParts\", resource == AgentCore::Gateway::\"{gateway_arn}\");" }
    rate_limits = { per-target = { by = ["target"], limits = [{ match = { target = "web" }, requests_per_minute = 10 }, { requests_per_second = 5, connections = 5 }] } }
    shared_with = { caller = { role_arn = run.setup.caller_role_arn } }
    logs        = { create = true, retention_in_days = 1 }
    alarms      = { create = true, thresholds = { denied = 1 } }
  }

  assert {
    condition     = length(output.target_ids) == 2 && can(regex(":policy-engine/gateway_sbx_dev_tools_", output.policy_engine_arn)) && length(output.alarm_arns) == 3
    error_message = "AWS must take the key, targets, logins, policy, limits, sharing, logs and alarms."
  }

  assert {
    condition     = length(distinct([for client in aws_bedrockagentcore_oauth2_credential_provider.this : client.credential_provider_arn])) == 3
    error_message = "AWS must take a client secret in a header, in the body, and without a choice."
  }
}

run "enforce" {
  variables {
    kms_key_arn = run.setup.kms_key_arn
    mcp         = { instructions = "Test only.", streaming = true, session_timeout_seconds = 900 }
    targets     = { web = { web_search = {} } }
    policies    = { web_only = "permit(principal, action in AgentCore::Action::\"web\", resource == AgentCore::Gateway::\"{gateway_arn}\");" }
    policy_mode = "ENFORCE"
  }

  assert {
    condition     = output.id == run.complete.id && aws_bedrockagentcore_gateway.this.policy_engine_configuration[0].mode == "ENFORCE"
    error_message = "The same gateway must enforce the new policy, and drop the target, logins, limits and sharing."
  }
}

run "same_policy_label_in_another_gateway" {
  state_key = "second"

  variables {
    name       = "second"
    encryption = "aws_key"
    targets    = { web = { web_search = {} } }
    policies   = { web_only = "permit(principal, action in AgentCore::Action::\"web\", resource == AgentCore::Gateway::\"{gateway_arn}\");" }
  }

  assert {
    condition     = aws_bedrockagentcore_policy.permit["web_only"].name == "gateway_sbx_dev_second_web_only" && output.id != run.complete.id
    error_message = "Two gateways in one account must take the same label for a policy."
  }
}

run "without_policies" {
  variables {
    kms_key_arn = run.setup.kms_key_arn
  }

  assert {
    condition     = output.id == run.complete.id && output.policy_engine_arn == null
    error_message = "The policy engine must go while the gateway stays."
  }
}

run "before_a_new_gateway" {
  state_key = "replace"

  variables {
    name        = "replace"
    encryption  = "aws_key"
    targets     = { web = { web_search = {} } }
    rate_limits = { per-target = { by = ["target"], limits = [{ requests_per_minute = 10 }] } }
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.rate_limit) == 1
    error_message = "AWS must take the limit."
  }
}

run "new_gateway" {
  state_key = "replace"

  variables {
    name        = "replace"
    encryption  = "aws_key"
    mcp         = { tool_search = true }
    targets     = { web = { web_search = {} } }
    rate_limits = { per-target = { by = ["target"], limits = [{ requests_per_minute = 10 }] } }
  }

  assert {
    condition     = output.id != run.before_a_new_gateway.id && jsondecode(aws_cloudcontrolapi_resource.rate_limit["per-target"].desired_state).GatewayIdentifier == output.id
    error_message = "The target and the limit must be made again with the new gateway, in one apply."
  }
}
