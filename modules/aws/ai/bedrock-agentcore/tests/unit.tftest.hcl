mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_bedrockagentcore_harness" {
    defaults = {
      harness_id         = "app_dev_agent-abc1234567"
      arn                = "arn:aws:bedrock-agentcore:us-east-1:111122223333:harness/app_dev_agent-abc1234567"
      environment_actual = [{ agentcore_runtime_environment = [{ agent_runtime_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/harness_app_dev_agent-abc1234567" }] }]
      memory_actual      = [{ managed_memory_configuration = [{ arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/app_dev_agent-abc1234567" }] }]
    }
  }

  mock_resource "aws_bedrockagentcore_gateway" {
    defaults = {
      gateway_id  = "app-dev-agent-abc1234567"
      gateway_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/app-dev-agent-abc1234567"
      gateway_url = "https://app-dev-agent-abc1234567.gateway.bedrock-agentcore.us-east-1.amazonaws.com/mcp"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/app-dev-agent"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:app-dev-agent"
    }
  }
}

variables {
  application   = "app"
  environment   = "dev"
  name          = "agent"
  kms_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  system_prompt = "You are a test agent."
  model = {
    id          = "amazon.nova-pro-v1:0"
    invoke_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_bedrockagentcore_harness.this.harness_name == "app_dev_agent" && aws_bedrockagentcore_harness.this.tags["Name"] == "app-dev-agent"
    error_message = "The harness name must use underscores."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this.model[0].bedrock_model_config[0].model_id == "amazon.nova-pro-v1:0" && aws_bedrockagentcore_harness.this.model[0].bedrock_model_config[0].api_format == "converse_stream"
    error_message = "The default provider must be bedrock over converse_stream."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this.model[0].bedrock_model_config[0].additional_params == null
    error_message = "Without a guardrail no parameters may be sent."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this.allowed_tools == tolist(["todo_write"])
    error_message = "The agent must not get shell, file or wildcard tools by default."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this.memory[0].managed_memory_configuration[0].encryption_key_arn == var.kms_key_arn
    error_message = "Managed memory must be encrypted with the caller key."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this.environment[0].agentcore_runtime_environment[0].network_configuration[0].network_mode == "PUBLIC"
    error_message = "The default network mode must be PUBLIC."
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this.tool) == 0 && length(aws_bedrockagentcore_harness.this.authorizer_configuration) == 0 && length(aws_bedrockagentcore_gateway.this) == 0 && length(aws_iam_role.gateway) == 0
    error_message = "No gateway or authorizer may exist by default."
  }

  assert {
    condition     = toset([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Sid]) == toset(["XRayTracing", "LogGroups", "DescribeLogGroups", "LogStreams", "LogResourcePolicy", "PublishMetrics", "WorkloadIdentity", "InvokeModel", "Memory", "PullPublicImage"])
    error_message = "The agent role must hold only the statements this configuration needs."
  }

  assert {
    condition     = one([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Resource if s.Sid == "InvokeModel"]) == ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
    error_message = "The agent may invoke only model.invoke_arns."
  }

  assert {
    condition     = one([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Resource if s.Sid == "Memory"]) == "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/app_dev_agent-*"
    error_message = "Memory access must be limited to the agent memory."
  }

  assert {
    condition     = jsondecode(aws_iam_role.harness.assume_role_policy).Statement[0].Condition.StringEquals["aws:SourceAccount"] == "111122223333"
    error_message = "The trust policy must be limited to the account."
  }
}

run "outputs" {
  command = apply

  assert {
    condition     = output.memory_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/app_dev_agent-abc1234567"
    error_message = "memory_arn must name the managed memory."
  }

  assert {
    condition     = length(jsondecode(output.invoke_policy_json).Statement[0].Resource) == 2
    error_message = "Callers need the harness and its runtime."
  }

  assert {
    condition     = output.gateway_arn == null && output.endpoint == null && output.gateway_role_arn == null && length(output.alarm_arns) == 0
    error_message = "Gateway outputs must be null without a gateway."
  }
}

run "inference_profile_and_guardrail" {
  command = plan

  variables {
    model = {
      id                = "arn:aws:bedrock:us-east-1:111122223333:application-inference-profile/abc123"
      invoke_arns       = ["arn:aws:bedrock:us-east-1:111122223333:application-inference-profile/abc123", "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
      additional_params = "{\"performanceConfig\":{\"latency\":\"optimized\"}}"
    }
    guardrail = {
      arn         = "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc123"
      version     = "3"
      kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this.model[0].bedrock_model_config[0].model_id == "arn:aws:bedrock:us-east-1:111122223333:application-inference-profile/abc123"
    error_message = "A profile ARN must reach the model block."
  }

  assert {
    condition     = jsondecode(aws_bedrockagentcore_harness.this.model[0].bedrock_model_config[0].additional_params).guardrailConfig == { guardrailIdentifier = "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc123", guardrailVersion = "3", trace = "disabled" }
    error_message = "The guardrail must be sent as guardrailConfig."
  }

  assert {
    condition     = jsondecode(aws_bedrockagentcore_harness.this.model[0].bedrock_model_config[0].additional_params).performanceConfig.latency == "optimized"
    error_message = "Caller parameters must be kept next to the guardrail."
  }

  assert {
    condition     = one([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Resource if s.Sid == "ApplyGuardrail"]) == "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc123" && one([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Resource if s.Sid == "DecryptGuardrail"]) == var.guardrail.kms_key_arn
    error_message = "The role must be allowed to use this guardrail and its key only."
  }
}

run "mantle_format" {
  command = plan

  variables {
    model = {
      id          = "amazon.nova-pro-v1:0"
      invoke_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
      api_format  = "responses"
    }
  }

  assert {
    condition     = toset([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Sid]) == toset(["XRayTracing", "LogGroups", "DescribeLogGroups", "LogStreams", "LogResourcePolicy", "PublishMetrics", "WorkloadIdentity", "InvokeModel", "Memory", "PullPublicImage", "MantleInference", "MantleBearerToken"])
    error_message = "The responses format needs the Mantle permissions."
  }
}

run "openai_provider" {
  command = plan

  variables {
    model = {
      provider    = "openai"
      api_key_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/my-key"
      id          = "gpt-5"
      api_format  = "responses"
    }
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this.model[0].bedrock_model_config) == 0 && aws_bedrockagentcore_harness.this.model[0].openai_model_config[0].api_key_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/my-key" && aws_bedrockagentcore_harness.this.model[0].openai_model_config[0].api_format == "responses"
    error_message = "The openai block must be set alone."
  }

  assert {
    condition     = toset([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Sid]) == toset(["XRayTracing", "LogGroups", "DescribeLogGroups", "LogStreams", "LogResourcePolicy", "PublishMetrics", "WorkloadIdentity", "Memory", "PullPublicImage", "ReadApiKey", "ReadApiKeySecret"])
    error_message = "Outside providers need the key permissions and no Bedrock access."
  }

  assert {
    condition     = one([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Resource if s.Sid == "ReadApiKeySecret"]) == ["arn:aws:secretsmanager:us-east-1:111122223333:secret:bedrock-agentcore-identity!default/apikey/my-key-*"]
    error_message = "Only this key may be read."
  }
}

run "gemini_provider" {
  command = plan

  variables {
    model = {
      provider    = "gemini"
      api_key_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/my-key"
      id          = "gemini-3-pro"
      top_k       = 40
    }
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this.model[0].bedrock_model_config) == 0 && aws_bedrockagentcore_harness.this.model[0].gemini_model_config[0].api_key_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/my-key" && aws_bedrockagentcore_harness.this.model[0].gemini_model_config[0].top_k == 40
    error_message = "The gemini block must be set alone."
  }

  assert {
    condition     = toset([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Sid]) == toset(["XRayTracing", "LogGroups", "DescribeLogGroups", "LogStreams", "LogResourcePolicy", "PublishMetrics", "WorkloadIdentity", "Memory", "PullPublicImage", "ReadApiKey", "ReadApiKeySecret"])
    error_message = "Outside providers need the key permissions and no Bedrock access."
  }

  assert {
    condition     = one([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Resource if s.Sid == "ReadApiKeySecret"]) == ["arn:aws:secretsmanager:us-east-1:111122223333:secret:bedrock-agentcore-identity!default/apikey/my-key-*"]
    error_message = "Only this key may be read."
  }
}

run "litellm_provider" {
  command = plan

  variables {
    model = {
      provider    = "litellm"
      api_key_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/my-key"
      id          = "mistral/mistral-large"
      api_base    = "https://llm.example.com"
    }
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this.model[0].bedrock_model_config) == 0 && aws_bedrockagentcore_harness.this.model[0].litellm_model_config[0].api_key_arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/my-key" && aws_bedrockagentcore_harness.this.model[0].litellm_model_config[0].api_base == "https://llm.example.com"
    error_message = "The litellm block must be set alone."
  }

  assert {
    condition     = toset([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Sid]) == toset(["XRayTracing", "LogGroups", "DescribeLogGroups", "LogStreams", "LogResourcePolicy", "PublishMetrics", "WorkloadIdentity", "Memory", "PullPublicImage", "ReadApiKey", "ReadApiKeySecret"])
    error_message = "Outside providers need the key permissions and no Bedrock access."
  }

  assert {
    condition     = one([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Resource if s.Sid == "ReadApiKeySecret"]) == ["arn:aws:secretsmanager:us-east-1:111122223333:secret:bedrock-agentcore-identity!default/apikey/my-key-*"]
    error_message = "Only this key may be read."
  }
}

run "litellm_on_bedrock" {
  command = plan

  variables {
    model = {
      provider    = "litellm"
      id          = "bedrock/amazon.nova-pro-v1:0"
      invoke_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
    }
  }

  assert {
    condition     = toset([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Sid]) == toset(["XRayTracing", "LogGroups", "DescribeLogGroups", "LogStreams", "LogResourcePolicy", "PublishMetrics", "WorkloadIdentity", "InvokeModel", "Memory", "PullPublicImage"])
    error_message = "A bedrock/ model uses the agent role and no key."
  }
}

run "lambda_target" {
  command = apply

  variables {
    gateway = {
      create = true
      lambda_targets = {
        orders = {
          lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders"
          tools      = { get_order = { description = "Get one order.", properties = { id = { description = "Order ID.", required = true } } } }
        }
      }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_gateway.this["this"].authorizer_type == "AWS_IAM" && aws_bedrockagentcore_gateway.this["this"].kms_key_arn == var.kms_key_arn && aws_bedrockagentcore_gateway.this["this"].name == "app-dev-agent"
    error_message = "The gateway must use IAM and the caller key."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.lambda["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].name == "get_order"
    error_message = "The tool schema must reach the target."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this.tool[0].type == "agentcore_gateway" && aws_bedrockagentcore_harness.this.tool[0].config[0].agentcore_gateway[0].outbound_auth[0].aws_iam == true
    error_message = "The harness must sign gateway calls."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this.allowed_tools == tolist(["todo_write", "@gateway"])
    error_message = "Gateway tools must be allowed without opening built-in tools."
  }

  assert {
    condition     = one([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Resource if s.Sid == "InvokeGateway"]) == "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/app-dev-agent-abc1234567"
    error_message = "The agent may call only its gateway."
  }

  assert {
    condition     = toset([for s in jsondecode(aws_iam_role_policy.gateway["this"].policy).Statement : s.Sid]) == toset(["UseKey", "GrantKey", "InvokeTargets"]) && one([for s in jsondecode(aws_iam_role_policy.gateway["this"].policy).Statement : s.Resource if s.Sid == "InvokeTargets"]) == ["arn:aws:lambda:us-east-1:111122223333:function:orders"]
    error_message = "The gateway may invoke only its targets."
  }

  assert {
    condition     = output.endpoint != null && output.gateway_id == "app-dev-agent-abc1234567"
    error_message = "Gateway outputs must be set."
  }
}

run "single_gateway_tool" {
  command = apply

  variables {
    allowed_tools = ["@gateway/orders___get_order"]
    gateway = {
      create = true
      lambda_targets = {
        orders = {
          lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders"
          tools      = { get_order = { description = "Get one order.", properties = { id = { description = "Order ID.", required = true } } } }
        }
      }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this.allowed_tools == tolist(["@gateway/orders___get_order"])
    error_message = "A caller selector must not be widened to every gateway tool."
  }
}

run "managed_knowledge_base" {
  command = apply

  variables {
    gateway = {
      create = true
      knowledge_bases = {
        docs = { arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678", description = "Handbook." }
      }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.knowledge_base["docs"].target_configuration[0].mcp[0].connector[0].source[0].connector_id == "bedrock-knowledge-bases" && aws_bedrockagentcore_gateway_target.knowledge_base["docs"].target_configuration[0].mcp[0].connector[0].enabled == tolist(["Retrieve"]) && jsondecode(aws_bedrockagentcore_gateway_target.knowledge_base["docs"].target_configuration[0].mcp[0].connector[0].configuration[0].parameter_values).knowledgeBaseId == "KB12345678"
    error_message = "The connector must point at the knowledge base."
  }

  assert {
    condition     = toset([for s in jsondecode(aws_iam_role_policy.gateway["this"].policy).Statement : s.Sid]) == toset(["UseKey", "GrantKey", "QueryKnowledgeBases"]) && one([for s in jsondecode(aws_iam_role_policy.gateway["this"].policy).Statement : s.Resource if s.Sid == "QueryKnowledgeBases"]) == ["arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678"]
    error_message = "The gateway may query only its knowledge bases."
  }
}

run "agentic_retrieval" {
  command = apply

  variables {
    gateway = {
      create = true
      knowledge_bases = {
        docs = { arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678", description = "Handbook.", tools = ["Retrieve", "AgenticRetrieveStream"] }
      }
    }
  }

  assert {
    condition     = length(aws_bedrockagentcore_gateway_target.knowledge_base["docs"].target_configuration[0].mcp[0].connector[0].configuration) == 2 && jsondecode(aws_bedrockagentcore_gateway_target.knowledge_base["docs"].target_configuration[0].mcp[0].connector[0].configuration[0].parameter_values).retrievers[0].configuration.knowledgeBase.knowledgeBaseId == "KB12345678"
    error_message = "Agentic retrieval must name the knowledge base."
  }

  assert {
    condition     = toset([for s in jsondecode(aws_iam_role_policy.gateway["this"].policy).Statement : s.Sid]) == toset(["UseKey", "GrantKey", "QueryKnowledgeBases", "AgenticRetrieve"])
    error_message = "Agentic retrieval needs its own permission."
  }
}

run "vpc" {
  command = plan

  variables {
    network = { subnet_ids = ["subnet-0123456789abcdef0"], security_group_ids = ["sg-0123456789abcdef0"] }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this.environment[0].agentcore_runtime_environment[0].network_configuration[0].network_mode == "VPC"
    error_message = "network must turn on VPC mode."
  }

  assert {
    condition     = toset([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Sid]) == toset(["XRayTracing", "LogGroups", "DescribeLogGroups", "LogStreams", "LogResourcePolicy", "PublishMetrics", "WorkloadIdentity", "InvokeModel", "Memory", "PullManagedImage", "PullManagedImageToken"])
    error_message = "VPC mode pulls the image from private ECR."
  }
}

run "memory_disabled" {
  command = apply

  variables {
    memory = { mode = "disabled" }
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this.memory[0].disabled) == 1 && length(aws_bedrockagentcore_harness.this.memory[0].managed_memory_configuration) == 0 && !contains([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Sid], "Memory") && output.memory_arn == null
    error_message = "Disabled memory must be explicit and drop its permission."
  }
}

run "existing_memory" {
  command = plan

  variables {
    memory = { mode = "existing", arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shared-abc1234567" }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this.memory[0].agentcore_memory_configuration[0].arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shared-abc1234567" && one([for s in jsondecode(aws_iam_role_policy.harness.policy).Statement : s.Resource if s.Sid == "Memory"]) == "arn:aws:bedrock-agentcore:us-east-1:111122223333:memory/shared-abc1234567"
    error_message = "An existing memory must be attached and the role limited to it."
  }
}

run "jwt_authorizer" {
  command = plan

  variables {
    jwt_authorizer = { discovery_url = "https://idp.example.com/.well-known/openid-configuration", allowed_clients = ["web"] }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this.authorizer_configuration[0].custom_jwt_authorizer[0].allowed_clients == toset(["web"]) && aws_bedrockagentcore_harness.this.authorizer_configuration[0].custom_jwt_authorizer[0].allowed_audience == null && output.invoke_policy_json == null
    error_message = "OAuth callers must be limited to the listed clients."
  }
}

run "prompt_limits_boundary_tags" {
  command = plan

  variables {
    system_prompt            = "Be brief."
    limits                   = { max_iterations = 5 }
    memory                   = { event_expiry_days = 90 }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    tags                     = { ManagedBy = "x", Team = "x" }
    gateway = {
      create = true
      lambda_targets = {
        orders = {
          lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders"
          tools      = { get_order = { description = "Get one order.", properties = { id = { description = "Order ID.", required = true } } } }
        }
      }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this.system_prompt[0].text == "Be brief." && aws_bedrockagentcore_harness.this.max_iterations == 5 && aws_bedrockagentcore_harness.this.memory[0].managed_memory_configuration[0].event_expiry_duration == 90
    error_message = "Prompt, limits and memory expiry must reach the harness."
  }

  assert {
    condition     = aws_iam_role.harness.permissions_boundary == "arn:aws:iam::111122223333:policy/boundary" && aws_iam_role.gateway["this"].permissions_boundary == "arn:aws:iam::111122223333:policy/boundary"
    error_message = "Both roles must carry the boundary."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this.tags["ManagedBy"] == "Terraform" && aws_bedrockagentcore_harness.this.tags["Team"] == "x"
    error_message = "Mandatory tags must win."
  }
}

run "long_name_is_truncated" {
  command = plan

  variables {
    name = "a-very-long-component-name-for-the-agent"
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this.harness_name) <= 40 && can(regex("^[a-z][a-z0-9_]+$", aws_bedrockagentcore_harness.this.harness_name)) && length(aws_iam_role.harness.name) <= 64
    error_message = "Long names must fit the 40-character limit."
  }
}

run "alarms" {
  command = apply

  variables {
    gateway = {
      create = true
      lambda_targets = {
        orders = {
          lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders"
          tools      = { get_order = { description = "Get one order.", properties = { id = { description = "Order ID.", required = true } } } }
        }
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts"
      disabled      = ["throttles"]
      thresholds    = { latency = 3000 }
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["system_errors", "latency"]) && local.alarms["system_errors"].dimensions == { Resource = "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/app-dev-agent-abc1234567" }
    error_message = "Alarms must follow disabled and thresholds and watch the gateway."
  }
}

run "alarms_without_topic_warn" {
  command = plan

  variables {
    gateway = {
      create = true
      lambda_targets = {
        orders = {
          lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders"
          tools      = { get_order = { description = "Get one order.", properties = { id = { description = "Order ID.", required = true } } } }
        }
      }
    }
    alarms = { create = true }
  }

  expect_failures = [check.alarm_actions]
}

run "rejects_application" {
  command = plan

  variables {
    application = "App"
  }

  expect_failures = [var.application]
}

run "rejects_environment" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "rejects_name" {
  command = plan

  variables {
    name = "my_agent"
  }

  expect_failures = [var.name]
}

run "rejects_reserved_tag" {
  command = plan

  variables {
    tags = { "aws:x" = "y" }
  }

  expect_failures = [var.tags]
}

run "rejects_alias_kms_key" {
  command = plan

  variables {
    kms_key_arn = "alias/agent"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_permissions_boundary" {
  command = plan

  variables {
    permissions_boundary_arn = "boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "rejects_provider" {
  command = plan

  variables {
    model = {
      provider = "anthropic"
      id       = "x"
    }
  }

  expect_failures = [var.model]
}

run "rejects_empty_model_id" {
  command = plan

  variables {
    model = {
      id          = " "
      invoke_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
    }
  }

  expect_failures = [var.model]
}

run "rejects_bedrock_without_invoke_arns" {
  command = plan

  variables {
    model = {
      id = "amazon.nova-pro-v1:0"
    }
  }

  expect_failures = [var.model]
}

run "rejects_invoke_arns_on_openai" {
  command = plan

  variables {
    model = {
      provider    = "openai"
      id          = "gpt-5"
      api_key_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/my-key"
      invoke_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
    }
  }

  expect_failures = [var.model]
}

run "rejects_wildcard_invoke_arn" {
  command = plan

  variables {
    model = {
      id          = "x"
      invoke_arns = ["arn:aws:bedrock:*::foundation-model/*"]
    }
  }

  expect_failures = [var.model]
}

run "rejects_openai_without_key" {
  command = plan

  variables {
    model = {
      provider = "openai"
      id       = "gpt-5"
    }
  }

  expect_failures = [var.model]
}

run "rejects_bedrock_with_key" {
  command = plan

  variables {
    model = {
      id          = "amazon.nova-pro-v1:0"
      invoke_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
      api_key_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/my-key"
    }
  }

  expect_failures = [var.model]
}

run "rejects_raw_api_key" {
  command = plan

  variables {
    model = {
      provider    = "openai"
      id          = "gpt-5"
      api_key_arn = "not-an-arn"
    }
  }

  expect_failures = [var.model]
}

run "rejects_api_format" {
  command = plan

  variables {
    model = {
      provider    = "openai"
      id          = "gpt-5"
      api_key_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/my-key"
      api_format  = "converse_stream"
    }
  }

  expect_failures = [var.model]
}

run "rejects_api_base_on_bedrock" {
  command = plan

  variables {
    model = {
      id          = "amazon.nova-pro-v1:0"
      invoke_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
      api_base    = "https://llm.example.com"
    }
  }

  expect_failures = [var.model]
}

run "rejects_http_api_base" {
  command = plan

  variables {
    model = {
      provider = "litellm"
      id       = "mistral/x"
      api_base = "http://llm.example.com"
    }
  }

  expect_failures = [var.model]
}

run "rejects_top_k_on_bedrock" {
  command = plan

  variables {
    model = {
      id          = "amazon.nova-pro-v1:0"
      invoke_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
      top_k       = 5
    }
  }

  expect_failures = [var.model]
}

run "rejects_temperature" {
  command = plan

  variables {
    model = {
      id          = "amazon.nova-pro-v1:0"
      invoke_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
      temperature = 3
    }
  }

  expect_failures = [var.model]
}

run "rejects_additional_params_not_object" {
  command = plan

  variables {
    model = {
      id                = "amazon.nova-pro-v1:0"
      invoke_arns       = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
      additional_params = "[1]"
    }
  }

  expect_failures = [var.model]
}

run "rejects_guardrail_in_additional_params" {
  command = plan

  variables {
    model = {
      id                = "amazon.nova-pro-v1:0"
      invoke_arns       = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
      additional_params = "{\"guardrailConfig\":{}}"
    }
  }

  expect_failures = [var.model]
}

run "rejects_guardrail_on_openai" {
  command = plan

  variables {
    model = {
      provider    = "openai"
      id          = "gpt-5"
      api_key_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/my-key"
    }
    guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc123", version = "1" }
  }

  expect_failures = [var.guardrail]
}

run "rejects_guardrail_on_responses" {
  command = plan

  variables {
    model = {
      id          = "amazon.nova-pro-v1:0"
      invoke_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"]
      api_format  = "responses"
    }
    guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc123", version = "1" }
  }

  expect_failures = [var.guardrail]
}

run "rejects_guardrail_id" {
  command = plan

  variables {
    guardrail = { arn = "abc123", version = "1" }
  }

  expect_failures = [var.guardrail]
}

run "rejects_guardrail_version" {
  command = plan

  variables {
    guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc123", version = "latest" }
  }

  expect_failures = [var.guardrail]
}

run "rejects_guardrail_null_version" {
  command = plan

  variables {
    guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc123", version = null }
  }

  expect_failures = [var.guardrail]
}

run "rejects_guardrail_key" {
  command = plan

  variables {
    guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc123", version = "1", kms_key_arn = "alias/x" }
  }

  expect_failures = [var.guardrail]
}

run "rejects_guardrail_trace" {
  command = plan

  variables {
    guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/abc123", version = "1", trace = "on" }
  }

  expect_failures = [var.guardrail]
}

run "rejects_guardrail_in_other_region" {
  command = plan

  variables {
    guardrail = { arn = "arn:aws:bedrock:eu-west-1:111122223333:guardrail/abc123", version = "1" }
  }

  expect_failures = [aws_bedrockagentcore_harness.this]
}

run "rejects_api_key_in_other_account" {
  command = plan

  variables {
    model = {
      provider    = "openai"
      id          = "gpt-5"
      api_key_arn = "arn:aws:bedrock-agentcore:us-east-1:444455556666:token-vault/default/apikeycredentialprovider/my-key"
    }
  }

  expect_failures = [aws_bedrockagentcore_harness.this]
}

run "rejects_empty_system_prompt" {
  command = plan

  variables {
    system_prompt = " "
  }

  expect_failures = [var.system_prompt]
}

run "rejects_empty_allowed_tools" {
  command = plan

  variables {
    allowed_tools = []
  }

  expect_failures = [var.allowed_tools]
}

run "rejects_gateway_tool_without_gateway" {
  command = plan

  variables {
    allowed_tools = ["@gateway"]
  }

  expect_failures = [var.allowed_tools]
}

run "rejects_limits" {
  command = plan

  variables {
    limits = { max_iterations = 0 }
  }

  expect_failures = [var.limits]
}

run "rejects_memory_mode" {
  command = plan

  variables {
    memory = { mode = "off" }
  }

  expect_failures = [var.memory]
}

run "rejects_existing_memory_without_arn" {
  command = plan

  variables {
    memory = { mode = "existing" }
  }

  expect_failures = [var.memory]
}

run "rejects_memory_arn" {
  command = plan

  variables {
    memory = { mode = "existing", arn = "shared" }
  }

  expect_failures = [var.memory]
}

run "rejects_memory_expiry" {
  command = plan

  variables {
    memory = { event_expiry_days = 1 }
  }

  expect_failures = [var.memory]
}

run "rejects_subnet_id" {
  command = plan

  variables {
    network = { subnet_ids = ["x"], security_group_ids = ["sg-0123456789abcdef0"] }
  }

  expect_failures = [var.network]
}

run "rejects_no_security_group" {
  command = plan

  variables {
    network = { subnet_ids = ["subnet-0123456789abcdef0"], security_group_ids = [] }
  }

  expect_failures = [var.network]
}

run "rejects_discovery_url" {
  command = plan

  variables {
    jwt_authorizer = { discovery_url = "https://idp.example.com", allowed_clients = ["web"] }
  }

  expect_failures = [var.jwt_authorizer]
}

run "rejects_open_jwt_authorizer" {
  command = plan

  variables {
    jwt_authorizer = { discovery_url = "https://idp.example.com/.well-known/openid-configuration" }
  }

  expect_failures = [var.jwt_authorizer]
}

run "rejects_gateway_without_target" {
  command = plan

  variables {
    gateway = { create = true }
  }

  expect_failures = [var.gateway]
}

run "rejects_target_without_gateway" {
  command = plan

  variables {
    gateway = {
      lambda_targets = {
        orders = {
          lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders"
          tools      = { get_order = { description = "Get one order.", properties = { id = { description = "Order ID.", required = true } } } }
        }
      }
    }
  }

  expect_failures = [var.gateway]
}

run "rejects_target_name" {
  command = plan

  variables {
    gateway = {
      create = true
      lambda_targets = {
        "My_Orders" = {
          lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders"
          tools      = { get_order = { description = "Get one order.", properties = { id = { description = "Order ID.", required = true } } } }
        }
      }
    }
  }

  expect_failures = [var.gateway]
}

run "rejects_duplicate_target_name" {
  command = plan

  variables {
    gateway = {
      create = true
      lambda_targets = {
        orders = {
          lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders"
          tools      = { get_order = { description = "Get one order.", properties = { id = { description = "Order ID.", required = true } } } }
        }
      }
      knowledge_bases = { orders = { arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678", description = "Handbook." } }
    }
  }

  expect_failures = [var.gateway]
}

run "rejects_empty_target_description" {
  command = plan

  variables {
    gateway = {
      create = true
      knowledge_bases = {
        docs = { arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678", description = "" }
      }
    }
  }

  expect_failures = [var.gateway]
}

run "rejects_lambda_arn" {
  command = plan

  variables {
    gateway = {
      create = true
      lambda_targets = {
        orders = {
          lambda_arn = "orders"
          tools      = { get_order = { description = "Get one order.", properties = { id = { description = "Order ID.", required = true } } } }
        }
      }
    }
  }

  expect_failures = [var.gateway]
}

run "rejects_target_without_tools" {
  command = plan

  variables {
    gateway = {
      create = true
      lambda_targets = {
        orders = {
          lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders"
          tools      = {}
        }
      }
    }
  }

  expect_failures = [var.gateway]
}

run "rejects_property_type" {
  command = plan

  variables {
    gateway = {
      create = true
      lambda_targets = {
        orders = {
          lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders"
          tools      = { get_order = { description = "Get one order.", properties = { id = { description = "Order ID.", type = "object" } } } }
        }
      }
    }
  }

  expect_failures = [var.gateway]
}

run "rejects_knowledge_base_arn" {
  command = plan

  variables {
    gateway = {
      create = true
      knowledge_bases = {
        docs = { arn = "KB12345678", description = "Handbook." }
      }
    }
  }

  expect_failures = [var.gateway]
}

run "rejects_knowledge_base_tool" {
  command = plan

  variables {
    gateway = {
      create = true
      knowledge_bases = {
        docs = { arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678", description = "Handbook.", tools = ["Search"] }
      }
    }
  }

  expect_failures = [var.gateway]
}

run "rejects_alarms_without_gateway" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts"
    }
  }

  expect_failures = [var.alarms]
}

run "rejects_unknown_alarm" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = 1 } }
  }

  expect_failures = [var.alarms]
}

run "rejects_negative_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { latency = -1 } }
  }

  expect_failures = [var.alarms]
}

run "rejects_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "rejects_disabled_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = false
      key_state      = "Disabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "rejects_aws_managed_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "rejects_asymmetric_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "rejects_signing_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "rejects_foreign_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "444455556666"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "rejects_key_in_other_region" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}
