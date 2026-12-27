variables {
  application   = "shop"
  environment   = "prod"
  name          = "support"
  model         = { id = "eu.anthropic.claude-sonnet-5-5" }
  system_prompt = "You answer questions about orders."
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_bedrockagentcore_harness" {
    defaults = {
      arn        = "arn:aws:bedrock-agentcore:us-east-1:111122223333:harness/shop_prod_support-a1b2c3d4e5"
      harness_id = "shop_prod_support-a1b2c3d4e5"
      max_tokens = null

      environment_actual = [{
        agentcore_runtime_environment = [{
          agent_runtime_arn        = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/harness_shop_prod_support-f6g7h8i9j0"
          agent_runtime_id         = "harness_shop_prod_support-f6g7h8i9j0"
          agent_runtime_name       = "harness_shop_prod_support"
          filesystem_configuration = []
          lifecycle_configuration  = []
          network_configuration    = []
        }]
      }]
    }
  }

  mock_resource "aws_bedrockagentcore_agent_runtime" {
    defaults = { agent_runtime_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/shop_prod_support-a1b2c3d4e5", agent_runtime_id = "shop_prod_support-a1b2c3d4e5" }
  }

  mock_resource "aws_bedrockagentcore_agent_runtime_endpoint" {
    defaults = { agent_runtime_endpoint_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/shop_prod_support-a1b2c3d4e5/runtime-endpoint/live" }
  }

  mock_resource "aws_bedrockagentcore_memory" {
    defaults = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shop_prod_support-a1b2c3d4e5", id = "shop_prod_support-a1b2c3d4e5" }
  }

  mock_resource "aws_bedrockagentcore_memory_strategy" {
    defaults = { memory_strategy_id = "facts-a1b2c3d4e5" }
  }

  mock_resource "aws_bedrockagentcore_browser" {
    defaults = { browser_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:browser-custom/shop_prod_support-a1b2c3d4e5" }
  }

  mock_resource "aws_bedrockagentcore_code_interpreter" {
    defaults = { code_interpreter_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:code-interpreter-custom/shop_prod_support-a1b2c3d4e5" }
  }

  mock_resource "aws_bedrockagentcore_api_key_credential_provider" {
    defaults = { credential_provider_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/shop-prod-support-docs" }
  }

  mock_resource "aws_bedrockagentcore_evaluator" {
    defaults = { evaluator_id = "shop_prod_support_polite-a1b2c3d4e5" }
  }

  mock_resource "aws_bedrockagentcore_gateway" {
    defaults = { gateway_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/shop-prod-support-a1b2c3d4e5", gateway_id = "shop-prod-support-a1b2c3d4e5", gateway_url = "https://shop-prod-support-a1b2c3d4e5.gateway.bedrock-agentcore.us-east-1.amazonaws.com/mcp" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/vendedlogs/bedrock-agentcore/shop-prod-support/agent" }
  }

  mock_resource "aws_cloudwatch_log_delivery_source" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:delivery-source:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:delivery-destination:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "gov"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-us-gov", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-gov-west-1" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-us-gov:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_bedrockagentcore_harness" {
    defaults = { arn = "arn:aws-us-gov:bedrock-agentcore:us-gov-west-1:111122223333:harness/shop_prod_support-a1b2c3d4e5", harness_id = "shop_prod_support-a1b2c3d4e5", max_tokens = null }
  }
}

run "defaults" {
  command   = apply
  state_key = "defaults"

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].harness_name == "shop_prod_support" && aws_bedrockagentcore_harness.this[0].execution_role_arn == "arn:aws:iam::111122223333:role/mocked" && length(aws_bedrockagentcore_agent_runtime.this) == 0
    error_message = "The default is a harness with the base name and the role of the module."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].allowed_tools == tolist(["todo_write"]) && length(aws_bedrockagentcore_harness.this[0].tool) == 0 && length(aws_bedrockagentcore_harness.this[0].skill) == 0
    error_message = "Only todo_write is allowed, and there are no tools and skills."
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this[0].memory[0].disabled) == 1 && length(aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration) == 0 && length(aws_bedrockagentcore_harness.this[0].memory[0].managed_memory_configuration) == 0
    error_message = "Memory must be off by name, because AWS turns it on when it is left out."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].max_iterations == 75 && aws_bedrockagentcore_harness.this[0].timeout_seconds == 3600 && aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].lifecycle_configuration[0].idle_runtime_session_timeout == 900 && aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].lifecycle_configuration[0].max_lifetime == 28800
    error_message = "The limits are the ones of AWS."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].truncation[0].strategy == "summarization" && aws_bedrockagentcore_harness.this[0].truncation[0].config[0].summarization[0].preserve_recent_messages == 10 && aws_bedrockagentcore_harness.this[0].truncation[0].config[0].summarization[0].summary_ratio == 0.25 && aws_bedrockagentcore_harness.this[0].truncation[0].config[0].sliding_window == null
    error_message = "A long conversation becomes a summary."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].network_configuration[0].network_mode == "PUBLIC" && length(aws_bedrockagentcore_harness.this[0].environment_artifact) == 0 && length(aws_bedrockagentcore_harness.this[0].authorizer_configuration) == 0
    error_message = "Network of AWS, no own image, login with IAM."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].model[0].bedrock_model_config[0].model_id == "eu.anthropic.claude-sonnet-5-5" && aws_bedrockagentcore_harness.this[0].model[0].bedrock_model_config[0].api_format == "converse_stream" && aws_bedrockagentcore_harness.this[0].model[0].bedrock_model_config[0].additional_params == null && aws_bedrockagentcore_harness.this[0].model[0].bedrock_model_config[0].max_tokens == null
    error_message = "The model must reach the harness."
  }

  assert {
    condition     = nonsensitive(aws_bedrockagentcore_harness.this[0].system_prompt[0].text) == "You answer questions about orders." && nonsensitive(aws_bedrockagentcore_harness.this[0].environment_variables) == tomap({ AGENT_NAME = "shop_prod_support" })
    error_message = "The prompt and the name of the agent must reach the harness."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-support", ManagedBy = "Terraform" })
    error_message = "The harness must have the governance tags."
  }

  assert {
    condition     = length(aws_bedrockagentcore_memory.this) + length(aws_bedrockagentcore_browser.this) + length(aws_bedrockagentcore_code_interpreter.this) + length(aws_bedrockagentcore_api_key_credential_provider.this) + length(aws_bedrockagentcore_evaluator.this) + length(aws_bedrockagentcore_online_evaluation_config.this) + length(aws_bedrockagentcore_resource_policy.agent) + length(aws_bedrockagentcore_resource_policy.memory) + length(aws_cloudcontrolapi_resource.endpoint) + length(aws_bedrockagentcore_agent_runtime_endpoint.this) == 0
    error_message = "Every other part must be off."
  }

  assert {
    condition     = length(module.gateway) + length(module.log_group) + length(module.log_export) + length(module.caller_role) + length(module.memory_role) + length(module.browser_role) + length(module.evaluation_role) + length(data.aws_kms_key.this) == 0 && length(output.alarm_arns) == 0
    error_message = "No gateway, logs, more roles, key or alarms."
  }

  assert {
    condition     = module.role[0].name == "shop-prod-support-agent-run-us-east-1" && !strcontains(jsonencode(local.role_statements), "secretsmanager")
    error_message = "The role must have the standard name."
  }

  assert {
    condition     = [for s in local.role_statements : s.Sid] == ["FindLogGroups", "WriteLogs", "LetTracesIn", "WriteTraces", "GetIdentity", "WriteMetrics", "CallModel", "PullPublicImage"]
    error_message = "The role may only write logs, traces and metrics, get its identity and the image of AWS, and call the model."
  }

  assert {
    condition     = jsonencode(one([for s in local.role_statements : s if s.Sid == "CallModel"]).Resource) == jsonencode(["arn:aws:bedrock:us-east-1:111122223333:inference-profile/eu.anthropic.claude-sonnet-5-5", "arn:aws:bedrock:*::foundation-model/anthropic.claude-sonnet-5-5"]) && jsonencode(one([for s in local.role_statements : s if s.Sid == "CallModel"]).Action) == jsonencode(["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"])
    error_message = "The role may call this profile and its model only."
  }

  assert {
    condition     = jsonencode(one([for s in local.role_statements : s if s.Sid == "GetIdentity"]).Resource) == jsonencode(["arn:aws:bedrock-agentcore:us-east-1:111122223333:workload-identity-directory/default", "arn:aws:bedrock-agentcore:us-east-1:111122223333:workload-identity-directory/default/workload-identity/harness_shop_prod_support-*"]) && !strcontains(jsonencode(local.role_statements), "GetWorkloadAccessTokenForUserId")
    error_message = "The role gets only the identity of this agent, and not for a user name without a token."
  }

  assert {
    condition     = one([for s in local.role_statements : s if s.Sid == "WriteLogs"]).Resource[0] == "arn:aws:logs:us-east-1:111122223333:log-group:/aws/bedrock-agentcore/runtimes/harness_shop_prod_support-*" && one([for s in local.role_statements : s if s.Sid == "WriteMetrics"]).Condition == { StringEquals = { "cloudwatch:namespace" = "bedrock-agentcore" } }
    error_message = "Logs go only to the log groups of this agent."
  }

  assert {
    condition     = output.id == "shop_prod_support-a1b2c3d4e5" && output.arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:harness/shop_prod_support-a1b2c3d4e5" && output.name == "shop_prod_support" && output.type == "harness" && output.runtime_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/harness_shop_prod_support-f6g7h8i9j0" && output.role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The outputs must name the harness and the runtime behind it."
  }

  assert {
    condition     = jsondecode(output.invoke_policy_json).Statement[0].Action == ["bedrock-agentcore:InvokeHarness", "bedrock-agentcore:InvokeAgentRuntime"] && jsondecode(output.invoke_policy_json).Statement[0].Resource == ["arn:aws:bedrock-agentcore:us-east-1:111122223333:harness/shop_prod_support-a1b2c3d4e5", "arn:aws:bedrock-agentcore:us-east-1:111122223333:harness/shop_prod_support-a1b2c3d4e5/harness-endpoint/DEFAULT"]
    error_message = "A caller may only call this harness, and may not run commands in it."
  }

  assert {
    condition     = output.memory_id == null && output.memory_arn == null && output.gateway_arn == null && output.gateway_url == null && output.browser_arn == null && output.code_interpreter_arn == null && output.caller_role_arn == null && output.endpoint_arns == tomap({ DEFAULT = "arn:aws:bedrock-agentcore:us-east-1:111122223333:harness/shop_prod_support-a1b2c3d4e5/harness-endpoint/DEFAULT" })
    error_message = "Outputs of parts that are off must be null."
  }
}

run "harness_with_every_part" {
  command   = apply
  state_key = "on_off"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    agent_name  = "orders_agent"

    model = {
      id                = "arn:aws:bedrock:us-east-1:111122223333:application-inference-profile/a1b2c3d4e5f6"
      invoke_arns       = ["arn:aws:bedrock:us-east-1:111122223333:application-inference-profile/a1b2c3d4e5f6", "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
      max_tokens        = 2048
      temperature       = 0.2
      top_p             = 0.9
      additional_params = jsonencode({ top = "value" })
    }

    guardrail             = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc123def456", version = "3", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", trace = "enabled" }
    tools                 = { builtin = ["read", "shell"] }
    gateways              = { shared = { arn = "arn:aws:bedrock-agentcore:us-east-1:444455556666:gateway/tools-a1b2c3d4e5", tools = ["orders___*"] }, open = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/open-a1b2c3d4e5" } }
    api_keys              = { docs = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:docs-a1b2c3", json_key = "token", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
    mcp_servers           = { docs = { url = "https://mcp.example.com/mcp", headers = { Authorization = "docs" }, tools = ["search"] }, free = { url = "https://free.example.com/mcp" } }
    functions             = { approve = { description = "Ask a person", parameters = jsonencode({ type = "object", properties = { amount = { type = "number" } } }) } }
    browser               = {}
    code_interpreter      = {}
    container             = { image_uri = "444455556666.dkr.ecr.eu-west-1.amazonaws.com/team/agent:1.2.0" }
    environment_variables = { LOG_LEVEL = "debug" }
    limits                = { idle_seconds = 60, max_lifetime_seconds = 600, max_iterations = 5, timeout_seconds = 120, max_tokens = 4000 }
    network               = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
    endpoints             = { live = { version = 2, description = "Production" }, next = {} }
    memory                = { retention_days = 90, strategies = { facts = { type = "semantic" } } }

    skills = {
      aws   = ["core-skills/*"]
      s3    = { style = { bucket = "shop-skills", prefix = "style/", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
      git   = { public = { url = "https://github.com/example/skills", path = "docx" }, private = { url = "https://github.com/example/own", api_key = "docs", username = "bot" } }
      paths = [".agents/skills/xlsx"]
    }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].harness_name == "orders_agent" && output.name == "orders_agent" && aws_bedrockagentcore_memory.this[0].name == "orders_agent"
    error_message = "agent_name must name the agent and its memory."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].model[0].bedrock_model_config[0].max_tokens == 2048 && aws_bedrockagentcore_harness.this[0].model[0].bedrock_model_config[0].temperature == 0.2 && aws_bedrockagentcore_harness.this[0].model[0].bedrock_model_config[0].top_p == 0.9 && jsondecode(aws_bedrockagentcore_harness.this[0].model[0].bedrock_model_config[0].additional_params) == { top = "value", guardrailConfig = { guardrailIdentifier = "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc123def456", guardrailVersion = "3", trace = "enabled" } }
    error_message = "Settings of the model and the guardrail must go with each call."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].allowed_tools == tolist(["read", "shell", "@approve", "@browser", "@code_interpreter", "@docs/search", "@free", "@open", "@shared/orders___*"])
    error_message = "Only the listed tools are allowed. Got ${jsonencode(aws_bedrockagentcore_harness.this[0].allowed_tools)}."
  }

  assert {
    condition     = { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["shared"].config[0].agentcore_gateway[0].gateway_arn == "arn:aws:bedrock-agentcore:us-east-1:444455556666:gateway/tools-a1b2c3d4e5" && { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["shared"].config[0].agentcore_gateway[0].outbound_auth[0].aws_iam && { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["shared"].type == "agentcore_gateway"
    error_message = "An existing gateway must be a tool with IAM."
  }

  assert {
    condition     = nonsensitive({ for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["docs"].config[0].remote_mcp[0].url) == "https://mcp.example.com/mcp" && nonsensitive({ for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["docs"].config[0].remote_mcp[0].headers) == tomap({ Authorization = "$${arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/shop-prod-support-docs}" }) && nonsensitive({ for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["free"].config[0].remote_mcp[0].headers) == null
    error_message = "An MCP server gets a reference to the saved key, never the key."
  }

  assert {
    condition     = { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["browser"].config[0].agentcore_browser[0].browser_arn == "arn:aws:bedrock-agentcore:us-east-1:aws:browser/aws.browser.v1" && { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["code_interpreter"].config[0].agentcore_code_interpreter[0].code_interpreter_arn == "arn:aws:bedrock-agentcore:us-east-1:aws:code-interpreter/aws.codeinterpreter.v1" && { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["browser"].type == "agentcore_browser" && { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["code_interpreter"].type == "agentcore_code_interpreter"
    error_message = "The ARN of the browser and code interpreter of AWS must be sent, so that AWS fills in nothing."
  }

  assert {
    condition     = { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["approve"].type == "inline_function" && { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["approve"].config[0].inline_function[0].description == "Ask a person" && jsondecode(nonsensitive({ for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["approve"].config[0].inline_function[0].input_schema)).type == "object"
    error_message = "A function must have its description and schema."
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this[0].skill) == 5 && aws_bedrockagentcore_harness.this[0].skill[0].aws_skills[0].paths == tolist(["core-skills/*"]) && aws_bedrockagentcore_harness.this[0].skill[1].s3[0].uri == "s3://shop-skills/style/" && aws_bedrockagentcore_harness.this[0].skill[2].git[0].auth[0].username == "bot" && aws_bedrockagentcore_harness.this[0].skill[2].git[0].auth[0].credential_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/shop-prod-support-docs" && aws_bedrockagentcore_harness.this[0].skill[3].git[0].path == "docx" && length(aws_bedrockagentcore_harness.this[0].skill[3].git[0].auth) == 0 && aws_bedrockagentcore_harness.this[0].skill[4].path == ".agents/skills/xlsx"
    error_message = "All four kinds of skills must reach the harness."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].environment_artifact[0].container_configuration[0].container_uri == "444455556666.dkr.ecr.eu-west-1.amazonaws.com/team/agent:1.2.0" && nonsensitive(aws_bedrockagentcore_harness.this[0].environment_variables)["LOG_LEVEL"] == "debug"
    error_message = "The image and the settings must reach the harness."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].max_iterations == 5 && aws_bedrockagentcore_harness.this[0].timeout_seconds == 120 && aws_bedrockagentcore_harness.this[0].max_tokens == 4000 && aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].lifecycle_configuration[0].idle_runtime_session_timeout == 60 && aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].lifecycle_configuration[0].max_lifetime == 600
    error_message = "All limits must reach the harness."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].network_configuration[0].network_mode == "VPC" && aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].network_configuration[0].network_mode_config[0].subnets == toset(["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]) && aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].network_configuration[0].network_mode_config[0].security_groups == toset(["sg-0a1b2c3d4e5f60001"])
    error_message = "The agent must run in your subnets."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shop_prod_support-a1b2c3d4e5" && length(aws_bedrockagentcore_harness.this[0].memory[0].disabled) == 0 && aws_bedrockagentcore_memory.this[0].event_expiry_duration == 90 && aws_bedrockagentcore_memory.this[0].encryption_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "The harness must use the memory of the module, with your key."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.endpoint["live"].desired_state) == { HarnessId = "shop_prod_support-a1b2c3d4e5", EndpointName = "live", TargetVersion = "2", Description = "Production", Tags = [for key, value in { Application = "shop", Environment = "prod", ManagedBy = "Terraform", Name = "shop-prod-support-live" } : { Key = key, Value = value }] }
    error_message = "An endpoint must stay on its version."
  }

  assert {
    condition     = !can(jsondecode(aws_cloudcontrolapi_resource.endpoint["next"].desired_state).TargetVersion) && aws_cloudcontrolapi_resource.endpoint["next"].type_name == "AWS::BedrockAgentCore::HarnessEndpoint" && output.endpoint_arns["live"] == "arn:aws:bedrock-agentcore:us-east-1:111122223333:harness/shop_prod_support-a1b2c3d4e5/harness-endpoint/live" && length(aws_bedrockagentcore_agent_runtime_endpoint.this) == 0
    error_message = "Without a version AWS takes the newest one."
  }

  assert {
    condition     = jsondecode(output.invoke_policy_json).Statement[0].Resource == ["arn:aws:bedrock-agentcore:us-east-1:111122223333:harness/shop_prod_support-a1b2c3d4e5", "arn:aws:bedrock-agentcore:us-east-1:111122223333:harness/shop_prod_support-a1b2c3d4e5/harness-endpoint/DEFAULT", "arn:aws:bedrock-agentcore:us-east-1:111122223333:harness/shop_prod_support-a1b2c3d4e5/harness-endpoint/live", "arn:aws:bedrock-agentcore:us-east-1:111122223333:harness/shop_prod_support-a1b2c3d4e5/harness-endpoint/next"]
    error_message = "A caller needs the harness and each endpoint."
  }

  assert {
    condition     = jsonencode(one([for s in local.role_statements : s if s.Sid == "CallModel"]).Resource) == jsonencode(["arn:aws:bedrock:us-east-1:111122223333:application-inference-profile/a1b2c3d4e5f6", "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]) && jsonencode(one([for s in local.role_statements : s if s.Sid == "UseGuardrail"]).Resource) == jsonencode(["arn:aws:bedrock:us-east-1:111122223333:guardrail/abc123def456", "arn:aws:bedrock:*:111122223333:guardrail-profile/*"])
    error_message = "The role gets the model ARNs that you gave."
  }

  assert {
    condition     = jsonencode(one([for s in local.role_statements : s if s.Sid == "CallGateways"]).Resource) == jsonencode(["arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/open-a1b2c3d4e5", "arn:aws:bedrock-agentcore:us-east-1:444455556666:gateway/tools-a1b2c3d4e5"]) && jsonencode(one([for s in local.role_statements : s if s.Sid == "CallGateways"]).Action) == jsonencode(["bedrock-agentcore:InvokeGateway"])
    error_message = "The role may call these gateways only."
  }

  assert {
    condition     = jsonencode(one([for s in local.role_statements : s if s.Sid == "UseMemory"]).Resource) == jsonencode(["arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shop_prod_support-a1b2c3d4e5"]) && jsonencode(one([for s in local.role_statements : s if s.Sid == "UseBrowser"]).Resource) == jsonencode(["arn:aws:bedrock-agentcore:us-east-1:aws:browser/*"]) && jsonencode(one([for s in local.role_statements : s if s.Sid == "RunCode"]).Resource) == jsonencode(["arn:aws:bedrock-agentcore:us-east-1:aws:code-interpreter/*"])
    error_message = "The role may use its memory and the tools of AWS."
  }

  assert {
    condition     = jsonencode(one([for s in local.role_statements : s if s.Sid == "GetApiKeys"]).Resource) == jsonencode(["arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default", "arn:aws:bedrock-agentcore:us-east-1:111122223333:workload-identity-directory/default", "arn:aws:bedrock-agentcore:us-east-1:111122223333:workload-identity-directory/default/workload-identity/harness_orders_agent-*", "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/shop-prod-support-docs"]) && jsonencode(one([for s in local.role_statements : s if s.Sid == "ReadSecrets"]).Resource) == jsonencode(["arn:aws:secretsmanager:us-east-1:111122223333:secret:docs-a1b2c3"])
    error_message = "The role may read only the keys that you named."
  }

  assert {
    condition     = jsonencode(one([for s in local.role_statements : s if s.Sid == "PullImage"]).Resource) == jsonencode(["arn:aws:ecr:eu-west-1:444455556666:repository/team/agent"]) && jsonencode(one([for s in local.role_statements : s if s.Sid == "PullAwsImage"]).Resource) == jsonencode(["arn:aws:ecr:us-east-1:*:repository/harness-*"]) && contains([for s in local.role_statements : s.Sid], "LogInToEcr") && !contains([for s in local.role_statements : s.Sid], "PullPublicImage")
    error_message = "In a VPC the image of AWS comes from a private repository."
  }

  assert {
    condition     = jsonencode(one([for s in local.role_statements : s if s.Sid == "ReadSkills"]).Resource) == jsonencode(["arn:aws:s3:::shop-skills/style/*"]) && jsonencode(one([for s in local.role_statements : s if s.Sid == "FindSkills"]).Resource) == jsonencode(["arn:aws:s3:::shop-skills"])
    error_message = "The role may read only the folder of the skill."
  }

  assert {
    condition     = alltrue([for sid, service in { DecryptSecrets = "secretsmanager", DecryptSkills = "s3" } : one([for s in local.role_statements : s if s.Sid == sid]).Condition == { StringLike = { "kms:ViaService" = "${service}.*.amazonaws.com" } } && one([for s in local.role_statements : s if s.Sid == sid]).Resource[0] == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"])
    error_message = "Each key may be used only through its service."
  }

  assert {
    condition     = jsonencode(one([for s in local.role_statements : s if s.Sid == "DecryptGuardrail"]).Resource) == jsonencode(["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"]) && jsonencode(one([for s in local.role_statements : s if s.Sid == "DecryptGuardrail"]).Action) == jsonencode(["kms:Decrypt"])
    error_message = "The role must read a guardrail with an own key."
  }

  assert {
    condition     = length(replace(jsonencode({ Version = "2012-10-17", Statement = local.role_statements }), "/\\s/", "")) < 10240
    error_message = "The policy must fit into a role. Got ${length(jsonencode(local.role_statements))} characters."
  }

  assert {
    condition     = aws_bedrockagentcore_api_key_credential_provider.this["docs"].api_key_secret_source == "EXTERNAL" && aws_bedrockagentcore_api_key_credential_provider.this["docs"].api_key_secret_config[0].secret_id == "arn:aws:secretsmanager:us-east-1:111122223333:secret:docs-a1b2c3" && aws_bedrockagentcore_api_key_credential_provider.this["docs"].api_key_secret_config[0].json_key == "token" && aws_bedrockagentcore_api_key_credential_provider.this["docs"].name == "shop-prod-support-agent-docs" && aws_bedrockagentcore_api_key_credential_provider.this["docs"].api_key == null
    error_message = "Only the ARN of the secret may be saved."
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config) == 1 && aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config[0].map_block_key == "/strategies/facts-a1b2c3d4e5/actors/{actorId}/" && aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config[0].strategy_id == "facts-a1b2c3d4e5" && aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config[0].top_k == 10 && aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config[0].relevance_score == 0.25
    error_message = "The harness must search the only strategy, with every field set. Otherwise AWS fills it in and the apply fails."
  }
}

run "every_part_off_again" {
  command   = apply
  state_key = "on_off"

  variables {
    agent_name = "orders_agent"
    limits     = { max_tokens = 4000 }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].harness_name == "orders_agent" && length(aws_bedrockagentcore_harness.this[0].tool) == 0 && length(aws_bedrockagentcore_harness.this[0].skill) == 0 && length(aws_bedrockagentcore_harness.this[0].environment_artifact) == 0 && length(aws_bedrockagentcore_harness.this[0].memory[0].disabled) == 1
    error_message = "The harness stays and has no part any more."
  }

  assert {
    condition     = length(aws_bedrockagentcore_memory.this) + length(aws_bedrockagentcore_memory_strategy.this) + length(aws_bedrockagentcore_api_key_credential_provider.this) + length(aws_cloudcontrolapi_resource.endpoint) == 0 && [for s in local.role_statements : s.Sid] == ["FindLogGroups", "WriteLogs", "LetTracesIn", "WriteTraces", "GetIdentity", "WriteMetrics", "CallModel", "PullPublicImage"]
    error_message = "All parts and rights must be gone."
  }
}

run "other_model_providers_openai" {
  command   = apply
  state_key = "other_model_providers_openai"

  variables {
    model = { provider = "openai", id = "gpt-5.4", max_tokens = 100, temperature = 1, top_p = 0.5, additional_params = jsonencode({ a = 1 }), api_key = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:openai-a1b2c3" } }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].model[0].openai_model_config[0].model_id == "gpt-5.4" && aws_bedrockagentcore_harness.this[0].model[0].openai_model_config[0].api_format == "responses" && aws_bedrockagentcore_harness.this[0].model[0].openai_model_config[0].max_tokens == 100 && aws_bedrockagentcore_harness.this[0].model[0].openai_model_config[0].temperature == 1 && aws_bedrockagentcore_harness.this[0].model[0].openai_model_config[0].top_p == 0.5 && jsondecode(aws_bedrockagentcore_harness.this[0].model[0].openai_model_config[0].additional_params) == { a = 1 } && aws_bedrockagentcore_harness.this[0].model[0].openai_model_config[0].api_key_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/shop-prod-support-docs"
    error_message = "OpenAI must get its settings and the saved key."
  }

  assert {
    condition     = aws_bedrockagentcore_api_key_credential_provider.this["model"].api_key_secret_config[0].json_key == "api_key" && !contains([for s in local.role_statements : s.Sid], "CallModel") && contains([for s in local.role_statements : s.Sid], "ReadSecrets")
    error_message = "The role may read the key and no Bedrock model."
  }
}

run "other_model_providers_gemini" {
  command   = apply
  state_key = "other_model_providers_gemini"

  variables {
    model = { provider = "gemini", id = "gemini-3.8-flash", top_k = 40, max_tokens = 10, temperature = 0.1, top_p = 0.2, additional_params = jsonencode({ a = 1 }), api_key = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:gemini-a1b2c3" } }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].model[0].gemini_model_config[0].model_id == "gemini-3.8-flash" && aws_bedrockagentcore_harness.this[0].model[0].gemini_model_config[0].top_k == 40 && aws_bedrockagentcore_harness.this[0].model[0].gemini_model_config[0].max_tokens == 10 && aws_bedrockagentcore_harness.this[0].model[0].gemini_model_config[0].temperature == 0.1 && aws_bedrockagentcore_harness.this[0].model[0].gemini_model_config[0].top_p == 0.2 && aws_bedrockagentcore_harness.this[0].model[0].gemini_model_config[0].additional_params != null && aws_bedrockagentcore_harness.this[0].model[0].gemini_model_config[0].api_key_arn != null
    error_message = "Gemini must get its settings."
  }
}

run "other_model_providers_litellm" {
  command   = apply
  state_key = "other_model_providers_litellm"

  variables {
    model = { provider = "litellm", id = "bedrock/amazon.nova-micro-v1:0", api_base = "https://llm.example.com/v1", max_tokens = 10, temperature = 0.1, top_p = 0.2, additional_params = jsonencode({ timeout = 30 }) }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].model[0].litellm_model_config[0].model_id == "bedrock/amazon.nova-micro-v1:0" && aws_bedrockagentcore_harness.this[0].model[0].litellm_model_config[0].api_base == "https://llm.example.com/v1" && aws_bedrockagentcore_harness.this[0].model[0].litellm_model_config[0].api_key_arn == null && aws_bedrockagentcore_harness.this[0].model[0].litellm_model_config[0].max_tokens == 10 && aws_bedrockagentcore_harness.this[0].model[0].litellm_model_config[0].temperature == 0.1 && aws_bedrockagentcore_harness.this[0].model[0].litellm_model_config[0].top_p == 0.2 && jsondecode(aws_bedrockagentcore_harness.this[0].model[0].litellm_model_config[0].additional_params) == { timeout = 30 }
    error_message = "LiteLLM must get its settings."
  }

  assert {
    condition     = jsonencode(one([for s in local.role_statements : s if s.Sid == "CallModel"]).Resource) == jsonencode(["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-micro-v1:0"])
    error_message = "A Bedrock model through LiteLLM needs the right to call it."
  }
}

run "litellm_with_a_key" {
  command   = apply
  state_key = "litellm_with_a_key"

  variables {
    model = { provider = "litellm", id = "anthropic/claude-sonnet-5-5", api_key = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:llm-a1b2c3" } }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].model[0].litellm_model_config[0].api_key_arn != null && !contains([for s in local.role_statements : s.Sid], "CallModel")
    error_message = "LiteLLM must get the saved key."
  }
}

run "bedrock_with_the_openai_format" {
  command   = apply
  state_key = "bedrock_with_the_openai_format"

  variables {
    model = { id = "openai.gpt-oss-120b", api_format = "responses" }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].model[0].bedrock_model_config[0].api_format == "responses" && !contains([for s in local.role_statements : s.Sid], "CallModel") && jsonencode(one([for s in local.role_statements : s if s.Sid == "CallMantle"]).Resource) == jsonencode(["arn:aws:bedrock-mantle:us-east-1:111122223333:project/default"]) && jsonencode(one([for s in local.role_statements : s if s.Sid == "LogInToMantle"]).Action) == jsonencode(["bedrock-mantle:CallWithBearerToken"])
    error_message = "This format uses another endpoint with its own rights."
  }
}

run "login_with_a_token" {
  command   = apply
  state_key = "login_with_a_token"

  variables {
    jwt = { discovery_url = "https://login.example.com/.well-known/openid-configuration", audiences = ["shop"], clients = ["web"], scopes = ["ask"], claims = { team = { value = "support" }, groups = { any_of = ["admins", "agents"] } } }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].discovery_url == "https://login.example.com/.well-known/openid-configuration" && aws_bedrockagentcore_harness.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].allowed_audience == toset(["shop"]) && aws_bedrockagentcore_harness.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].allowed_clients == toset(["web"]) && aws_bedrockagentcore_harness.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].allowed_scopes == toset(["ask"])
    error_message = "The login must check audience, client and scope."
  }

  assert {
    condition     = jsonencode({ for claim in aws_bedrockagentcore_harness.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].custom_claim : claim.inbound_token_claim_name => [claim.inbound_token_claim_value_type, claim.authorizing_claim_match_value[0].claim_match_operator, coalesce(claim.authorizing_claim_match_value[0].claim_match_value[0].match_value_string, join(" ", coalesce(claim.authorizing_claim_match_value[0].claim_match_value[0].match_value_string_list, [])))] }) == jsonencode({ groups = ["STRING_ARRAY", "CONTAINS_ANY", "admins agents"], team = ["STRING", "EQUALS", "support"] })
    error_message = "Claims must be checked."
  }

  assert {
    condition     = output.invoke_policy_json == null && terraform_data.new_agent.input == "jwt"
    error_message = "With a token there is no IAM policy, and the login change makes a new agent."
  }
}

run "login_with_an_oauth_server" {
  command   = plan
  state_key = "login_with_an_oauth_server"

  variables {
    jwt = { discovery_url = "https://login.example.com/.well-known/oauth-authorization-server/shop", clients = ["web"] }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].discovery_url == "https://login.example.com/.well-known/oauth-authorization-server/shop"
    error_message = "The address of an OAuth server must work too."
  }
}

run "login_with_one_claim" {
  command   = apply
  state_key = "login_with_one_claim"

  variables {
    jwt = { discovery_url = "https://login.example.com/.well-known/openid-configuration", claims = { team = { value = "support" } } }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].allowed_audience == null && aws_bedrockagentcore_harness.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].allowed_clients == null && aws_bedrockagentcore_harness.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].allowed_scopes == null
    error_message = "Empty lists must not reach AWS."
  }
}

run "memory_for_messages_only" {
  command   = apply
  state_key = "memory_for_messages_only"

  variables {
    memory      = {}
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  assert {
    condition     = aws_bedrockagentcore_memory.this[0].event_expiry_duration == 30 && aws_bedrockagentcore_memory.this[0].memory_execution_role_arn == null && length(aws_bedrockagentcore_memory_strategy.this) == 0 && length(module.memory_role) == 0 && aws_bedrockagentcore_memory.this[0].tags["Name"] == "shop-prod-support"
    error_message = "A memory without strategies keeps messages for 30 days and calls no model."
  }

  assert {
    condition     = output.memory_id == "shop_prod_support-a1b2c3d4e5" && output.memory_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shop_prod_support-a1b2c3d4e5" && length(data.aws_kms_key.this) == 1
    error_message = "The outputs must name the memory, and the key is checked."
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config) == 0
    error_message = "Without a strategy there is nothing to search."
  }
}

run "memory_with_the_last_messages" {
  command   = apply
  state_key = "memory_with_the_last_messages"

  variables {
    memory      = { messages = 24 }
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].messages_count == 24
    error_message = "The harness must get as many messages as you say."
  }
}

run "memory_with_strategies" {
  command   = apply
  state_key = "memory"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    memory = {
      name   = "shop_memory"
      search = "likes"
      strategies = {
        facts    = { type = "semantic" }
        sessions = { type = "summary" }
        likes    = { type = "user_preference", namespace = "/likes/{actorId}/" }
        cases    = { type = "episodic" }
        travel   = { type = "semantic", prompts = { extraction = "Take travel facts.", consolidation = "Join them." } }
        lessons  = { type = "episodic", namespace = "/lessons/{actorId}/{sessionId}/", reflection_namespace = "/lessons/{actorId}/", prompts = { extraction = "a", consolidation = "b", reflection = "c" } }
      }
      model       = { id = "amazon.nova-pro-v1:0" }
      shared_with = { reports = { role_arn = "arn:aws:iam::444455556666:role/reports" }, agent = { role_arn = "arn:aws:iam::777788889999:role/agent", write = true } }
    }
  }

  assert {
    condition     = { for label, strategy in aws_bedrockagentcore_memory_strategy.this : label => strategy.type } == { facts = "SEMANTIC", sessions = "SUMMARIZATION", likes = "USER_PREFERENCE", cases = "EPISODIC", travel = "CUSTOM", lessons = "CUSTOM" } && alltrue([for label, strategy in aws_bedrockagentcore_memory_strategy.this : strategy.name == label && strategy.memory_id == "shop_prod_support-a1b2c3d4e5"])
    error_message = "Each strategy must have its type."
  }

  assert {
    condition     = { for label, strategy in aws_bedrockagentcore_memory_strategy.this : label => one(strategy.namespace_templates) } == { facts = "/strategies/{memoryStrategyId}/actors/{actorId}/", sessions = "/strategies/{memoryStrategyId}/actors/{actorId}/sessions/{sessionId}/", likes = "/likes/{actorId}/", cases = "/strategies/{memoryStrategyId}/actors/{actorId}/sessions/{sessionId}/", travel = "/strategies/{memoryStrategyId}/actors/{actorId}/", lessons = "/lessons/{actorId}/{sessionId}/" }
    error_message = "By default every user has an own part of the memory."
  }

  assert {
    condition     = aws_bedrockagentcore_memory_strategy.this["cases"].reflection_configuration[0].namespace_templates == toset(["/strategies/{memoryStrategyId}/actors/{actorId}/"]) && length(aws_bedrockagentcore_memory_strategy.this["facts"].reflection_configuration) == 0 && length(aws_bedrockagentcore_memory_strategy.this["facts"].configuration) == 0
    error_message = "Lessons from episodes must stay with the user."
  }

  assert {
    condition     = aws_bedrockagentcore_memory_strategy.this["travel"].configuration[0].type == "SEMANTIC_OVERRIDE" && aws_bedrockagentcore_memory_strategy.this["travel"].configuration[0].extraction[0].append_to_prompt == "Take travel facts." && aws_bedrockagentcore_memory_strategy.this["travel"].configuration[0].extraction[0].model_id == "amazon.nova-pro-v1:0" && aws_bedrockagentcore_memory_strategy.this["travel"].configuration[0].consolidation[0].append_to_prompt == "Join them." && aws_bedrockagentcore_memory_strategy.this["travel"].configuration[0].consolidation[0].model_id == "amazon.nova-pro-v1:0" && length(aws_bedrockagentcore_memory_strategy.this["travel"].configuration[0].reflection) == 0
    error_message = "Own prompts must use your model."
  }

  assert {
    condition     = aws_bedrockagentcore_memory_strategy.this["lessons"].configuration[0].type == "EPISODIC_OVERRIDE" && aws_bedrockagentcore_memory_strategy.this["lessons"].configuration[0].reflection[0].append_to_prompt == "c" && aws_bedrockagentcore_memory_strategy.this["lessons"].configuration[0].reflection[0].namespace_templates == toset(["/lessons/{actorId}/"]) && aws_bedrockagentcore_memory_strategy.this["lessons"].configuration[0].reflection[0].model_id == "amazon.nova-pro-v1:0" && length(aws_bedrockagentcore_memory_strategy.this["lessons"].reflection_configuration) == 0
    error_message = "Own prompts for episodes need the reflection too."
  }

  assert {
    condition     = module.memory_role[0].name == "shop-prod-support-agent-memory-us-east-1" && aws_bedrockagentcore_memory.this[0].memory_execution_role_arn == "arn:aws:iam::111122223333:role/mocked" && jsonencode(local.model_arns["memory"]) == jsonencode(["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]) && aws_bedrockagentcore_memory.this[0].name == "shop_memory"
    error_message = "The memory needs a role that calls only its model."
  }

  assert {
    condition     = jsondecode(aws_bedrockagentcore_resource_policy.memory[0].policy).Statement[0].Principal.AWS == ["arn:aws:iam::444455556666:role/reports", "arn:aws:iam::777788889999:role/agent"] && jsondecode(aws_bedrockagentcore_resource_policy.memory[0].policy).Statement[1].Principal.AWS == ["arn:aws:iam::777788889999:role/agent"] && jsondecode(aws_bedrockagentcore_resource_policy.memory[0].policy).Statement[0].Resource == "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shop_prod_support-a1b2c3d4e5"
    error_message = "Both roles may read, and only one may write."
  }

  assert {
    condition     = alltrue([for action in jsondecode(aws_bedrockagentcore_resource_policy.memory[0].policy).Statement[0].Action : can(regex(":(Get|List|Retrieve)", action))]) && contains(jsondecode(aws_bedrockagentcore_resource_policy.memory[0].policy).Statement[1].Action, "bedrock-agentcore:CreateEvent") && !strcontains(aws_bedrockagentcore_resource_policy.memory[0].policy, "DeleteMemory")
    error_message = "Nobody else may delete the memory."
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config) == 1 && aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config[0].map_block_key == "/likes/{actorId}/"
    error_message = "The harness must search the strategy that search names, in its own namespace."
  }
}

run "memory_name_change_is_refused" {
  command   = plan
  state_key = "memory"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    memory = {
      name   = "other_memory"
      search = "likes"
      strategies = {
        facts    = { type = "semantic" }
        sessions = { type = "summary" }
        likes    = { type = "user_preference", namespace = "/likes/{actorId}/" }
        cases    = { type = "episodic" }
        travel   = { type = "semantic", prompts = { extraction = "Take travel facts.", consolidation = "Join them." } }
        lessons  = { type = "episodic", namespace = "/lessons/{actorId}/{sessionId}/", reflection_namespace = "/lessons/{actorId}/", prompts = { extraction = "a", consolidation = "b", reflection = "c" } }
      }
      model       = { id = "amazon.nova-pro-v1:0" }
      shared_with = { reports = { role_arn = "arn:aws:iam::444455556666:role/reports" }, agent = { role_arn = "arn:aws:iam::777788889999:role/agent", write = true } }
    }
  }

  expect_failures = [aws_bedrockagentcore_memory.this[0]]
}

run "memory_key_change_is_refused" {
  command   = plan
  state_key = "memory"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"
    memory = {
      name   = "shop_memory"
      search = "likes"
      strategies = {
        facts    = { type = "semantic" }
        sessions = { type = "summary" }
        likes    = { type = "user_preference", namespace = "/likes/{actorId}/" }
        cases    = { type = "episodic" }
        travel   = { type = "semantic", prompts = { extraction = "Take travel facts.", consolidation = "Join them." } }
        lessons  = { type = "episodic", namespace = "/lessons/{actorId}/{sessionId}/", reflection_namespace = "/lessons/{actorId}/", prompts = { extraction = "a", consolidation = "b", reflection = "c" } }
      }
      model       = { id = "amazon.nova-pro-v1:0" }
      shared_with = { reports = { role_arn = "arn:aws:iam::444455556666:role/reports" }, agent = { role_arn = "arn:aws:iam::777788889999:role/agent", write = true } }
    }
  }

  expect_failures = [aws_bedrockagentcore_memory.this[0]]
}

run "memory_aws_key_change_is_refused" {
  command   = plan
  state_key = "memory"

  variables {
    encryption = "aws_key"
    memory = {
      name   = "shop_memory"
      search = "likes"
      strategies = {
        facts    = { type = "semantic" }
        sessions = { type = "summary" }
        likes    = { type = "user_preference", namespace = "/likes/{actorId}/" }
        cases    = { type = "episodic" }
        travel   = { type = "semantic", prompts = { extraction = "Take travel facts.", consolidation = "Join them." } }
        lessons  = { type = "episodic", namespace = "/lessons/{actorId}/{sessionId}/", reflection_namespace = "/lessons/{actorId}/", prompts = { extraction = "a", consolidation = "b", reflection = "c" } }
      }
      model       = { id = "amazon.nova-pro-v1:0" }
      shared_with = { reports = { role_arn = "arn:aws:iam::444455556666:role/reports" }, agent = { role_arn = "arn:aws:iam::777788889999:role/agent", write = true } }
    }
  }

  expect_failures = [aws_bedrockagentcore_memory.this[0]]
}

run "strategy_type_change_is_refused" {
  command   = plan
  state_key = "memory"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    memory = {
      name   = "shop_memory"
      search = "likes"
      strategies = {
        facts    = { type = "semantic" }
        sessions = { type = "summary" }
        likes    = { type = "user_preference", namespace = "/likes/{actorId}/" }
        cases    = { type = "episodic" }
        travel   = { type = "user_preference", prompts = { extraction = "Take travel facts.", consolidation = "Join them." } }
        lessons  = { type = "episodic", namespace = "/lessons/{actorId}/{sessionId}/", reflection_namespace = "/lessons/{actorId}/", prompts = { extraction = "a", consolidation = "b", reflection = "c" } }
      }
      model       = { id = "amazon.nova-pro-v1:0" }
      shared_with = { reports = { role_arn = "arn:aws:iam::444455556666:role/reports" }, agent = { role_arn = "arn:aws:iam::777788889999:role/agent", write = true } }
    }
  }

  expect_failures = [aws_bedrockagentcore_memory_strategy.this["travel"]]
}

run "strategy_with_new_prompts_is_refused" {
  command   = plan
  state_key = "memory"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    memory = {
      name   = "shop_memory"
      search = "likes"
      strategies = {
        facts    = { type = "semantic" }
        sessions = { type = "summary", prompts = { consolidation = "x" } }
        likes    = { type = "user_preference", namespace = "/likes/{actorId}/" }
        cases    = { type = "episodic" }
        travel   = { type = "semantic", prompts = { extraction = "Take travel facts.", consolidation = "Join them." } }
        lessons  = { type = "episodic", namespace = "/lessons/{actorId}/{sessionId}/", reflection_namespace = "/lessons/{actorId}/", prompts = { extraction = "a", consolidation = "b", reflection = "c" } }
      }
      model       = { id = "amazon.nova-pro-v1:0" }
      shared_with = { reports = { role_arn = "arn:aws:iam::444455556666:role/reports" }, agent = { role_arn = "arn:aws:iam::777788889999:role/agent", write = true } }
    }
  }

  expect_failures = [aws_bedrockagentcore_memory_strategy.this["sessions"]]
}

run "memory_shared_for_reading" {
  command   = apply
  state_key = "memory_shared_for_reading"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    memory      = { shared_with = { reports = { role_arn = "arn:aws:iam::444455556666:role/reports" } } }
  }

  assert {
    condition     = length(jsondecode(aws_bedrockagentcore_resource_policy.memory[0].policy).Statement) == 1
    error_message = "Without write there is no right to write."
  }
}

run "memory_with_own_role" {
  command   = apply
  state_key = "memory_with_own_role"

  variables {
    encryption = "aws_key"
    memory     = { strategies = { short = { type = "summary", prompts = { consolidation = "Only key points." } } }, model = { id = "global.amazon.nova-2-lite-v1:0" }, role = { arn = "arn:aws:iam::111122223333:role/memory" } }
  }

  assert {
    condition     = length(module.memory_role) == 0 && aws_bedrockagentcore_memory.this[0].memory_execution_role_arn == "arn:aws:iam::111122223333:role/memory" && aws_bedrockagentcore_memory.this[0].encryption_key_arn == null && aws_bedrockagentcore_memory_strategy.this["short"].configuration[0].type == "SUMMARY_OVERRIDE" && length(aws_bedrockagentcore_memory_strategy.this["short"].configuration[0].extraction) == 0 && length(data.aws_kms_key.this) == 0
    error_message = "Your own role, the key of AWS and one prompt."
  }
}

run "memory_that_exists" {
  command   = apply
  state_key = "memory_that_exists"

  variables {
    memory = { existing = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shared-a1b2c3d4e5" } }
  }

  assert {
    condition     = length(aws_bedrockagentcore_memory.this) == 0 && aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shared-a1b2c3d4e5" && output.memory_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shared-a1b2c3d4e5" && output.memory_id == null && jsonencode(one([for s in local.role_statements : s if s.Sid == "UseMemory"]).Resource) == jsonencode(["arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shared-a1b2c3d4e5"])
    error_message = "The agent must use the memory that you have."
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config) == 0
    error_message = "Without search the harness searches nothing."
  }
}

run "own_browser_and_code_interpreter" {
  command   = apply
  state_key = "own_browser_and_code_interpreter"

  variables {
    network          = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
    browser          = { recording = { bucket = "shop-recordings", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }, signing = true, in_vpc = true }
    code_interpreter = { in_vpc = true, role = { arn = "arn:aws:iam::111122223333:role/code" } }
  }

  assert {
    condition     = aws_bedrockagentcore_browser.this[0].name == "shop_prod_support" && aws_bedrockagentcore_browser.this[0].network_configuration[0].network_mode == "VPC" && length(aws_bedrockagentcore_browser.this[0].network_configuration[0].vpc_config[0].subnets) == 2 && length(aws_bedrockagentcore_browser.this[0].network_configuration[0].vpc_config[0].security_groups) == 1 && aws_bedrockagentcore_browser.this[0].browser_signing[0].enabled && aws_bedrockagentcore_browser.this[0].recording[0].enabled && aws_bedrockagentcore_browser.this[0].recording[0].s3_location[0].bucket == "shop-recordings" && aws_bedrockagentcore_browser.this[0].recording[0].s3_location[0].prefix == "browser-recordings" && aws_bedrockagentcore_browser.this[0].execution_role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The own browser must have every setting."
  }

  assert {
    condition     = module.browser_role[0].name == "shop-prod-support-agent-browser-us-east-1"
    error_message = "The browser needs a role for the bucket."
  }

  assert {
    condition     = aws_bedrockagentcore_code_interpreter.this[0].network_configuration[0].network_mode == "VPC" && length(aws_bedrockagentcore_code_interpreter.this[0].network_configuration[0].vpc_config[0].subnets) == 2 && length(aws_bedrockagentcore_code_interpreter.this[0].network_configuration[0].vpc_config[0].security_groups) == 1 && aws_bedrockagentcore_code_interpreter.this[0].execution_role_arn == "arn:aws:iam::111122223333:role/code"
    error_message = "The own code interpreter must have every setting."
  }

  assert {
    condition     = { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["browser"].config[0].agentcore_browser[0].browser_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:browser-custom/shop_prod_support-a1b2c3d4e5" && { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["code_interpreter"].config[0].agentcore_code_interpreter[0].code_interpreter_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:code-interpreter-custom/shop_prod_support-a1b2c3d4e5"
    error_message = "The harness must use its own tools."
  }

  assert {
    condition     = jsonencode(one([for s in local.role_statements : s if s.Sid == "UseBrowser"]).Resource) == jsonencode(["arn:aws:bedrock-agentcore:us-east-1:111122223333:browser-custom/shop_prod_support-a1b2c3d4e5"]) && jsonencode(one([for s in local.role_statements : s if s.Sid == "RunCode"]).Resource) == jsonencode(["arn:aws:bedrock-agentcore:us-east-1:111122223333:code-interpreter-custom/shop_prod_support-a1b2c3d4e5"]) && output.browser_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:browser-custom/shop_prod_support-a1b2c3d4e5" && output.code_interpreter_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:code-interpreter-custom/shop_prod_support-a1b2c3d4e5"
    error_message = "The role may use only its own tools."
  }
}

run "own_tools_without_vpc" {
  command   = apply
  state_key = "own_tools_without_vpc"

  variables {
    browser          = { recording = { bucket = "shop-recordings", prefix = "a/b" }, role = { arn = "arn:aws:iam::111122223333:role/recorder" } }
    code_interpreter = { internet = true }
  }

  assert {
    condition     = length(module.browser_role) == 0 && aws_bedrockagentcore_browser.this[0].execution_role_arn == "arn:aws:iam::111122223333:role/recorder" && aws_bedrockagentcore_browser.this[0].network_configuration[0].network_mode == "PUBLIC" && length(aws_bedrockagentcore_browser.this[0].browser_signing) == 0 && aws_bedrockagentcore_code_interpreter.this[0].network_configuration[0].network_mode == "PUBLIC" && aws_bedrockagentcore_code_interpreter.this[0].execution_role_arn == null
    error_message = "Your own role for recordings, and the internet for code."
  }
}

run "own_code_interpreter_without_internet" {
  command   = apply
  state_key = "own_code_interpreter_without_internet"

  variables {
    code_interpreter = { role = { arn = "arn:aws:iam::111122223333:role/code" } }
    browser          = { signing = true }
  }

  assert {
    condition     = aws_bedrockagentcore_code_interpreter.this[0].network_configuration[0].network_mode == "SANDBOX" && aws_bedrockagentcore_browser.this[0].execution_role_arn == null && length(aws_bedrockagentcore_browser.this[0].recording) == 0
    error_message = "Code has no internet by default."
  }
}

run "tools_that_exist" {
  command   = apply
  state_key = "tools_that_exist"

  variables {
    browser          = { existing = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:browser-custom/team-a1b2c3d4e5" } }
    code_interpreter = { existing = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:code-interpreter-custom/team-a1b2c3d4e5" } }
  }

  assert {
    condition     = length(aws_bedrockagentcore_browser.this) + length(aws_bedrockagentcore_code_interpreter.this) == 0 && { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["browser"].config[0].agentcore_browser[0].browser_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:browser-custom/team-a1b2c3d4e5" && { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["code_interpreter"].config[0].agentcore_code_interpreter[0].code_interpreter_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:code-interpreter-custom/team-a1b2c3d4e5" && jsonencode(one([for s in local.role_statements : s if s.Sid == "UseBrowser"]).Resource) == jsonencode(["arn:aws:bedrock-agentcore:us-east-1:111122223333:browser-custom/team-a1b2c3d4e5"]) && jsonencode(one([for s in local.role_statements : s if s.Sid == "RunCode"]).Resource) == jsonencode(["arn:aws:bedrock-agentcore:us-east-1:111122223333:code-interpreter-custom/team-a1b2c3d4e5"])
    error_message = "The agent must use the tools that you have."
  }
}

run "runtime_with_defaults" {
  command   = apply
  state_key = "runtime_with_defaults"

  variables {
    type          = "runtime"
    system_prompt = null
    model         = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this) == 0 && aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_name == "shop_prod_support" && aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_artifact[0].container_configuration[0].container_uri == "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" && length(aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_artifact[0].code_configuration) == 0
    error_message = "The runtime must run your image."
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].protocol_configuration[0].server_protocol == "HTTP" && aws_bedrockagentcore_agent_runtime.this[0].network_configuration[0].network_mode == "PUBLIC" && length(aws_bedrockagentcore_agent_runtime.this[0].request_header_configuration) == 0 && length(aws_bedrockagentcore_agent_runtime.this[0].authorizer_configuration) == 0 && aws_bedrockagentcore_agent_runtime.this[0].lifecycle_configuration[0].idle_runtime_session_timeout == 900 && aws_bedrockagentcore_agent_runtime.this[0].lifecycle_configuration[0].max_lifetime == 28800
    error_message = "HTTP, the network of AWS and login with IAM are the default."
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].environment_variables == tomap({ AGENT_NAME = "shop_prod_support" }) && [for s in local.role_statements : s.Sid] == ["FindLogGroups", "WriteLogs", "LetTracesIn", "WriteTraces", "GetIdentity", "WriteMetrics", "LogInToEcr", "PullImage"] && jsonencode(one([for s in local.role_statements : s if s.Sid == "PullImage"]).Resource) == jsonencode(["arn:aws:ecr:us-east-1:111122223333:repository/agent"])
    error_message = "Without other parts the code gets only its name, and the role only the image."
  }

  assert {
    condition     = one([for s in local.role_statements : s if s.Sid == "GetIdentity"]).Resource[1] == "arn:aws:bedrock-agentcore:us-east-1:111122223333:workload-identity-directory/default/workload-identity/shop_prod_support-*" && one([for s in local.role_statements : s if s.Sid == "WriteLogs"]).Resource[0] == "arn:aws:logs:us-east-1:111122223333:log-group:/aws/bedrock-agentcore/runtimes/shop_prod_support-*"
    error_message = "The rights must name this runtime."
  }

  assert {
    condition     = output.type == "runtime" && output.id == "shop_prod_support-a1b2c3d4e5" && output.arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/shop_prod_support-a1b2c3d4e5" && output.runtime_arn == output.arn && jsondecode(output.invoke_policy_json).Statement[0].Action == ["bedrock-agentcore:InvokeAgentRuntime"] && jsondecode(output.invoke_policy_json).Statement[0].Resource == ["arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/shop_prod_support-a1b2c3d4e5", "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/shop_prod_support-a1b2c3d4e5/runtime-endpoint/DEFAULT"]
    error_message = "The outputs must name the runtime."
  }
}

run "runtime_with_every_part" {
  command   = apply
  state_key = "runtime_with_every_part"

  variables {
    type                  = "runtime"
    system_prompt         = null
    jwt                   = { discovery_url = "https://login.example.com/.well-known/openid-configuration", audiences = ["shop"], clients = ["web"], scopes = ["ask"], claims = { team = { value = "support" }, groups = { any_of = ["admins", "agents"] } } }
    network               = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
    kms_key_arn           = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    model                 = { id = "amazon.nova-pro-v1:0" }
    runtime               = { code = { bucket = "shop-code", prefix = "agent/1.0.0.zip", version_id = "abc", entry_point = ["opentelemetry-instrument", "main.py"], runtime = "PYTHON_3_14" }, protocol = "mcp", request_headers = ["Authorization", "X-Tenant"] }
    environment_variables = { LOG_LEVEL = "debug" }
    guardrail             = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc123def456", version = "3" }
    memory                = {}
    browser               = {}
    code_interpreter      = {}
    gateways              = { shared = { arn = "arn:aws:bedrock-agentcore:eu-west-1:444455556666:gateway/tools-a1b2c3d4e5" } }
    api_keys              = { docs = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:docs-a1b2c3" } }
    mcp_servers           = { docs = { url = "https://mcp.example.com/mcp", headers = { Authorization = "docs" } } }
    endpoints             = { live = { version = 3, description = "Production" }, next = {} }
    evaluation            = { online = { builtin = ["Builtin.Helpfulness"] } }
    logs                  = { create = true }
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_artifact[0].code_configuration[0].entry_point == tolist(["opentelemetry-instrument", "main.py"]) && aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_artifact[0].code_configuration[0].runtime == "PYTHON_3_14" && aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_artifact[0].code_configuration[0].code[0].s3[0].bucket == "shop-code" && aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_artifact[0].code_configuration[0].code[0].s3[0].prefix == "agent/1.0.0.zip" && aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_artifact[0].code_configuration[0].code[0].s3[0].version_id == "abc" && length(aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_artifact[0].container_configuration) == 0
    error_message = "The runtime must run your code from S3."
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].protocol_configuration[0].server_protocol == "MCP" && aws_bedrockagentcore_agent_runtime.this[0].request_header_configuration[0].request_header_allowlist == toset(["Authorization", "X-Tenant"]) && aws_bedrockagentcore_agent_runtime.this[0].network_configuration[0].network_mode == "VPC" && length(aws_bedrockagentcore_agent_runtime.this[0].network_configuration[0].network_mode_config[0].subnets) == 2 && length(aws_bedrockagentcore_agent_runtime.this[0].network_configuration[0].network_mode_config[0].security_groups) == 1
    error_message = "Protocol, headers and network must reach the runtime."
  }

  assert {
    condition = aws_bedrockagentcore_agent_runtime.this[0].environment_variables == tomap({
      LOG_LEVEL                          = "debug"
      AGENT_NAME                         = "shop_prod_support"
      AGENT_MODEL_ID                     = "amazon.nova-pro-v1:0"
      AGENT_GUARDRAIL_ARN                = "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc123def456"
      AGENT_GUARDRAIL_VERSION            = "3"
      AGENT_MEMORY_ID                    = "shop_prod_support-a1b2c3d4e5"
      AGENT_GATEWAYS                     = jsonencode({ shared = "https://tools-a1b2c3d4e5.gateway.bedrock-agentcore.eu-west-1.amazonaws.com/mcp" })
      AGENT_BROWSER_ID                   = "aws.browser.v1"
      AGENT_CODE_INTERPRETER_ID          = "aws.codeinterpreter.v1"
      AGENT_API_KEYS                     = jsonencode({ docs = "shop-prod-support-agent-docs" })
      AGENT_MCP_SERVERS                  = jsonencode({ docs = { url = "https://mcp.example.com/mcp", headers = { Authorization = "docs" } } })
      UNIFIED_TRACES_DESTINATION_ENABLED = "true"
    })
    error_message = "The code must get the ID of each part. Got ${jsonencode(aws_bedrockagentcore_agent_runtime.this[0].environment_variables)}."
  }

  assert {
    condition     = [for s in local.role_statements : s.Sid] == ["FindLogGroups", "WriteLogs", "LetTracesIn", "WriteTraces", "GetIdentity", "WriteMetrics", "CallGateways", "CallModel", "GetApiKeys", "ReadSecrets", "RunCode", "UseBrowser", "UseGuardrail", "UseMemory"]
    error_message = "The role must have the rights for each part. Got ${jsonencode([for s in local.role_statements : s.Sid])}."
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime_endpoint.this["live"].agent_runtime_version == "3" && aws_bedrockagentcore_agent_runtime_endpoint.this["live"].description == "Production" && aws_bedrockagentcore_agent_runtime_endpoint.this["live"].tags["Name"] == "shop-prod-support-live" && aws_bedrockagentcore_agent_runtime_endpoint.this["next"].agent_runtime_id == "shop_prod_support-a1b2c3d4e5" && length(aws_cloudcontrolapi_resource.endpoint) == 0 && length(output.endpoint_arns) == 3
    error_message = "A runtime has its own endpoints."
  }

  assert {
    condition     = aws_bedrockagentcore_online_evaluation_config.this[0].data_source_config[0].cloudwatch_logs[0].service_names == tolist(["shop_prod_support.DEFAULT"]) && aws_bedrockagentcore_online_evaluation_config.this[0].data_source_config[0].cloudwatch_logs[0].log_group_names == tolist(["/aws/bedrock-agentcore/runtimes/shop_prod_support-a1b2c3d4e5-DEFAULT"])
    error_message = "The scores must read the log group of this runtime."
  }

  assert {
    condition     = local.log_sources["application"] == { resource_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/shop_prod_support-a1b2c3d4e5", log_type = "APPLICATION_LOGS" } && local.log_sources["usage"].log_type == "USAGE_LOGS" && sort(keys(module.log_export[0].log_delivery_ids)) == tolist(["application", "memory", "usage"])
    error_message = "All three logs must be sent."
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].discovery_url == "https://login.example.com/.well-known/openid-configuration" && aws_bedrockagentcore_agent_runtime.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].allowed_audience == toset(["shop"]) && aws_bedrockagentcore_agent_runtime.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].allowed_clients == toset(["web"]) && aws_bedrockagentcore_agent_runtime.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].allowed_scopes == toset(["ask"])
    error_message = "The login must check audience, client and scope."
  }

  assert {
    condition     = jsonencode({ for claim in aws_bedrockagentcore_agent_runtime.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].custom_claim : claim.inbound_token_claim_name => [claim.inbound_token_claim_value_type, claim.authorizing_claim_match_value[0].claim_match_operator, coalesce(claim.authorizing_claim_match_value[0].claim_match_value[0].match_value_string, join(" ", coalesce(claim.authorizing_claim_match_value[0].claim_match_value[0].match_value_string_list, [])))] }) == jsonencode({ groups = ["STRING_ARRAY", "CONTAINS_ANY", "admins agents"], team = ["STRING", "EQUALS", "support"] })
    error_message = "Claims must be checked."
  }

  assert {
    condition     = output.invoke_policy_json == null && terraform_data.new_agent.input == "jwt"
    error_message = "With a token there is no IAM policy, and the login change makes a new agent."
  }
}

run "runtime_with_an_existing_memory" {
  command   = apply
  state_key = "runtime_with_an_existing_memory"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    memory        = { existing = { arn = "arn:aws:bedrock-agentcore:us-east-1:444455556666:memory/shared-a1b2c3d4e5" } }
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].environment_variables["AGENT_MEMORY_ID"] == "arn:aws:bedrock-agentcore:us-east-1:444455556666:memory/shared-a1b2c3d4e5"
    error_message = "For a memory of another account the code needs the whole ARN."
  }
}

run "runtime_shared_with_other_accounts" {
  command   = apply
  state_key = "sharing"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0", protocol = "a2a" }
    endpoints     = { live = { version = 1 } }
    shared_with   = { web = { role_arn = "arn:aws:iam::444455556666:role/web" }, ops = { role_arn = "arn:aws:iam::777788889999:role/ops" } }
  }

  assert {
    condition     = { for key, policy in aws_bedrockagentcore_resource_policy.agent : key => policy.resource_arn } == { runtime = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/shop_prod_support-a1b2c3d4e5", endpoint_DEFAULT = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/shop_prod_support-a1b2c3d4e5/runtime-endpoint/DEFAULT", endpoint_live = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/shop_prod_support-a1b2c3d4e5/runtime-endpoint/live" }
    error_message = "AWS needs a policy on the runtime and on each endpoint."
  }

  assert {
    condition     = alltrue([for policy in values(aws_bedrockagentcore_resource_policy.agent) : jsondecode(policy.policy).Statement == [{ Sid = "CallTheAgent", Effect = "Allow", Principal = { AWS = ["arn:aws:iam::444455556666:role/web", "arn:aws:iam::777788889999:role/ops"] }, Action = ["bedrock-agentcore:InvokeAgentRuntime", "bedrock-agentcore:GetAgentCard"], Resource = policy.resource_arn }]]) && length(module.caller_role) == 0
    error_message = "Only these two roles may call the agent."
  }
}

run "runtime_not_shared_any_more" {
  command   = apply
  state_key = "sharing"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
  }

  assert {
    condition     = length(aws_bedrockagentcore_resource_policy.agent) == 0 && length(aws_bedrockagentcore_agent_runtime.this) == 1
    error_message = "The policies go and the runtime stays."
  }
}

run "harness_shared_with_other_accounts" {
  command   = apply
  state_key = "harness_shared_with_other_accounts"

  variables {
    shared_with = { web = { role_arn = "arn:aws:iam::444455556666:role/web" }, ops = { role_arn = "arn:aws:iam::777788889999:role/ops" } }
  }

  assert {
    condition     = module.caller_role[0].name == "shop-prod-support-agent-caller-us-east-1" && output.caller_role_arn == "arn:aws:iam::111122223333:role/mocked" && length(aws_bedrockagentcore_resource_policy.agent) == 0
    error_message = "A harness has no policy, so the other accounts assume a role."
  }
}

run "evaluation" {
  command   = apply
  state_key = "evaluation"

  variables {
    endpoints   = { live = { version = 1 } }
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    evaluation = {
      evaluators = {
        polite = { description = "Is it polite?", instructions = "Rate {context}", model = { id = "amazon.nova-pro-v1:0" }, ratings = { good = { definition = "Polite", value = 1 }, bad = { definition = "Rude", value = 0 } } }
        tone   = { level = "trace", instructions = "Rate {assistant_turn}", model = { id = "us.amazon.nova-2-lite-v1:0" }, ratings = { warm = { definition = "Warm" }, cold = { definition = "Cold" } } }
        format = { level = "tool_call", lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:check", timeout_seconds = 30 } }
      }
      online = { endpoint = "live", builtin = ["Builtin.Helpfulness"], sampling_percent = 5, session_timeout_minutes = 20, enabled = false }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_evaluator.this["polite"].evaluator_name == "shop_prod_support_polite" && aws_bedrockagentcore_evaluator.this["polite"].level == "SESSION" && aws_bedrockagentcore_evaluator.this["polite"].description == "Is it polite?" && aws_bedrockagentcore_evaluator.this["polite"].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && nonsensitive(aws_bedrockagentcore_evaluator.this["polite"].evaluator_config[0].llm_as_a_judge[0].instructions) == "Rate {context}" && aws_bedrockagentcore_evaluator.this["polite"].evaluator_config[0].llm_as_a_judge[0].model_config[0].bedrock_evaluator_model_config[0].model_id == "amazon.nova-pro-v1:0"
    error_message = "An own evaluator must have its instructions and model."
  }

  assert {
    condition     = { for rating in aws_bedrockagentcore_evaluator.this["polite"].evaluator_config[0].llm_as_a_judge[0].rating_scale[0].numerical : rating.label => rating.value } == { good = 1, bad = 0 } && length(aws_bedrockagentcore_evaluator.this["polite"].evaluator_config[0].llm_as_a_judge[0].rating_scale[0].categorical) == 0 && { for rating in aws_bedrockagentcore_evaluator.this["tone"].evaluator_config[0].llm_as_a_judge[0].rating_scale[0].categorical : rating.label => rating.definition } == { warm = "Warm", cold = "Cold" } && aws_bedrockagentcore_evaluator.this["tone"].level == "TRACE"
    error_message = "Ratings with and without numbers must work."
  }

  assert {
    condition     = aws_bedrockagentcore_evaluator.this["format"].evaluator_config[0].code_based[0].lambda_config[0].lambda_arn == "arn:aws:lambda:us-east-1:111122223333:function:check" && aws_bedrockagentcore_evaluator.this["format"].evaluator_config[0].code_based[0].lambda_config[0].lambda_timeout_in_seconds == 30 && length(aws_bedrockagentcore_evaluator.this["format"].evaluator_config[0].llm_as_a_judge) == 0 && aws_bedrockagentcore_evaluator.this["format"].level == "TOOL_CALL"
    error_message = "A function can score too."
  }

  assert {
    condition     = aws_bedrockagentcore_online_evaluation_config.this[0].enable_on_create == false && aws_bedrockagentcore_online_evaluation_config.this[0].execution_status == "DISABLED" && aws_bedrockagentcore_online_evaluation_config.this[0].rule[0].sampling_config[0].sampling_percentage == 5 && aws_bedrockagentcore_online_evaluation_config.this[0].rule[0].session_config[0].session_timeout_minutes == 20 && contains([for evaluator in aws_bedrockagentcore_online_evaluation_config.this[0].evaluator : evaluator.evaluator_id], "Builtin.Helpfulness") && contains([for evaluator in aws_bedrockagentcore_online_evaluation_config.this[0].evaluator : evaluator.evaluator_id], "shop_prod_support_polite-a1b2c3d4e5")
    error_message = "Scoring must use both kinds of evaluators and can pause."
  }

  assert {
    condition     = aws_bedrockagentcore_online_evaluation_config.this[0].data_source_config[0].cloudwatch_logs[0].service_names == tolist(["harness_shop_prod_support.live"]) && aws_bedrockagentcore_online_evaluation_config.this[0].data_source_config[0].cloudwatch_logs[0].log_group_names == tolist(["/aws/bedrock-agentcore/runtimes/harness_shop_prod_support-f6g7h8i9j0-live"]) && aws_bedrockagentcore_online_evaluation_config.this[0].online_evaluation_config_name == "shop_prod_support"
    error_message = "The scores must read the endpoint that you named, of the runtime behind the harness."
  }

  assert {
    condition     = module.evaluation_role[0].name == "shop-prod-support-agent-evaluation-us-east-1" && aws_bedrockagentcore_online_evaluation_config.this[0].evaluation_execution_role_arn == "arn:aws:iam::111122223333:role/mocked" && jsonencode(local.evaluation_lambda_arns) == jsonencode(["arn:aws:lambda:us-east-1:111122223333:function:check"]) && length(local.evaluation_model_arns) == 3
    error_message = "The role for scores must know the models and the function."
  }
}

run "evaluation_off_again" {
  command   = apply
  state_key = "evaluation"

  variables {
    evaluation = null
  }

  assert {
    condition     = length(aws_bedrockagentcore_evaluator.this) + length(aws_bedrockagentcore_online_evaluation_config.this) + length(module.evaluation_role) == 0 && length(aws_bedrockagentcore_harness.this) == 1
    error_message = "The scores go and the agent stays."
  }
}

run "evaluation_with_own_role_and_log_group" {
  command   = apply
  state_key = "evaluation_with_own_role_and_log_group"

  variables {
    evaluation = { online = { builtin = ["Builtin.Helpfulness"], log_group_names = ["aws/spans"] }, role = { arn = "arn:aws:iam::111122223333:role/scores" } }
  }

  assert {
    condition     = length(module.evaluation_role) == 0 && aws_bedrockagentcore_online_evaluation_config.this[0].evaluation_execution_role_arn == "arn:aws:iam::111122223333:role/scores" && aws_bedrockagentcore_online_evaluation_config.this[0].data_source_config[0].cloudwatch_logs[0].log_group_names == tolist(["aws/spans"]) && aws_bedrockagentcore_online_evaluation_config.this[0].execution_status == "ENABLED" && aws_bedrockagentcore_online_evaluation_config.this[0].rule[0].sampling_config[0].sampling_percentage == 10
    error_message = "Your own role and log group."
  }
}

run "evaluation_of_own_traces" {
  command   = apply
  state_key = "evaluation_of_own_traces"

  variables {
    evaluation = { online = { builtin = ["Builtin.Helpfulness"], log_group_names = ["/shop-prod/runs"], service_name = "shop-prod" } }
  }

  assert {
    condition     = aws_bedrockagentcore_online_evaluation_config.this[0].data_source_config[0].cloudwatch_logs[0].service_names == tolist(["shop-prod"]) && aws_bedrockagentcore_online_evaluation_config.this[0].data_source_config[0].cloudwatch_logs[0].log_group_names == tolist(["/shop-prod/runs"])
    error_message = "Traces of your own app must be found by the name in them."
  }
}

run "logs_of_the_memory" {
  command   = apply
  state_key = "logs_of_the_memory"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    memory      = {}
    logs        = { create = true, types = ["memory"], retention_in_days = 14 }
  }

  assert {
    condition     = module.log_group[0].name == "/aws/vendedlogs/bedrock-agentcore/shop-prod-support/agent" && jsonencode(keys(module.log_export[0].log_delivery_ids)) == jsonencode(["memory"]) && local.log_sources["memory"].resource_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shop_prod_support-a1b2c3d4e5"
    error_message = "Only the log of the memory is sent."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    memory      = {}
    alarms      = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", disabled = ["throttles"], thresholds = { system_errors = 5, latency = 30000, throttles = 9 } }
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["latency", "memory_errors", "system_errors"])
    error_message = "disabled wins over thresholds, and latency needs a limit. Got ${jsonencode(keys(output.alarm_arns))}."
  }

  assert {
    condition     = local.alarms["system_errors"].threshold == 5 && local.alarms["system_errors"].metric_queries.query.expression == "SELECT SUM(SystemErrors) FROM \"AWS/Bedrock-AgentCore\" WHERE Resource = 'arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/harness_shop_prod_support-f6g7h8i9j0'" && local.alarms["memory_errors"].metric_queries.query.expression == "SELECT SUM(Errors) FROM \"AWS/Bedrock-AgentCore\" WHERE Resource = 'arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shop_prod_support-a1b2c3d4e5'" && startswith(local.alarms["latency"].metric_queries.query.expression, "SELECT AVG(Latency)")
    error_message = "Each alarm must watch only this agent and this memory."
  }
}

run "alarms_with_defaults" {
  command   = apply
  state_key = "alarms_with_defaults"

  variables {
    alarms = { create = true }
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["system_errors", "throttles"])
    error_message = "Without thresholds only errors and refused calls have an alarm."
  }
}

run "own_role" {
  command   = apply
  state_key = "own_role"

  variables {
    role = { arn = "arn:aws:iam::111122223333:role/agent" }
  }

  assert {
    condition     = length(module.role) == 0 && aws_bedrockagentcore_harness.this[0].execution_role_arn == "arn:aws:iam::111122223333:role/agent" && output.role_arn == "arn:aws:iam::111122223333:role/agent"
    error_message = "The agent must use your role."
  }
}

run "more_rights_for_the_role" {
  command   = apply
  state_key = "more_rights_for_the_role"

  variables {
    inline_policies          = { orders = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Action = ["dynamodb:GetItem"], Resource = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" }] }) }
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/orders"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  assert {
    condition     = length(module.role) == 1 && keys(local.role_policies) == ["orders", "run-agent"] && jsondecode(local.role_policies.orders.json).Statement[0].Action[0] == "dynamodb:GetItem"
    error_message = "The role must take more policies and a boundary."
  }
}

run "null_inputs" {
  command   = apply
  state_key = "null_inputs"

  variables {
    agent_name               = null
    guardrail                = null
    skills                   = null
    container                = null
    runtime                  = null
    network                  = null
    jwt                      = null
    gateway                  = null
    memory                   = null
    browser                  = null
    code_interpreter         = null
    evaluation               = null
    kms_key_arn              = null
    role                     = null
    permissions_boundary_arn = null
    tags                     = null
    tools                    = { builtin = null, gateway = null }
    functions                = null
    environment_variables    = null
    limits                   = { idle_seconds = null, max_iterations = null }
    api_keys                 = null
    gateways                 = null
    mcp_servers              = null
    endpoints                = null
    shared_with              = null
    encryption               = null
    type                     = null
    managed_policy_arns      = null
    inline_policies          = null
    logs                     = { create = null, types = null, retention_in_days = null }
    alarms                   = null
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].allowed_tools == tolist(["todo_write"]) && aws_bedrockagentcore_harness.this[0].max_iterations == 75 && aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].lifecycle_configuration[0].idle_runtime_session_timeout == 900
    error_message = "Null must be the same as left out."
  }
}

run "govcloud" {
  command   = apply
  providers = { aws = aws.gov }
  state_key = "govcloud"

  variables {
    model = { id = "us-gov.anthropic.claude-sonnet-4-5" }
  }

  assert {
    condition     = jsonencode(one([for s in local.role_statements : s if s.Sid == "CallModel"]).Resource) == jsonencode(["arn:aws-us-gov:bedrock:us-gov-west-1:111122223333:inference-profile/us-gov.anthropic.claude-sonnet-4-5", "arn:aws-us-gov:bedrock:*::foundation-model/anthropic.claude-sonnet-4-5"]) && output.runtime_arn == null && strcontains(jsonencode(local.role_statements), "arn:aws-us-gov:logs:us-gov-west-1:111122223333:")
    error_message = "ARNs must use the partition and Region of the provider."
  }
}

run "smallest_limits" {
  command   = plan
  state_key = "smallest_limits"

  variables {
    limits = { idle_seconds = 60, max_lifetime_seconds = 60, max_iterations = 1, timeout_seconds = 1, max_tokens = 1 }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].max_tokens == 1
    error_message = "The smallest limits must work."
  }
}

run "largest_limits" {
  command   = apply
  state_key = "largest_limits"

  variables {
    limits = { idle_seconds = 28800, max_lifetime_seconds = 28800 }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].lifecycle_configuration[0].idle_runtime_session_timeout == 28800
    error_message = "The largest limits must work."
  }
}

run "longest_harness_name" {
  command   = apply
  state_key = "longest_harness_name"

  variables {
    agent_name = "a234567890123456789012345678901234567890"
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].harness_name == "a234567890123456789012345678901234567890"
    error_message = "40 characters must work."
  }
}

run "own_gateway" {
  command   = apply
  state_key = "gateway"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    tools       = { gateway = ["orders___*"] }
    gateway = {
      targets = {
        orders = {
          lambda = {
            arn   = "arn:aws:lambda:us-east-1:111122223333:function:orders"
            tools = { find = { description = "Find an order", input_schema = jsonencode({ type = "object", properties = { id = { type = "string" } } }) } }
          }
        }
      }
    }
  }

  assert {
    condition     = length(module.gateway) == 1 && output.gateway_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/shop-prod-support-a1b2c3d4e5" && output.gateway_url == "https://shop-prod-support-a1b2c3d4e5.gateway.bedrock-agentcore.us-east-1.amazonaws.com/mcp"
    error_message = "The agent must have its own gateway."
  }

  assert {
    condition     = { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t }["gateway"].config[0].agentcore_gateway[0].gateway_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/shop-prod-support-a1b2c3d4e5" && aws_bedrockagentcore_harness.this[0].allowed_tools == tolist(["todo_write", "@gateway/orders___*"]) && jsonencode(one([for s in local.role_statements : s if s.Sid == "CallGateways"]).Resource) == jsonencode(["arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/shop-prod-support-a1b2c3d4e5"])
    error_message = "The agent may call this gateway, and only the listed tools."
  }
}

run "own_gateway_off_again" {
  command   = apply
  state_key = "gateway"

  variables {
    gateway = null
  }

  assert {
    condition     = length(module.gateway) == 0 && length(aws_bedrockagentcore_harness.this[0].tool) == 0 && length(aws_bedrockagentcore_harness.this) == 1
    error_message = "The gateway goes and the agent stays."
  }
}

run "runtime_with_own_gateway" {
  command   = apply
  state_key = "runtime_with_own_gateway"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    encryption    = "aws_key"
    gateway       = { targets = { docs = { mcp_server = { url = "https://mcp.example.com/mcp" }, login = { type = "none" } } } }
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].environment_variables["AGENT_GATEWAYS"] == jsonencode({ gateway = "https://shop-prod-support-a1b2c3d4e5.gateway.bedrock-agentcore.us-east-1.amazonaws.com/mcp" })
    error_message = "The code must get the address of the gateway."
  }
}

run "refuses_application" {
  command   = plan
  state_key = "refuses_application"

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "refuses_environment" {
  command   = plan
  state_key = "refuses_environment"

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "refuses_name" {
  command   = plan
  state_key = "refuses_name"

  variables {
    name = "a--b"
  }

  expect_failures = [var.name]
}

run "refuses_too_many_tags" {
  command   = plan
  state_key = "refuses_too_many_tags"

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "refuses_tag_of_aws" {
  command   = plan
  state_key = "refuses_tag_of_aws"

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "refuses_long_harness_name" {
  command   = plan
  state_key = "refuses_long_harness_name"

  variables {
    name = "a-very-long-name-for-an-agent-that-aws-refuses"
  }

  expect_failures = [var.agent_name]
}

run "refuses_agent_name_with_hyphen" {
  command   = plan
  state_key = "refuses_agent_name_with_hyphen"

  variables {
    agent_name = "my-agent"
  }

  expect_failures = [var.agent_name]
}

run "refuses_long_runtime_name" {
  command   = plan
  state_key = "refuses_long_runtime_name"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    agent_name    = "a23456789012345678901234567890123456789012345678x"
  }

  expect_failures = [var.agent_name]
}

run "refuses_type" {
  command   = plan
  state_key = "refuses_type"

  variables {
    type = "agent"
  }

  expect_failures = [var.type]
}

run "refuses_harness_without_model" {
  command   = plan
  state_key = "refuses_harness_without_model"

  variables {
    model = null
  }

  expect_failures = [var.type]
}

run "refuses_harness_without_prompt" {
  command   = plan
  state_key = "refuses_harness_without_prompt"

  variables {
    system_prompt = null
  }

  expect_failures = [var.type]
}

run "refuses_harness_with_runtime" {
  command   = plan
  state_key = "refuses_harness_with_runtime"

  variables {
    runtime = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
  }

  expect_failures = [var.type]
}

run "refuses_runtime_without_code" {
  command   = plan
  state_key = "refuses_runtime_without_code"

  variables {
    type          = "runtime"
    system_prompt = null
  }

  expect_failures = [var.type]
}

run "refuses_runtime_with_prompt" {
  command   = plan
  state_key = "refuses_runtime_with_prompt"

  variables {
    type          = "runtime"
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    system_prompt = "x"
  }

  expect_failures = [var.type]
}

run "refuses_runtime_with_builtin" {
  command   = plan
  state_key = "refuses_runtime_with_builtin"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    tools         = { builtin = ["read"] }
  }

  expect_failures = [var.type]
}

run "refuses_runtime_with_functions" {
  command   = plan
  state_key = "refuses_runtime_with_functions"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    functions     = { a = { description = "b", parameters = "{}" } }
  }

  expect_failures = [var.type]
}

run "refuses_runtime_with_skills" {
  command   = plan
  state_key = "refuses_runtime_with_skills"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    skills        = { aws = ["core-skills/*"] }
  }

  expect_failures = [var.type]
}

run "refuses_runtime_with_container" {
  command   = plan
  state_key = "refuses_runtime_with_container"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    container     = { image_uri = "public.ecr.aws/docker/library/node:slim" }
  }

  expect_failures = [var.type]
}

run "refuses_runtime_with_iterations" {
  command   = plan
  state_key = "refuses_runtime_with_iterations"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    limits        = { max_iterations = 5 }
  }

  expect_failures = [var.type]
}

run "refuses_runtime_with_tokens" {
  command   = plan
  state_key = "refuses_runtime_with_tokens"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    limits        = { max_tokens = 5 }
  }

  expect_failures = [var.type]
}

run "refuses_runtime_with_timeout" {
  command   = plan
  state_key = "refuses_runtime_with_timeout"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    limits        = { timeout_seconds = 5 }
  }

  expect_failures = [var.type]
}

run "refuses_runtime_with_temperature" {
  command   = plan
  state_key = "refuses_runtime_with_temperature"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    model         = { id = "a", temperature = 1 }
  }

  expect_failures = [var.type]
}

run "refuses_model_provider" {
  command   = plan
  state_key = "refuses_model_provider"

  variables {
    model = { provider = "azure", id = "a" }
  }

  expect_failures = [var.model]
}

run "refuses_model_id_with_space" {
  command   = plan
  state_key = "refuses_model_id_with_space"

  variables {
    model = { id = "a b" }
  }

  expect_failures = [var.model]
}

run "refuses_openai_without_key" {
  command   = plan
  state_key = "refuses_openai_without_key"

  variables {
    model = { provider = "openai", id = "gpt-5.4" }
  }

  expect_failures = [var.model]
}

run "refuses_bedrock_with_key" {
  command   = plan
  state_key = "refuses_bedrock_with_key"

  variables {
    model = { id = "a", api_key = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:a-a1b2c3" } }
  }

  expect_failures = [var.model]
}

run "refuses_model_arn_without_rights" {
  command   = plan
  state_key = "refuses_model_arn_without_rights"

  variables {
    model = { id = "arn:aws:bedrock:us-east-1:111122223333:application-inference-profile/a1b2" }
  }

  expect_failures = [var.model]
}

run "refuses_wrong_invoke_arn" {
  command   = plan
  state_key = "refuses_wrong_invoke_arn"

  variables {
    model = { id = "a", invoke_arns = ["*"] }
  }

  expect_failures = [var.model]
}

run "refuses_api_format" {
  command   = plan
  state_key = "refuses_api_format"

  variables {
    model = { id = "a", api_format = "grpc" }
  }

  expect_failures = [var.model]
}

run "refuses_api_format_for_gemini" {
  command   = plan
  state_key = "refuses_api_format_for_gemini"

  variables {
    model = { provider = "gemini", id = "a", api_format = "responses", api_key = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:a-a1b2c3" } }
  }

  expect_failures = [var.model]
}

run "refuses_api_base_for_bedrock" {
  command   = plan
  state_key = "refuses_api_base_for_bedrock"

  variables {
    model = { id = "a", api_base = "https://example.com" }
  }

  expect_failures = [var.model]
}

run "refuses_top_k_for_bedrock" {
  command   = plan
  state_key = "refuses_top_k_for_bedrock"

  variables {
    model = { id = "a", top_k = 5 }
  }

  expect_failures = [var.model]
}

run "refuses_temperature" {
  command   = plan
  state_key = "refuses_temperature"

  variables {
    model = { id = "a", temperature = 3 }
  }

  expect_failures = [var.model]
}

run "refuses_top_p" {
  command   = plan
  state_key = "refuses_top_p"

  variables {
    model = { id = "a", top_p = 2 }
  }

  expect_failures = [var.model]
}

run "refuses_max_tokens_zero" {
  command   = plan
  state_key = "refuses_max_tokens_zero"

  variables {
    model = { id = "a", max_tokens = 0 }
  }

  expect_failures = [var.model]
}

run "refuses_params_that_are_no_json" {
  command   = plan
  state_key = "refuses_params_that_are_no_json"

  variables {
    model = { id = "a", additional_params = "x" }
  }

  expect_failures = [var.model]
}

run "refuses_guardrail_in_params" {
  command   = plan
  state_key = "refuses_guardrail_in_params"

  variables {
    model = { id = "a", additional_params = jsonencode({ guardrailConfig = {} }) }
  }

  expect_failures = [var.model]
}

run "refuses_key_value_for_model" {
  command   = plan
  state_key = "refuses_key_value_for_model"

  variables {
    model = { provider = "openai", id = "a", api_key = { secret_arn = "my-key-value" } }
  }

  expect_failures = [var.model]
}

run "refuses_guardrail_version" {
  command   = plan
  state_key = "refuses_guardrail_version"

  variables {
    guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc", version = "latest" }
  }

  expect_failures = [var.guardrail]
}

run "refuses_guardrail_with_other_model" {
  command   = plan
  state_key = "refuses_guardrail_with_other_model"

  variables {
    model     = { provider = "openai", id = "a", api_key = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:a-a1b2c3" } }
    guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc", version = "1" }
  }

  expect_failures = [var.guardrail]
}

run "refuses_empty_prompt" {
  command   = plan
  state_key = "refuses_empty_prompt"

  variables {
    system_prompt = " "
  }

  expect_failures = [var.system_prompt]
}

run "refuses_all_tools" {
  command   = plan
  state_key = "refuses_all_tools"

  variables {
    tools = { builtin = ["*"] }
  }

  expect_failures = [var.tools]
}

run "refuses_no_tools" {
  command   = plan
  state_key = "refuses_no_tools"

  variables {
    tools = { builtin = [] }
  }

  expect_failures = [var.tools]
}

run "refuses_gateway_tools_without_gateway" {
  command   = plan
  state_key = "refuses_gateway_tools_without_gateway"

  variables {
    tools = { gateway = ["a"] }
  }

  expect_failures = [var.tools]
}

run "refuses_function_schema" {
  command   = plan
  state_key = "refuses_function_schema"

  variables {
    functions = { a = { description = "b", parameters = "x" } }
  }

  expect_failures = [var.functions]
}

run "refuses_empty_skills" {
  command   = plan
  state_key = "refuses_empty_skills"

  variables {
    skills = {}
  }

  expect_failures = [var.skills]
}

run "refuses_skill_prefix" {
  command   = plan
  state_key = "refuses_skill_prefix"

  variables {
    skills = { s3 = { a = { bucket = "shop-skills", prefix = "style" } } }
  }

  expect_failures = [var.skills]
}

run "refuses_skill_url_with_password" {
  command   = plan
  state_key = "refuses_skill_url_with_password"

  variables {
    skills = { git = { a = { url = "https://me:pw@example.com/a" } } }
  }

  expect_failures = [var.skills]
}

run "refuses_skill_with_unknown_key" {
  command   = plan
  state_key = "refuses_skill_with_unknown_key"

  variables {
    skills = { git = { a = { url = "https://example.com/a", api_key = "x" } } }
  }

  expect_failures = [var.skills]
}

run "refuses_skill_path_up" {
  command   = plan
  state_key = "refuses_skill_path_up"

  variables {
    skills = { aws = ["../a"] }
  }

  expect_failures = [var.skills]
}

run "skill_folder_without_own_image" {
  command   = plan
  state_key = "skill_folder_without_own_image"

  variables {
    skills = { paths = [".agents/skills/refunds"] }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].skill[0].path == ".agents/skills/refunds" && length(aws_bedrockagentcore_harness.this[0].environment_artifact) == 0
    error_message = "A folder that a command makes at the start of a session needs no own image."
  }
}

run "harness_image_with_tag_and_digest" {
  command   = plan
  state_key = "harness_image_with_tag_and_digest"

  variables {
    container = { image_uri = "public.ecr.aws/shop/agent:1.0.0@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef" }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].environment_artifact[0].container_configuration[0].container_uri == "public.ecr.aws/shop/agent:1.0.0@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    error_message = "An image can have a tag and a digest."
  }
}

run "runtime_image_with_tag_and_digest" {
  command   = plan
  state_key = "runtime_image_with_tag_and_digest"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/a:1@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef" }
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_artifact[0].container_configuration[0].container_uri == "111122223333.dkr.ecr.us-east-1.amazonaws.com/a:1@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef" && one([for statement in local.role_statements : statement.Resource if statement.Sid == "PullImage"])[0] == "arn:aws:ecr:us-east-1:111122223333:repository/a"
    error_message = "An image can have a tag and a digest, and the role may pull its repository."
  }
}

run "refuses_image_of_docker_hub" {
  command   = plan
  state_key = "refuses_image_of_docker_hub"

  variables {
    container = { image_uri = "docker.io/library/node:slim" }
  }

  expect_failures = [var.container]
}

run "refuses_image_without_tag" {
  command   = plan
  state_key = "refuses_image_without_tag"

  variables {
    container = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/a" }
  }

  expect_failures = [var.container]
}

run "refuses_runtime_with_two_sources" {
  command   = plan
  state_key = "refuses_runtime_with_two_sources"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/a:1", code = { bucket = "a-b", prefix = "a.zip", entry_point = ["main.py"], runtime = "PYTHON_3_14" } }
  }

  expect_failures = [var.runtime]
}

run "refuses_runtime_image_from_public" {
  command   = plan
  state_key = "refuses_runtime_image_from_public"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "public.ecr.aws/a/b:1" }
  }

  expect_failures = [var.runtime]
}

run "refuses_old_python" {
  command   = plan
  state_key = "refuses_old_python"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { code = { bucket = "a-b", prefix = "a.zip", entry_point = ["main.py"], runtime = "PYTHON_3_11" } }
  }

  expect_failures = [var.runtime]
}

run "refuses_protocol" {
  command   = plan
  state_key = "refuses_protocol"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/a:1", protocol = "grpc" }
  }

  expect_failures = [var.runtime]
}

run "refuses_header_of_aws" {
  command   = plan
  state_key = "refuses_header_of_aws"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/a:1", request_headers = ["x-amz-date"] }
  }

  expect_failures = [var.runtime]
}

run "refuses_header_that_aws_keeps" {
  command   = plan
  state_key = "refuses_header_that_aws_keeps"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/a:1", request_headers = ["X-Tenant", "User-Agent"] }
  }

  expect_failures = [var.runtime]
}

run "refuses_authorization_without_jwt" {
  command   = plan
  state_key = "refuses_authorization_without_jwt"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/a:1", request_headers = ["Authorization"] }
  }

  expect_failures = [var.runtime]
}

run "refuses_variable_of_the_module" {
  command   = plan
  state_key = "refuses_variable_of_the_module"

  variables {
    environment_variables = { AGENT_NAME = "x" }
  }

  expect_failures = [var.environment_variables]
}

run "largest_environment_variables" {
  command   = plan
  state_key = "largest_environment_variables"

  variables {
    environment_variables = { TEXT = format("%04065d", 0) }
  }

  assert {
    condition     = sum([for name, value in nonsensitive(aws_bedrockagentcore_harness.this[0].environment_variables) : length(name) + length(value)]) == 4096
    error_message = "All variables of a harness together may have 4096 characters."
  }
}

run "refuses_too_many_characters_in_variables" {
  command   = plan
  state_key = "refuses_too_many_characters_in_variables"

  variables {
    environment_variables = { ONE = format("%02100d", 0), TWO = format("%02100d", 0) }
  }

  expect_failures = [var.environment_variables]
}

run "refuses_too_many_characters_with_those_of_the_module" {
  command   = plan
  state_key = "refuses_too_many_characters_with_those_of_the_module"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/a:1" }
    mcp_servers   = { for index in range(30) : "server-${index}" => { url = "https://mcp-${index}.example.com/${format("%0100d", index)}" } }
  }

  expect_failures = [aws_bedrockagentcore_agent_runtime.this]
}

run "refuses_idle_above_lifetime" {
  command   = plan
  state_key = "refuses_idle_above_lifetime"

  variables {
    limits = { idle_seconds = 900, max_lifetime_seconds = 600 }
  }

  expect_failures = [var.limits]
}

run "refuses_idle_too_short" {
  command   = plan
  state_key = "refuses_idle_too_short"

  variables {
    limits = { idle_seconds = 59 }
  }

  expect_failures = [var.limits]
}

run "refuses_zero_iterations" {
  command   = plan
  state_key = "refuses_zero_iterations"

  variables {
    limits = { max_iterations = 0 }
  }

  expect_failures = [var.limits]
}

run "refuses_one_subnet" {
  command   = plan
  state_key = "refuses_one_subnet"

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  expect_failures = [var.network]
}

run "refuses_subnet_id" {
  command   = plan
  state_key = "refuses_subnet_id"

  variables {
    network = { subnet_ids = ["a", "b"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  expect_failures = [var.network]
}

run "refuses_discovery_url" {
  command   = plan
  state_key = "refuses_discovery_url"

  variables {
    jwt = { discovery_url = "http://login.example.com", clients = ["a"] }
  }

  expect_failures = [var.jwt]
}

run "refuses_jwt_without_limits" {
  command   = plan
  state_key = "refuses_jwt_without_limits"

  variables {
    jwt = { discovery_url = "https://login.example.com/.well-known/openid-configuration" }
  }

  expect_failures = [var.jwt]
}

run "refuses_claim_with_both" {
  command   = plan
  state_key = "refuses_claim_with_both"

  variables {
    jwt = { discovery_url = "https://login.example.com/.well-known/openid-configuration", claims = { a = { value = "b", any_of = ["c"] } } }
  }

  expect_failures = [var.jwt]
}

run "refuses_api_key_label_model" {
  command   = plan
  state_key = "refuses_api_key_label_model"

  variables {
    api_keys = { model = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:a-a1b2c3" } }
  }

  expect_failures = [var.api_keys]
}

run "refuses_api_key_value" {
  command   = plan
  state_key = "refuses_api_key_value"

  variables {
    api_keys = { docs = { secret_arn = "my-key-value" } }
  }

  expect_failures = [var.api_keys]
}

run "refuses_empty_gateway" {
  command   = plan
  state_key = "refuses_empty_gateway"

  variables {
    encryption = "aws_key"
    gateway    = { targets = {} }
  }

  expect_failures = [var.gateway]
}

run "refuses_gateway_arn" {
  command   = plan
  state_key = "refuses_gateway_arn"

  variables {
    gateways = { a = { arn = "a" } }
  }

  expect_failures = [var.gateways]
}

run "refuses_label_twice" {
  command   = plan
  state_key = "refuses_label_twice"

  variables {
    gateways    = { a = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/a-b" } }
    mcp_servers = { a = { url = "https://example.com" } }
  }

  expect_failures = [var.gateways]
}

run "refuses_label_browser" {
  command   = plan
  state_key = "refuses_label_browser"

  variables {
    mcp_servers = { browser = { url = "https://example.com" } }
  }

  expect_failures = [var.gateways]
}

run "refuses_long_tool_name" {
  command   = plan
  state_key = "refuses_long_tool_name"

  variables {
    mcp_servers = { a = { url = "https://example.com", tools = ["a2345678901234567890123456789012345678901234567890123456789012345"] } }
  }

  expect_failures = [var.gateways]
}

run "refuses_mcp_without_tls" {
  command   = plan
  state_key = "refuses_mcp_without_tls"

  variables {
    mcp_servers = { a = { url = "http://example.com" } }
  }

  expect_failures = [var.mcp_servers]
}

run "refuses_mcp_with_a_key_in_a_header" {
  command   = plan
  state_key = "refuses_mcp_with_a_key_in_a_header"

  variables {
    mcp_servers = { a = { url = "https://example.com", headers = { Authorization = "Bearer abc" } } }
  }

  expect_failures = [var.mcp_servers]
}

run "refuses_existing_memory_with_settings" {
  command   = plan
  state_key = "refuses_existing_memory_with_settings"

  variables {
    encryption = "aws_key"
    memory     = { existing = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/a-b" }, retention_days = 90 }
  }

  expect_failures = [var.memory]
}

run "refuses_retention" {
  command   = plan
  state_key = "refuses_retention"

  variables {
    encryption = "aws_key"
    memory     = { retention_days = 6 }
  }

  expect_failures = [var.memory]
}

run "refuses_strategy_type" {
  command   = plan
  state_key = "refuses_strategy_type"

  variables {
    encryption = "aws_key"
    memory     = { strategies = { a = { type = "facts" } } }
  }

  expect_failures = [var.memory]
}

run "refuses_strategy_twice" {
  command   = plan
  state_key = "refuses_strategy_twice"

  variables {
    encryption = "aws_key"
    memory     = { strategies = { a = { type = "semantic" }, b = { type = "semantic" } } }
  }

  expect_failures = [var.memory]
}

run "refuses_namespace_without_slash" {
  command   = plan
  state_key = "refuses_namespace_without_slash"

  variables {
    encryption = "aws_key"
    memory     = { strategies = { a = { type = "semantic", namespace = "/a" } } }
  }

  expect_failures = [var.memory]
}

run "refuses_summary_without_session" {
  command   = plan
  state_key = "refuses_summary_without_session"

  variables {
    encryption = "aws_key"
    memory     = { strategies = { a = { type = "summary", namespace = "/a/{actorId}/" } } }
  }

  expect_failures = [var.memory]
}

run "refuses_reflection_elsewhere" {
  command   = plan
  state_key = "refuses_reflection_elsewhere"

  variables {
    encryption = "aws_key"
    memory     = { strategies = { a = { type = "episodic", namespace = "/a/{sessionId}/", reflection_namespace = "/b/" } } }
  }

  expect_failures = [var.memory]
}

run "refuses_missing_prompt" {
  command   = plan
  state_key = "refuses_missing_prompt"

  variables {
    encryption = "aws_key"
    memory     = { strategies = { a = { type = "semantic", prompts = { consolidation = "x" } } }, model = { id = "a" } }
  }

  expect_failures = [var.memory]
}

run "refuses_prompts_without_model" {
  command   = plan
  state_key = "refuses_prompts_without_model"

  variables {
    encryption = "aws_key"
    memory     = { strategies = { a = { type = "summary", prompts = { consolidation = "x" } } } }
  }

  expect_failures = [var.memory]
}

run "refuses_memory_model_without_prompts" {
  command   = plan
  state_key = "refuses_memory_model_without_prompts"

  variables {
    encryption = "aws_key"
    memory     = { model = { id = "a" } }
  }

  expect_failures = [var.memory]
}

run "refuses_memory_for_everybody" {
  command   = plan
  state_key = "refuses_memory_for_everybody"

  variables {
    encryption = "aws_key"
    memory     = { shared_with = { a = { role_arn = "*" } } }
  }

  expect_failures = [var.memory]
}

run "refuses_existing_browser_with_settings" {
  command   = plan
  state_key = "refuses_existing_browser_with_settings"

  variables {
    browser = { existing = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:browser-custom/a-b" }, signing = true }
  }

  expect_failures = [var.browser]
}

run "refuses_browser_in_vpc_without_network" {
  command   = plan
  state_key = "refuses_browser_in_vpc_without_network"

  variables {
    browser = { in_vpc = true }
  }

  expect_failures = [var.browser]
}

run "refuses_browser_role_without_recording" {
  command   = plan
  state_key = "refuses_browser_role_without_recording"

  variables {
    browser = { signing = true, role = { arn = "arn:aws:iam::111122223333:role/a" } }
  }

  expect_failures = [var.browser]
}

run "refuses_recording_prefix" {
  command   = plan
  state_key = "refuses_recording_prefix"

  variables {
    browser = { recording = { bucket = "shop-recordings", prefix = "a/" } }
  }

  expect_failures = [var.browser]
}

run "refuses_existing_code_interpreter_with_settings" {
  command   = plan
  state_key = "refuses_existing_code_interpreter_with_settings"

  variables {
    code_interpreter = { existing = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:code-interpreter-custom/a-b" }, internet = true }
  }

  expect_failures = [var.code_interpreter]
}

run "refuses_internet_and_vpc" {
  command   = plan
  state_key = "refuses_internet_and_vpc"

  variables {
    network          = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
    code_interpreter = { internet = true, in_vpc = true }
  }

  expect_failures = [var.code_interpreter]
}

run "refuses_code_interpreter_role" {
  command   = plan
  state_key = "refuses_code_interpreter_role"

  variables {
    code_interpreter = { role = { arn = "a" } }
  }

  expect_failures = [var.code_interpreter]
}

run "refuses_recording_role" {
  command   = plan
  state_key = "refuses_recording_role"

  variables {
    browser = { recording = { bucket = "shop-recordings" }, role = { arn = "a" } }
  }

  expect_failures = [var.browser]
}

run "refuses_memory_role" {
  command   = plan
  state_key = "refuses_memory_role"

  variables {
    encryption = "aws_key"
    memory     = { strategies = { a = { type = "summary", prompts = { consolidation = "x" } } }, model = { id = "a" }, role = { arn = "a" } }
  }

  expect_failures = [var.memory]
}

run "refuses_evaluation_role" {
  command   = plan
  state_key = "refuses_evaluation_role"

  variables {
    evaluation = { online = { builtin = ["Builtin.Helpfulness"] }, role = { arn = "a" } }
  }

  expect_failures = [var.evaluation]
}

run "public_image_in_a_vpc" {
  command   = apply
  state_key = "public_image_in_a_vpc"

  variables {
    network   = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
    container = { image_uri = "public.ecr.aws/docker/library/node:slim" }
  }

  assert {
    condition     = contains([for s in local.role_statements : s.Sid], "PullPublicImage") && contains([for s in local.role_statements : s.Sid], "PullAwsImage") && !contains([for s in local.role_statements : s.Sid], "PullImage")
    error_message = "A public image needs the login of ECR Public, also in a VPC."
  }
}

run "refuses_endpoint_default" {
  command   = plan
  state_key = "refuses_endpoint_default"

  variables {
    endpoints = { DEFAULT = {} }
  }

  expect_failures = [var.endpoints]
}

run "refuses_endpoint_version" {
  command   = plan
  state_key = "refuses_endpoint_version"

  variables {
    endpoints = { live = { version = 0 } }
  }

  expect_failures = [var.endpoints]
}

run "refuses_long_endpoint_text" {
  command   = plan
  state_key = "refuses_long_endpoint_text"

  variables {
    endpoints = { live = { description = join("", [for i in range(257) : "a"]) } }
  }

  expect_failures = [var.endpoints]
}

run "refuses_messages_below_one" {
  command   = plan
  state_key = "refuses_messages_below_one"

  variables {
    memory      = { messages = 0 }
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.memory]
}

run "refuses_service_name_without_log_group" {
  command   = plan
  state_key = "refuses_service_name_without_log_group"

  variables {
    evaluation = { online = { builtin = ["Builtin.Helpfulness"], service_name = "shop-prod" } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_service_name_with_a_slash" {
  command   = plan
  state_key = "refuses_service_name_with_a_slash"

  variables {
    evaluation = { online = { builtin = ["Builtin.Helpfulness"], log_group_names = ["/shop-prod/runs"], service_name = "shop/prod" } }
  }

  expect_failures = [var.evaluation]
}

run "client_authentication_reaches_the_gateway" {
  command   = plan
  state_key = "client_authentication_reaches_the_gateway"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

    gateway = {
      targets = { docs = { mcp_server = { url = "https://mcp.example.com/mcp" }, login = { type = "none" } } }
      oauth_clients = {
        crm = { client_id = "agent", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/crm-AbCdEf", discovery_url = "https://login.example.com/.well-known/openid-configuration", client_authentication = "CLIENT_SECRET_POST" }
      }
    }
  }

  assert {
    condition     = var.gateway.oauth_clients["crm"].client_authentication == "CLIENT_SECRET_POST"
    error_message = "Terraform drops a field that the type of gateway does not have."
  }
}

run "refuses_the_taken_policy_name" {
  command   = plan
  state_key = "refuses_the_taken_policy_name"

  variables {
    inline_policies = { run-agent = "{}" }
  }

  expect_failures = [var.inline_policies]
}

run "refuses_a_policy_that_is_no_json" {
  command   = plan
  state_key = "refuses_a_policy_that_is_no_json"

  variables {
    inline_policies = { a = "x" }
  }

  expect_failures = [var.inline_policies]
}

run "refuses_inline_policies_with_own_role" {
  command   = plan
  state_key = "refuses_inline_policies_with_own_role"

  variables {
    role            = { arn = "arn:aws:iam::111122223333:role/agent" }
    inline_policies = { a = "{}" }
  }

  expect_failures = [var.role]
}

run "refuses_empty_evaluation" {
  command   = plan
  state_key = "refuses_empty_evaluation"

  variables {
    evaluation = {}
  }

  expect_failures = [var.evaluation]
}

run "refuses_evaluator_level" {
  command   = plan
  state_key = "refuses_evaluator_level"

  variables {
    encryption = "aws_key"
    evaluation = { evaluators = { a = { level = "word", instructions = "Rate {context}", model = { id = "a" }, ratings = { a = { definition = "a" }, b = { definition = "b" } } } } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_evaluator_without_placeholder" {
  command   = plan
  state_key = "refuses_evaluator_without_placeholder"

  variables {
    encryption = "aws_key"
    evaluation = { evaluators = { a = { instructions = "Rate it", model = { id = "a" }, ratings = { a = { definition = "a" }, b = { definition = "b" } } } } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_evaluator_with_one_rating" {
  command   = plan
  state_key = "refuses_evaluator_with_one_rating"

  variables {
    encryption = "aws_key"
    evaluation = { evaluators = { a = { instructions = "Rate {context}", model = { id = "a" }, ratings = { a = { definition = "a" } } } } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_evaluator_model_arn" {
  command   = plan
  state_key = "refuses_evaluator_model_arn"

  variables {
    encryption = "aws_key"
    evaluation = { evaluators = { a = { instructions = "Rate {context}", model = { id = "arn:aws:bedrock:us-east-1:111122223333:application-inference-profile/a" }, ratings = { a = { definition = "a" }, b = { definition = "b" } } } } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_unknown_builtin_evaluator" {
  command   = plan
  state_key = "refuses_unknown_builtin_evaluator"

  variables {
    evaluation = { online = { builtin = ["Helpfulness"] } }
  }

  expect_failures = [var.evaluation]
}

run "evaluator_with_right_answers" {
  command   = plan
  state_key = "evaluator_with_right_answers"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    evaluation  = { evaluators = { exact = { level = "trace", instructions = "Compare {assistant_turn} with {expected_response}", model = { id = "amazon.nova-pro-v1:0" }, ratings = { good = { definition = "Good", value = 1 }, bad = { definition = "Bad", value = 0 } } } } }
  }

  assert {
    condition     = keys(aws_bedrockagentcore_evaluator.this) == ["exact"] && length(aws_bedrockagentcore_online_evaluation_config.this) == 0
    error_message = "An evaluator with right answers works without online."
  }
}

run "refuses_online_with_right_answers" {
  command   = plan
  state_key = "refuses_online_with_right_answers"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    evaluation  = { online = {}, evaluators = { exact = { level = "trace", instructions = "Compare {assistant_turn} with {expected_response}", model = { id = "amazon.nova-pro-v1:0" }, ratings = { good = { definition = "Good", value = 1 }, bad = { definition = "Bad", value = 0 } } } } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_online_without_evaluators" {
  command   = plan
  state_key = "refuses_online_without_evaluators"

  variables {
    evaluation = { online = {} }
  }

  expect_failures = [var.evaluation]
}

run "refuses_sampling" {
  command   = plan
  state_key = "refuses_sampling"

  variables {
    evaluation = { online = { builtin = ["Builtin.Helpfulness"], sampling_percent = 0 } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_evaluation_role_without_online" {
  command   = plan
  state_key = "refuses_evaluation_role_without_online"

  variables {
    encryption = "aws_key"
    evaluation = { evaluators = { a = { instructions = "Rate {context}", model = { id = "a" }, ratings = { a = { definition = "a" }, b = { definition = "b" } } } }, role = { arn = "arn:aws:iam::111122223333:role/a" } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_sharing_with_an_account" {
  command   = plan
  state_key = "refuses_sharing_with_an_account"

  variables {
    shared_with = { a = { role_arn = "arn:aws:iam::444455556666:root" } }
  }

  expect_failures = [var.shared_with]
}

run "refuses_sharing_with_jwt" {
  command   = plan
  state_key = "refuses_sharing_with_jwt"

  variables {
    jwt         = { discovery_url = "https://login.example.com/.well-known/openid-configuration", clients = ["a"] }
    shared_with = { a = { role_arn = "arn:aws:iam::444455556666:role/a" } }
  }

  expect_failures = [var.shared_with]
}

run "refuses_encryption" {
  command   = plan
  state_key = "refuses_encryption"

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "refuses_memory_without_key" {
  command   = plan
  state_key = "refuses_memory_without_key"

  variables {
    memory = {}
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_key_alias" {
  command   = plan
  state_key = "refuses_key_alias"

  variables {
    kms_key_arn = "alias/shop"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_key_with_aws_key" {
  command   = plan
  state_key = "refuses_key_with_aws_key"

  variables {
    encryption  = "aws_key"
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_role_arn" {
  command   = plan
  state_key = "refuses_role_arn"

  variables {
    role = { arn = "agent" }
  }

  expect_failures = [var.role]
}

run "refuses_role_with_policies" {
  command   = plan
  state_key = "refuses_role_with_policies"

  variables {
    role                = { arn = "arn:aws:iam::111122223333:role/a" }
    managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
  }

  expect_failures = [var.role]
}

run "refuses_log_retention" {
  command   = plan
  state_key = "refuses_log_retention"

  variables {
    encryption = "aws_key"
    memory     = {}
    logs       = { create = true, retention_in_days = 4 }
  }

  expect_failures = [var.logs]
}

run "refuses_log_type" {
  command   = plan
  state_key = "refuses_log_type"

  variables {
    encryption = "aws_key"
    memory     = {}
    logs       = { create = true, types = ["usage"] }
  }

  expect_failures = [var.logs]
}

run "refuses_logs_of_a_plain_harness" {
  command   = plan
  state_key = "refuses_logs_of_a_plain_harness"

  variables {
    encryption = "aws_key"
    logs       = { create = true }
  }

  expect_failures = [var.logs]
}

run "refuses_alarm_key" {
  command   = plan
  state_key = "refuses_alarm_key"

  variables {
    alarms = { thresholds = { cpu = 1 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_role_of_another_account" {
  command   = plan
  state_key = "refuses_role_of_another_account"

  variables {
    role = { arn = "arn:aws:iam::444455556666:role/a" }
  }

  expect_failures = [aws_bedrockagentcore_harness.this[0]]
}

run "refuses_runtime_role_of_another_account" {
  command   = plan
  state_key = "refuses_runtime_role_of_another_account"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    role          = { arn = "arn:aws:iam::444455556666:role/a" }
  }

  expect_failures = [aws_bedrockagentcore_agent_runtime.this[0]]
}

run "refuses_disabled_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    memory      = {}
  }

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = false, key_state = "Disabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_of_aws" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    memory      = {}
  }

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = true, key_state = "Enabled", key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_asymmetric_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    memory      = {}
  }

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_of_another_account" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    memory      = {}
  }

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_of_another_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    memory      = {}
  }

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "token_limit_set" {
  command   = apply
  state_key = "tokens"

  variables {
    limits = { max_tokens = 5000 }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].max_tokens == 5000
    error_message = "The limit must reach the harness."
  }
}

run "token_limit_cannot_be_removed" {
  command   = plan
  state_key = "tokens"

  variables {
    limits = {}
  }

  expect_failures = [aws_bedrockagentcore_harness.this[0]]
}

run "memory_that_exists_with_search" {
  command   = apply
  state_key = "memory_that_exists_with_search"

  variables {
    memory = { existing = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shared-a1b2c3d4e5", search = { namespace = "/facts/{actorId}/", strategy_id = "facts-a1b2c3d4e5" } } }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config[0].map_block_key == "/facts/{actorId}/" && aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config[0].strategy_id == "facts-a1b2c3d4e5"
    error_message = "The harness must search the strategy that you named."
  }
}

run "memory_off_at_first" {
  command   = apply
  state_key = "memory_switch"

  assert {
    condition     = length(aws_bedrockagentcore_harness.this[0].memory[0].disabled) == 1
    error_message = "Memory is off."
  }
}

run "memory_turned_on" {
  command   = apply
  state_key = "memory_switch"

  variables {
    encryption = "aws_key"
    memory     = { search = "facts", strategies = { facts = { type = "semantic" }, sessions = { type = "summary" } } }
  }

  assert {
    condition     = terraform_data.new_agent.input == "iam" && length(aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config) == 1
    error_message = "Memory must turn on without a new agent."
  }
}

run "refuses_two_strategies_without_search" {
  command   = plan
  state_key = "refuses_two_strategies_without_search"

  variables {
    encryption = "aws_key"
    memory     = { strategies = { a = { type = "semantic" }, b = { type = "summary" } } }
  }

  expect_failures = [var.memory]
}

run "refuses_search_with_unknown_label" {
  command   = plan
  state_key = "refuses_search_with_unknown_label"

  variables {
    encryption = "aws_key"
    memory     = { search = "b", strategies = { a = { type = "semantic" } } }
  }

  expect_failures = [var.memory]
}

run "refuses_search_with_runtime" {
  command   = plan
  state_key = "refuses_search_with_runtime"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    encryption    = "aws_key"
    memory        = { search = "a", strategies = { a = { type = "semantic" } } }
  }

  expect_failures = [var.memory]
}

run "runtime_with_two_strategies" {
  command   = apply
  state_key = "runtime_with_two_strategies"

  variables {
    type          = "runtime"
    system_prompt = null
    runtime       = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/agent:1.0.0" }
    encryption    = "aws_key"
    memory        = { strategies = { a = { type = "semantic" }, b = { type = "summary" } } }
  }

  assert {
    condition     = length(aws_bedrockagentcore_memory_strategy.this) == 2
    error_message = "A runtime searches by itself, so it may have more strategies."
  }
}

run "refuses_existing_search_without_id" {
  command   = plan
  state_key = "refuses_existing_search_without_id"

  variables {
    memory = { existing = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shared-a1b2c3d4e5", search = { namespace = "/strategies/{memoryStrategyId}/", strategy_id = "facts-a1b2c3d4e5" } } }
  }

  expect_failures = [var.memory]
}

run "refuses_unknown_endpoint_for_scores" {
  command   = plan
  state_key = "refuses_unknown_endpoint_for_scores"

  variables {
    evaluation = { online = { endpoint = "live", builtin = ["Builtin.Helpfulness"] } }
  }

  expect_failures = [var.evaluation]
}

run "ten_log_groups" {
  command   = plan
  state_key = "ten_log_groups"

  variables {
    evaluation = { online = { builtin = ["Builtin.Helpfulness"], log_group_names = [for i in range(10) : "/a/${i}"] } }
  }

  assert {
    condition     = length(aws_bedrockagentcore_online_evaluation_config.this[0].data_source_config[0].cloudwatch_logs[0].log_group_names) == 10
    error_message = "AWS takes ten log groups."
  }
}

run "refuses_eleven_log_groups" {
  command   = plan
  state_key = "refuses_eleven_log_groups"

  variables {
    evaluation = { online = { builtin = ["Builtin.Helpfulness"], log_group_names = [for i in range(11) : "/a/${i}"] } }
  }

  expect_failures = [var.evaluation]
}

run "own_gateway_with_knowledge_base" {
  command   = apply
  state_key = "own_gateway_with_knowledge_base"

  variables {
    encryption = "aws_key"
    gateway = {
      targets = {
        handbook = { knowledge_base = { arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/ABCDEFGHIJ", rerank = false } }
        prices   = { knowledge_base = { arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/ABCDEFGHIK" } }
        orders = {
          lambda = {
            arn   = "arn:aws:lambda:us-east-1:111122223333:function:orders"
            tools = { find = { description = "Find an order" } }
          }
        }
      }
      rate_limits = { per-tool = { by = ["tool"], limits = [{ match = { tool = "orders___find" }, requests_per_minute = 10 }] } }
    }
  }

  assert {
    condition     = length(module.gateway) == 1
    error_message = "A knowledge base with and without rerank and a limit for one tool must reach the gateway."
  }
}

run "evaluation_with_model_settings_and_filters" {
  command   = apply
  state_key = "evaluation_filters"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    evaluation = {
      evaluators = {
        exact = { instructions = "Rate {context}", model = { id = "a", max_tokens = 1, temperature = 0, top_p = 1 }, ratings = { a = { definition = "a" }, b = { definition = "b" } } }
        plain = { instructions = "Rate {context}", model = { id = "a" }, ratings = { a = { definition = "a" }, b = { definition = "b" } } }
      }
      online = { filters = [{ key = "environment", text = "prod" }, { key = "turns", operator = "GreaterThan", number = 2 }, { key = "test", operator = "NotEquals", flag = true }] }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_evaluator.this["exact"].evaluator_config[0].llm_as_a_judge[0].model_config[0].bedrock_evaluator_model_config[0].inference_config[0].max_tokens == 1 && aws_bedrockagentcore_evaluator.this["exact"].evaluator_config[0].llm_as_a_judge[0].model_config[0].bedrock_evaluator_model_config[0].inference_config[0].temperature == 0 && aws_bedrockagentcore_evaluator.this["exact"].evaluator_config[0].llm_as_a_judge[0].model_config[0].bedrock_evaluator_model_config[0].inference_config[0].top_p == 1 && length(aws_bedrockagentcore_evaluator.this["plain"].evaluator_config[0].llm_as_a_judge[0].model_config[0].bedrock_evaluator_model_config[0].inference_config) == 0
    error_message = "The settings of the model must reach only their own evaluator."
  }

  assert {
    condition     = [for filter in aws_bedrockagentcore_online_evaluation_config.this[0].rule[0].filter : "${filter.key} ${filter.operator}"] == ["environment Equals", "turns GreaterThan", "test NotEquals"] && aws_bedrockagentcore_online_evaluation_config.this[0].rule[0].filter[0].value[0].string_value == "prod" && aws_bedrockagentcore_online_evaluation_config.this[0].rule[0].filter[1].value[0].double_value == 2 && aws_bedrockagentcore_online_evaluation_config.this[0].rule[0].filter[2].value[0].boolean_value
    error_message = "Each filter must have its operator and its kind of value."
  }
}

run "evaluation_without_filters" {
  command   = apply
  state_key = "evaluation_filters"

  variables {
    evaluation = { online = { builtin = ["Builtin.Helpfulness"], filters = null } }
  }

  assert {
    condition     = length(aws_bedrockagentcore_online_evaluation_config.this[0].rule[0].filter) == 0
    error_message = "Without filters every trace can get a score."
  }
}

run "refuses_evaluator_max_tokens" {
  command   = plan
  state_key = "refuses_evaluator_max_tokens"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    evaluation  = { evaluators = { a = { instructions = "Rate {context}", model = { id = "a", max_tokens = 0 }, ratings = { a = { definition = "a" }, b = { definition = "b" } } } } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_evaluator_temperature" {
  command   = plan
  state_key = "refuses_evaluator_temperature"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    evaluation  = { evaluators = { a = { instructions = "Rate {context}", model = { id = "a", temperature = 1.1 }, ratings = { a = { definition = "a" }, b = { definition = "b" } } } } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_evaluator_top_p" {
  command   = plan
  state_key = "refuses_evaluator_top_p"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    evaluation  = { evaluators = { a = { instructions = "Rate {context}", model = { id = "a", top_p = -0.1 }, ratings = { a = { definition = "a" }, b = { definition = "b" } } } } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_filter_without_value" {
  command   = plan
  state_key = "refuses_filter_without_value"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    evaluation  = { online = { builtin = ["Builtin.Helpfulness"], filters = [{ key = "a" }] } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_filter_with_two_values" {
  command   = plan
  state_key = "refuses_filter_with_two_values"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    evaluation  = { online = { builtin = ["Builtin.Helpfulness"], filters = [{ key = "a", text = "a", number = 1 }] } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_filter_operator_of_another_kind" {
  command   = plan
  state_key = "refuses_filter_operator_of_another_kind"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    evaluation  = { online = { builtin = ["Builtin.Helpfulness"], filters = [{ key = "a", operator = "Contains", number = 1 }] } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_filter_key" {
  command   = plan
  state_key = "refuses_filter_key"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    evaluation  = { online = { builtin = ["Builtin.Helpfulness"], filters = [{ key = "a b", text = "a" }] } }
  }

  expect_failures = [var.evaluation]
}

run "refuses_six_filters" {
  command   = plan
  state_key = "refuses_six_filters"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    evaluation  = { online = { builtin = ["Builtin.Helpfulness"], filters = [{ key = "a0", flag = true }, { key = "a1", flag = true }, { key = "a2", flag = true }, { key = "a3", flag = true }, { key = "a4", flag = true }, { key = "a5", flag = true }] } }
  }

  expect_failures = [var.evaluation]
}
