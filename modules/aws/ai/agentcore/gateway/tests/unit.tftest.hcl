variables {
  application = "shop"
  environment = "prod"
  name        = "tools"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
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
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_bedrockagentcore_gateway" {
    defaults = {
      gateway_id  = "shop-prod-tools-a1b2c3d4e5"
      gateway_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/shop-prod-tools-a1b2c3d4e5"
      gateway_url = "https://shop-prod-tools-a1b2c3d4e5.gateway.bedrock-agentcore.us-east-1.amazonaws.com/mcp"
    }
  }

  mock_resource "aws_bedrockagentcore_gateway_target" {
    defaults = { target_id = "TARGET1234" }
  }

  mock_resource "aws_bedrockagentcore_api_key_credential_provider" {
    defaults = { credential_provider_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/mocked" }
  }

  mock_resource "aws_bedrockagentcore_oauth2_credential_provider" {
    defaults = { credential_provider_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/oauth2credentialprovider/mocked" }
  }

  mock_resource "aws_bedrockagentcore_policy_engine" {
    defaults = {
      policy_engine_id  = "shop_prod_tools_mocked-a1b2c3d4e5"
      policy_engine_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:policy-engine/shop_prod_tools_mocked-a1b2c3d4e5"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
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
  alias = "china"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:role/mocked" }
  }
}

mock_provider "aws" {
  alias = "europe"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-central-1" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }
}

mock_provider "time" {}

run "defaults" {
  command = apply

  assert {
    condition     = aws_bedrockagentcore_gateway.this.name == "shop-prod-tools" && aws_bedrockagentcore_gateway.this.authorizer_type == "AWS_IAM" && aws_bedrockagentcore_gateway.this.protocol_type == "MCP" && aws_bedrockagentcore_gateway.this.kms_key_arn == var.kms_key_arn
    error_message = "An MCP gateway with the base name, login with AWS roles and your key."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway.this.exception_level == null && aws_bedrockagentcore_gateway.this.description == null && length(aws_bedrockagentcore_gateway.this.authorizer_configuration) == 0 && length(aws_bedrockagentcore_gateway.this.interceptor_configuration) == 0 && length(aws_bedrockagentcore_gateway.this.policy_engine_configuration) == 0
    error_message = "No error details, interceptors or policy engine by default."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway.this.protocol_configuration[0].mcp[0].search_type == null && aws_bedrockagentcore_gateway.this.protocol_configuration[0].mcp[0].supported_versions == toset(["2025-03-26", "2025-06-18", "2025-11-25"]) && length(aws_bedrockagentcore_gateway.this.protocol_configuration[0].mcp[0].session_configuration) == 0 && length(aws_bedrockagentcore_gateway.this.protocol_configuration[0].mcp[0].streaming_configuration) == 0
    error_message = "The paid tool search, sessions and streaming are off, and the versions are sent to AWS."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway.this.tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-tools", ManagedBy = "Terraform" })
    error_message = "The gateway must have the governance tags."
  }

  assert {
    condition     = length(aws_bedrockagentcore_gateway_target.this) + length(aws_bedrockagentcore_api_key_credential_provider.this) + length(aws_bedrockagentcore_oauth2_credential_provider.this) + length(aws_bedrockagentcore_policy_engine.this) + length(aws_bedrockagentcore_policy.permit) + length(aws_bedrockagentcore_policy.forbid) + length(aws_bedrockagentcore_gateway_rule.this) + length(aws_cloudcontrolapi_resource.rate_limit) + length(aws_bedrockagentcore_resource_policy.this) + length(module.log_group) + length(module.log_export) == 0
    error_message = "Nothing optional exists by default, and no other account may call the gateway."
  }

  assert {
    condition     = module.role[0].name == "shop-prod-tools-agentcore-gateway-targets-us-east-1" && aws_bedrockagentcore_gateway.this.role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The gateway must use the role of the module."
  }

  assert {
    condition = jsonencode(local.role_statements) == jsonencode([
      { Sid = "ReadPolicyEngine", Effect = "Allow", Action = ["bedrock-agentcore:GetPolicyEngine"], Resource = ["arn:aws:bedrock-agentcore:us-east-1:111122223333:policy-engine/shop_prod_tools_*"] },
      { Sid = "CheckPolicies", Effect = "Allow", Action = ["bedrock-agentcore:AuthorizeAction", "bedrock-agentcore:PartiallyAuthorizeActions"], Resource = ["arn:aws:bedrock-agentcore:us-east-1:111122223333:policy-engine/shop_prod_tools_*", "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/shop-prod-tools-*"] },
      { Sid = "DescribeKey", Effect = "Allow", Action = ["kms:DescribeKey"], Resource = [var.kms_key_arn], Condition = { StringEquals = { "kms:ViaService" = "bedrock-agentcore.us-east-1.amazonaws.com" } } },
      { Sid = "UseKey", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = [var.kms_key_arn], Condition = { StringEquals = { "kms:EncryptionContext:accountId" = "111122223333" }, StringLike = { "kms:EncryptionContext:gatewayId" = "shop-prod-tools-*" } } },
      { Sid = "UseKeyForTargets", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = [var.kms_key_arn], Condition = { StringLike = { "kms:EncryptionContext:aws:bedrock-agentcore-gateway:arn" = "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/shop-prod-tools-*" } } },
      { Sid = "UsePolicyKey", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = [var.kms_key_arn], Condition = { StringLike = { "kms:EncryptionContext:aws:bedrock-agentcore-policy:policy-engine-arn" = "arn:aws:bedrock-agentcore:us-east-1:111122223333:policy-engine/shop_prod_tools_*" } } },
      {
        Sid      = "GrantKey"
        Effect   = "Allow"
        Action   = ["kms:CreateGrant"]
        Resource = [var.kms_key_arn]
        Condition = {
          StringEquals                = { "kms:ViaService" = "bedrock-agentcore.us-east-1.amazonaws.com", "kms:GrantConstraintType" = "EncryptionContextSubset" }
          StringLike                  = { "kms:EncryptionContext:aws:bedrock-agentcore-gateway:arn" = "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/shop-prod-tools-*" }
          "ForAllValues:StringEquals" = { "kms:GrantOperations" = ["Decrypt", "GenerateDataKey"] }
        }
      },
    ])
    error_message = "Without targets the role may only use the key and its own policy engine."
  }

  assert {
    condition     = time_sleep.role_rights[0].create_duration == "30s" && time_sleep.role_rights[0].triggers["role"] == module.role[0].unique_id
    error_message = "The gateway waits 30 seconds for the rights of a new role."
  }

  assert {
    condition     = output.id == "shop-prod-tools-a1b2c3d4e5" && output.arn == "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/shop-prod-tools-a1b2c3d4e5" && startswith(output.url, "https://shop-prod-tools-a1b2c3d4e5.gateway.") && output.role_arn == "arn:aws:iam::111122223333:role/mocked" && output.policy_engine_arn == null && length(output.target_ids) + length(output.api_key_provider_arns) + length(output.oauth_provider_arns) + length(output.alarm_arns) == 0
    error_message = "The outputs must name the gateway, and the optional ones are empty."
  }

  assert {
    condition     = jsondecode(output.invoke_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "CallGateway", Effect = "Allow", Action = ["bedrock-agentcore:InvokeGateway"], Resource = ["arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/shop-prod-tools-a1b2c3d4e5"] }] }
    error_message = "The policy for callers must name this gateway only."
  }
}

run "nulls" {
  command = plan

  variables {
    gateway_name             = null
    tags                     = null
    description              = null
    protocol                 = null
    mcp                      = { instructions = null, tool_search = null, versions = null, streaming = null, session_timeout_seconds = null }
    error_details            = null
    authorizer               = null
    jwt                      = null
    targets                  = null
    api_keys                 = null
    oauth_clients            = null
    policies                 = null
    policy_mode              = null
    policy_checks            = null
    rules                    = null
    rate_limits              = null
    interceptors             = { request = null, response = null }
    shared_with              = null
    encryption               = null
    role                     = null
    managed_policy_arns      = null
    permissions_boundary_arn = null
    logs                     = { create = null, retention_in_days = null }
    traces                   = null
    alarms                   = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = aws_bedrockagentcore_gateway.this.name == "shop-prod-tools" && length(aws_bedrockagentcore_gateway.this.protocol_configuration[0].mcp[0].supported_versions) == 3 && length(aws_bedrockagentcore_gateway_target.this) == 0 && length(module.log_group) == 0 && length(local.alarms) == 0
    error_message = "Null must mean the default."
  }
}

run "gateway_settings" {
  command = apply

  variables {
    gateway_name  = "tools"
    description   = "Tools for the shop agents"
    tags          = { Team = "ai", Name = "ignored" }
    error_details = true
    mcp           = { instructions = "Use orders first.", tool_search = true, versions = ["2025-11-25"], streaming = true, session_timeout_seconds = 900 }
    encryption    = "aws_key"
    kms_key_arn   = null

    interceptors = {
      request  = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:check", pass_headers = true }
      response = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:clean:live" }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_gateway.this.name == "tools" && aws_bedrockagentcore_gateway.this.description == "Tools for the shop agents" && aws_bedrockagentcore_gateway.this.exception_level == "DEBUG" && aws_bedrockagentcore_gateway.this.kms_key_arn == null && aws_bedrockagentcore_gateway.this.tags["Name"] == "tools" && aws_bedrockagentcore_gateway.this.tags["Team"] == "ai"
    error_message = "Own name, description, error details, the key of AWS and tags must reach the gateway."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway.this.protocol_configuration[0].mcp[0].instructions == "Use orders first." && aws_bedrockagentcore_gateway.this.protocol_configuration[0].mcp[0].search_type == "SEMANTIC" && aws_bedrockagentcore_gateway.this.protocol_configuration[0].mcp[0].supported_versions == toset(["2025-11-25"]) && aws_bedrockagentcore_gateway.this.protocol_configuration[0].mcp[0].streaming_configuration[0].enable_response_streaming && aws_bedrockagentcore_gateway.this.protocol_configuration[0].mcp[0].session_configuration[0].session_timeout_in_seconds == 900
    error_message = "Every MCP setting must reach the gateway."
  }

  assert {
    condition     = [for part in aws_bedrockagentcore_gateway.this.interceptor_configuration : [one(part.interception_points), part.interceptor[0].lambda[0].arn, part.input_configuration[0].pass_request_headers]] == [["REQUEST", "arn:aws:lambda:us-east-1:111122223333:function:check", true], ["RESPONSE", "arn:aws:lambda:us-east-1:111122223333:function:clean:live", false]]
    error_message = "Both interceptors must be there, and only the first one sees the headers."
  }

  assert {
    condition     = [for statement in local.role_statements : statement.Sid] == ["ReadPolicyEngine", "CheckPolicies", "CallFunctions"] && one([for statement in local.role_statements : join(" ", statement.Resource) if statement.Sid == "CallFunctions"]) == "arn:aws:lambda:us-east-1:111122223333:function:check arn:aws:lambda:us-east-1:111122223333:function:clean:live"
    error_message = "The role may call the two functions, and needs no key."
  }
}

run "every_kind_of_target" {
  command   = apply
  state_key = "on_off"

  variables {
    api_keys = {
      shop = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/api-AbCdEf", json_key = "key", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
      idle = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/idle-AbCdEf" }
    }

    oauth_clients = {
      crm = { client_id = "gateway", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/crm-AbCdEf", client_authentication = "CLIENT_SECRET_POST", discovery_url = "https://login.example.com/.well-known/openid-configuration" }
      code = {
        client_id  = "gateway"
        secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/code-AbCdEf"
        json_key   = "value"
        endpoints  = { issuer = "https://code.example.com", authorization = "https://code.example.com/authorize", token = "https://code.example.com/token" }
      }
    }

    targets = {
      orders = {
        description = "Orders of the shop"
        lambda      = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", tools = { get_order = { description = "Get one order" } } }
      }
      invoices = {
        lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:invoices:live", s3 = { uri = "s3://schemas-bucket/tools/invoices.json", bucket_owner = "111122223333", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
      }
      shop-api = {
        openapi = { schema = "{\"openapi\":\"3.0.3\"}" }
        login   = { type = "api_key", label = "shop" }
        forward = { request_headers = ["x-tenant"], response_headers = ["x-limit"], query_parameters = ["lang"] }
      }
      parts-api = {
        openapi         = { s3 = { uri = "s3://schemas-bucket/parts.json" } }
        login           = { type = "api_key", label = "shop", query = "key" }
        private_network = { vpc_id = "vpc-0a1b2c3d4e5f60001", subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], routing_domain = "internal.example.com" }
      }
      tables = {
        smithy = { schema = "{\"smithy\":\"2.0\"}", actions = ["dynamodb:GetItem"], resources = ["arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders"] }
      }
      stock = {
        api_gateway = { rest_api_id = "a1b2c3d4e5", stage = "prod", methods = { "/items/{id}/parts" = ["GET"], "/items/*" = ["GET", "POST"] }, tool_names = { get_parts = { path = "/items/{id}/parts", method = "GET", description = "Parts of an item" } } }
      }
      crm = {
        mcp_server = { url = "https://crm.example.com/mcp", live_list = true }
        login      = { type = "oauth", label = "crm", scopes = ["read"], parameters = { audience = "crm" } }
      }
      code = {
        mcp_server      = { url = "https://code.example.com/mcp", tool_schema = "{\"tools\":[]}" }
        login           = { type = "oauth", label = "code", grant = "authorization_code", return_url = "https://app.example.com/done" }
        private_network = { resource_configuration_arn = "arn:aws:vpc-lattice:us-east-1:111122223333:resourceconfiguration/rcfg-0a1b2c3d4e5f60001" }
      }
      agent = {
        mcp_server = { url = "https://bedrock-agentcore.us-east-1.amazonaws.com/runtimes/agent/invocations?qualifier=DEFAULT" }
        login      = { service = "bedrock-agentcore", region = "us-east-1", resource_arns = ["arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/agent-AbCdEfGhIj", "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/other-a1b2c3d4e5", "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/*", "arn:aws:lambda:us-east-1:111122223333:function:mcp"] }
      }
      open = {
        mcp_server = { url = "https://open.example.com/mcp", s3 = { uri = "s3://schemas-bucket/open.json" } }
        login      = { type = "none" }
      }
      docs = {
        knowledge_base = { arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/ABCDEFGHIJ", description = "Handbook", results = 5, user_context = true, rerank = false, agentic = { max_steps = 4, answer = false } }
      }
      faq   = { knowledge_base = { arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KLMNOPQRST" } }
      rules = { knowledge_base = { arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KLMNOPQRST", rerank = false, agentic = {} } }
      steps = { knowledge_base = { arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KLMNOPQRST", agentic = {} } }
      web   = { web_search = { include_domains = ["example.org", "example.com"], exclude_domains = ["example.net"] } }
      all   = { web_search = {} }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.this["orders"].description == "Orders of the shop" && aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].lambda_arn == "arn:aws:lambda:us-east-1:111122223333:function:orders" && aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].name == "get_order" && aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].type == "object" && length(aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].output_schema) == 0 && length(aws_bedrockagentcore_gateway_target.this["orders"].credential_provider_configuration[0].gateway_iam_role) == 1
    error_message = "The function is called with the role of the gateway and has one tool without arguments."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.this["invoices"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].s3[0].uri == "s3://schemas-bucket/tools/invoices.json" && aws_bedrockagentcore_gateway_target.this["invoices"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].s3[0].bucket_owner_account_id == "111122223333"
    error_message = "The tool list can come from S3."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.this["shop-api"].target_configuration[0].mcp[0].open_api_schema[0].inline_payload[0].payload == "{\"openapi\":\"3.0.3\"}" && aws_bedrockagentcore_gateway_target.this["shop-api"].credential_provider_configuration[0].api_key[0].credential_location == "HEADER" && aws_bedrockagentcore_gateway_target.this["shop-api"].credential_provider_configuration[0].api_key[0].credential_parameter_name == "Authorization" && aws_bedrockagentcore_gateway_target.this["shop-api"].credential_provider_configuration[0].api_key[0].credential_prefix == "Bearer" && aws_bedrockagentcore_gateway_target.this["shop-api"].metadata_configuration[0].allowed_request_headers == toset(["x-tenant"]) && aws_bedrockagentcore_gateway_target.this["shop-api"].metadata_configuration[0].allowed_response_headers == toset(["x-limit"]) && aws_bedrockagentcore_gateway_target.this["shop-api"].metadata_configuration[0].allowed_query_parameters == toset(["lang"])
    error_message = "The key goes into the header Authorization as Bearer, and the headers are passed on."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.this["parts-api"].target_configuration[0].mcp[0].open_api_schema[0].s3[0].uri == "s3://schemas-bucket/parts.json" && aws_bedrockagentcore_gateway_target.this["parts-api"].credential_provider_configuration[0].api_key[0].credential_location == "QUERY_PARAMETER" && aws_bedrockagentcore_gateway_target.this["parts-api"].credential_provider_configuration[0].api_key[0].credential_parameter_name == "key" && aws_bedrockagentcore_gateway_target.this["parts-api"].credential_provider_configuration[0].api_key[0].credential_prefix == null && aws_bedrockagentcore_gateway_target.this["parts-api"].private_endpoint[0].managed_vpc_resource[0].vpc_identifier == "vpc-0a1b2c3d4e5f60001" && aws_bedrockagentcore_gateway_target.this["parts-api"].private_endpoint[0].managed_vpc_resource[0].routing_domain == "internal.example.com" && aws_bedrockagentcore_gateway_target.this["parts-api"].private_endpoint[0].managed_vpc_resource[0].endpoint_ip_address_type == "IPV4" && aws_bedrockagentcore_gateway_target.this["parts-api"].private_endpoint[0].managed_vpc_resource[0].security_group_ids == toset(["sg-0a1b2c3d4e5f60001"])
    error_message = "A private API takes the key as a query parameter without a prefix."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.this["tables"].target_configuration[0].mcp[0].smithy_model[0].inline_payload[0].payload == "{\"smithy\":\"2.0\"}" && aws_bedrockagentcore_gateway_target.this["stock"].target_configuration[0].mcp[0].api_gateway[0].rest_api_id == "a1b2c3d4e5" && aws_bedrockagentcore_gateway_target.this["stock"].target_configuration[0].mcp[0].api_gateway[0].stage == "prod" && { for filter in aws_bedrockagentcore_gateway_target.this["stock"].target_configuration[0].mcp[0].api_gateway[0].api_gateway_tool_configuration[0].tool_filter : filter.filter_path => join(" ", sort(filter.methods)) } == { "/items/{id}/parts" = "GET", "/items/*" = "GET POST" } && one(aws_bedrockagentcore_gateway_target.this["stock"].target_configuration[0].mcp[0].api_gateway[0].api_gateway_tool_configuration[0].tool_override).name == "get_parts"
    error_message = "The Smithy model and the API of API Gateway must reach their targets."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.this["crm"].target_configuration[0].mcp[0].mcp_server[0].endpoint == "https://crm.example.com/mcp" && aws_bedrockagentcore_gateway_target.this["crm"].target_configuration[0].mcp[0].mcp_server[0].listing_mode == "DYNAMIC" && aws_bedrockagentcore_gateway_target.this["crm"].credential_provider_configuration[0].oauth[0].grant_type == "CLIENT_CREDENTIALS" && aws_bedrockagentcore_gateway_target.this["crm"].credential_provider_configuration[0].oauth[0].scopes == toset(["read"]) && aws_bedrockagentcore_gateway_target.this["crm"].credential_provider_configuration[0].oauth[0].custom_parameters["audience"] == "crm" && aws_bedrockagentcore_gateway_target.this["code"].credential_provider_configuration[0].oauth[0].grant_type == "AUTHORIZATION_CODE" && aws_bedrockagentcore_gateway_target.this["code"].credential_provider_configuration[0].oauth[0].default_return_url == "https://app.example.com/done" && aws_bedrockagentcore_gateway_target.this["code"].target_configuration[0].mcp[0].mcp_server[0].mcp_tool_schema[0].inline_payload[0].payload == "{\"tools\":[]}" && aws_bedrockagentcore_gateway_target.this["code"].private_endpoint[0].self_managed_lattice_resource[0].resource_configuration_identifier == "arn:aws:vpc-lattice:us-east-1:111122223333:resourceconfiguration/rcfg-0a1b2c3d4e5f60001"
    error_message = "MCP servers must get their login, tool list and private way."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.this["agent"].credential_provider_configuration[0].gateway_iam_role[0].service == "bedrock-agentcore" && aws_bedrockagentcore_gateway_target.this["agent"].credential_provider_configuration[0].gateway_iam_role[0].region == "us-east-1" && aws_bedrockagentcore_gateway_target.this["agent"].target_configuration[0].mcp[0].mcp_server[0].listing_mode == "DEFAULT" && length(aws_bedrockagentcore_gateway_target.this["open"].credential_provider_configuration) == 0 && aws_bedrockagentcore_gateway_target.this["open"].target_configuration[0].mcp[0].mcp_server[0].mcp_tool_schema[0].s3[0].uri == "s3://schemas-bucket/open.json"
    error_message = "An agent as a tool is called with a signature, and login none sends no login."
  }

  assert {
    condition = aws_bedrockagentcore_gateway_target.this["docs"].target_configuration[0].mcp[0].connector[0].enabled == tolist(["Retrieve", "AgenticRetrieveStream"]) && [for part in aws_bedrockagentcore_gateway_target.this["docs"].target_configuration[0].mcp[0].connector[0].configuration : jsondecode(part.parameter_values)] == [
      { knowledgeBaseId = "ABCDEFGHIJ", retrievalConfiguration = { managedSearchConfiguration = { numberOfResults = 5, rerankingModelType = "NONE" } } },
      { retrievers = [{ configuration = { knowledgeBase = { knowledgeBaseId = "ABCDEFGHIJ" } }, description = "Handbook" }], generateResponse = false, agenticRetrieveConfiguration = { foundationModelType = "MANAGED", rerankingModelType = "NONE", maxAgentIteration = 4 } },
    ] && [for part in aws_bedrockagentcore_gateway_target.this["docs"].target_configuration[0].mcp[0].connector[0].configuration : [for override in part.parameter_override : override.path]] == [["$.retrievalQuery.text", "$.userContext"], ["$.messages", "$.userContext"]]
    error_message = "The knowledge base offers both kinds of search, without the ranking model of AWS, and the app can say who the user is."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.this["faq"].target_configuration[0].mcp[0].connector[0].enabled == tolist(["Retrieve"]) && jsondecode(aws_bedrockagentcore_gateway_target.this["faq"].target_configuration[0].mcp[0].connector[0].configuration[0].parameter_values) == { knowledgeBaseId = "KLMNOPQRST" } && length(aws_bedrockagentcore_gateway_target.this["faq"].target_configuration[0].mcp[0].connector[0].configuration[0].parameter_override) == 0
    error_message = "By default there is only the simple search, without a model."
  }

  assert {
    condition     = [for part in aws_bedrockagentcore_gateway_target.this["rules"].target_configuration[0].mcp[0].connector[0].configuration : jsondecode(part.parameter_values)] == [{ knowledgeBaseId = "KLMNOPQRST", retrievalConfiguration = { managedSearchConfiguration = { rerankingModelType = "NONE" } } }, { retrievers = [{ configuration = { knowledgeBase = { knowledgeBaseId = "KLMNOPQRST" } } }], generateResponse = true, agenticRetrieveConfiguration = { foundationModelType = "MANAGED", rerankingModelType = "NONE" } }] && jsondecode(aws_bedrockagentcore_gateway_target.this["steps"].target_configuration[0].mcp[0].connector[0].configuration[1].parameter_values).agenticRetrieveConfiguration.rerankingModelType == "MANAGED" && jsondecode(aws_bedrockagentcore_gateway_target.this["steps"].target_configuration[0].mcp[0].connector[0].configuration[0].parameter_values) == { knowledgeBaseId = "KLMNOPQRST" }
    error_message = "rerank = false must reach both kinds of search, and the default is the ranking model of AWS."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.this["web"].target_configuration[0].mcp[0].connector[0].source[0].connector_id == "web-search" && jsondecode(aws_bedrockagentcore_gateway_target.this["web"].target_configuration[0].mcp[0].connector[0].configuration[0].parameter_values) == { domainFilter = { include = ["example.com", "example.org"], exclude = ["example.net"] } } && aws_bedrockagentcore_gateway_target.this["all"].target_configuration[0].mcp[0].connector[0].configuration[0].parameter_values == "{}"
    error_message = "The web search must have its lists of domains, or none."
  }

  assert {
    condition     = aws_bedrockagentcore_api_key_credential_provider.this["shop"].name == "shop-prod-tools-shop" && aws_bedrockagentcore_api_key_credential_provider.this["shop"].api_key_secret_source == "EXTERNAL" && aws_bedrockagentcore_api_key_credential_provider.this["shop"].api_key_secret_config[0].secret_id == "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/api-AbCdEf" && aws_bedrockagentcore_api_key_credential_provider.this["shop"].api_key_secret_config[0].json_key == "key" && aws_bedrockagentcore_api_key_credential_provider.this["shop"].api_key == null && aws_bedrockagentcore_api_key_credential_provider.this["idle"].api_key_secret_config[0].json_key == "api_key"
    error_message = "Only the ARN of the secret goes to AWS, never a key."
  }

  assert {
    condition     = aws_bedrockagentcore_oauth2_credential_provider.this["crm"].oauth2_provider_config[0].custom_oauth2_provider_config[0].client_secret_source == "EXTERNAL" && aws_bedrockagentcore_oauth2_credential_provider.this["crm"].oauth2_provider_config[0].custom_oauth2_provider_config[0].client_secret == null && aws_bedrockagentcore_oauth2_credential_provider.this["crm"].oauth2_provider_config[0].custom_oauth2_provider_config[0].client_secret_config[0].json_key == "client_secret" && aws_bedrockagentcore_oauth2_credential_provider.this["crm"].oauth2_provider_config[0].custom_oauth2_provider_config[0].oauth_discovery[0].discovery_url == "https://login.example.com/.well-known/openid-configuration" && aws_bedrockagentcore_oauth2_credential_provider.this["code"].oauth2_provider_config[0].custom_oauth2_provider_config[0].oauth_discovery[0].authorization_server_metadata[0].token_endpoint == "https://code.example.com/token" && aws_bedrockagentcore_oauth2_credential_provider.this["code"].oauth2_provider_config[0].custom_oauth2_provider_config[0].client_secret_config[0].json_key == "value"
    error_message = "Only the ARN of the client secret goes to AWS."
  }

  assert {
    condition     = aws_bedrockagentcore_oauth2_credential_provider.this["crm"].oauth2_provider_config[0].custom_oauth2_provider_config[0].client_authentication_method == "CLIENT_SECRET_POST" && aws_bedrockagentcore_oauth2_credential_provider.this["code"].oauth2_provider_config[0].custom_oauth2_provider_config[0].client_authentication_method == null
    error_message = "How the client secret is sent must reach AWS, and is left to AWS when not set."
  }

  assert {
    condition = { for statement in slice(local.role_statements, 7, length(local.role_statements)) : statement.Sid => { action = join(" ", statement.Action), resource = join(" ", statement.Resource) } } == {
      CallFunctions               = { action = "lambda:InvokeFunction", resource = "arn:aws:lambda:us-east-1:111122223333:function:invoices:live arn:aws:lambda:us-east-1:111122223333:function:orders" }
      CallApis                    = { action = "execute-api:Invoke", resource = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/GET/items/* arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/POST/items/* arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/GET/items/*/parts" }
      CallSignedApis              = { action = "execute-api:Invoke", resource = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/*" }
      CallSignedFunctions         = { action = "lambda:InvokeFunction lambda:InvokeFunctionUrl", resource = "arn:aws:lambda:us-east-1:111122223333:function:mcp" }
      CallSignedGateways          = { action = "bedrock-agentcore:InvokeGateway", resource = "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/other-a1b2c3d4e5" }
      CallSignedRuntimes          = { action = "bedrock-agentcore:InvokeAgentRuntime", resource = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/agent-AbCdEfGhIj arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/agent-AbCdEfGhIj/runtime-endpoint/*" }
      CallServiceTables           = { action = "dynamodb:GetItem", resource = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders" }
      SearchKnowledgeBases        = { action = "bedrock:GetKnowledgeBase bedrock:Retrieve", resource = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/ABCDEFGHIJ arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KLMNOPQRST" }
      SearchKnowledgeBasesInSteps = { action = "bedrock:AgenticRetrieveStream", resource = "*" }
      SearchWeb                   = { action = "bedrock-agentcore:InvokeWebSearch", resource = "arn:aws:bedrock-agentcore:us-east-1:aws:tool/web-search.v1" }
      SearchWebThroughGateway     = { action = "bedrock-agentcore:InvokeGateway", resource = "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/shop-prod-tools-*" }
      GetToken                    = { action = "bedrock-agentcore:GetWorkloadAccessToken", resource = "arn:aws:bedrock-agentcore:us-east-1:111122223333:workload-identity-directory/default arn:aws:bedrock-agentcore:us-east-1:111122223333:workload-identity-directory/default/workload-identity/shop-prod-tools-*" }
      UseApiKeys                  = { action = "bedrock-agentcore:GetResourceApiKey", resource = "arn:aws:bedrock-agentcore:us-east-1:111122223333:workload-identity-directory/default arn:aws:bedrock-agentcore:us-east-1:111122223333:workload-identity-directory/default/workload-identity/shop-prod-tools-* arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/mocked" }
      UseOauthClients             = { action = "bedrock-agentcore:GetResourceOauth2Token", resource = "arn:aws:bedrock-agentcore:us-east-1:111122223333:workload-identity-directory/default arn:aws:bedrock-agentcore:us-east-1:111122223333:workload-identity-directory/default/workload-identity/shop-prod-tools-* arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/oauth2credentialprovider/mocked arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/oauth2credentialprovider/mocked" }
      ReadSecrets                 = { action = "secretsmanager:GetSecretValue", resource = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/api-AbCdEf arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/code-AbCdEf arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/crm-AbCdEf" }
      DecryptSecrets              = { action = "kms:Decrypt", resource = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
      ReadSchemas                 = { action = "s3:GetObject", resource = "arn:aws:s3:::schemas-bucket/tools/invoices.json arn:aws:s3:::schemas-bucket/open.json arn:aws:s3:::schemas-bucket/parts.json" }
      DecryptSchemas              = { action = "kms:Decrypt", resource = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222" }
    }
    error_message = "The role gets exactly the rights that the targets and their logins need, and nothing for a login that no target uses."
  }

  assert {
    condition     = output.target_ids["orders"] == "TARGET1234" && length(output.target_ids) == 16 && length(output.api_key_provider_arns) == 2 && endswith(output.oauth_provider_arns["crm"], "oauth2credentialprovider/mocked")
    error_message = "The outputs must name the targets and saved logins by label."
  }
}

run "all_targets_off" {
  command   = apply
  state_key = "on_off"

  assert {
    condition     = length(aws_bedrockagentcore_gateway_target.this) + length(aws_bedrockagentcore_api_key_credential_provider.this) + length(aws_bedrockagentcore_oauth2_credential_provider.this) == 0 && length(local.role_statements) == 7 && output.id == run.every_kind_of_target.id
    error_message = "Targets, logins and their rights must go, and the gateway must stay."
  }
}

run "deep_tool_schema" {
  command = plan

  variables {
    targets = {
      orders = {
        lambda = {
          arn = "arn:aws:lambda:us-east-1:111122223333:function:orders"
          tools = {
            save_order = {
              description = "Save an order"
              input_schema = jsonencode({
                type        = "object"
                description = "The order"
                required    = ["customer", "lines"]
                properties = {
                  note = { type = "string" }
                  customer = {
                    type     = "object"
                    required = ["address"]
                    properties = {
                      address = { type = "object", required = ["city"], properties = { city = { type = "string", description = "City" } } }
                      phones  = { type = "array", items = { type = "string" } }
                    }
                  }
                  lines  = { type = "array", description = "Lines", items = { type = "object", required = ["sku"], properties = { sku = { type = "string" }, tags = { type = "array", items = { type = "string" } } } } }
                  matrix = { type = "array", items = { type = "array", items = { type = "array", items = { type = "number" } } } }
                }
              })
              output_schema = jsonencode({
                type     = "object"
                required = ["id"]
                properties = {
                  id     = { type = "string", description = "Order" }
                  lines  = { type = "array", items = { type = "object", required = ["sku"], properties = { sku = { type = "string" } } } }
                  matrix = { type = "array", items = { type = "array", items = { type = "number" } } }
                  total  = { type = "object", required = ["amount"], properties = { amount = { type = "number" } } }
                }
              })
            }
          }
        }
      }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].description == "The order" && { for property in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property : property.name => property.required } == { customer = true, lines = true, matrix = false, note = false }
    error_message = "The names and required fields must reach AWS."
  }

  assert {
    condition     = { for property in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property : property.name => { for child in property.property : child.name => [child.type, child.required, child.properties_json == null ? "" : jsonencode(jsondecode(child.properties_json)), child.items_json == null ? "" : jsonencode(jsondecode(child.items_json))] } if property.name == "customer" }["customer"] == { address = ["object", true, jsonencode({ properties = { city = { type = "string", description = "City" } }, required = ["city"] }), ""], phones = ["array", false, "", jsonencode({ type = "string" })] }
    error_message = "Fields inside an object must reach AWS at every depth."
  }

  assert {
    condition     = one([for property in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property : property.items[0].type if property.name == "lines"]) == "object" && one([for property in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property : { for child in property.items[0].property : child.name => child.required } if property.name == "lines"]) == { sku = true, tags = false } && jsondecode(one([for property in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property : property.items[0].items[0].items_json if property.name == "matrix"])) == { type = "number" }
    error_message = "Lists of objects and lists of lists must reach AWS."
  }

  assert {
    condition     = { for property in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].output_schema[0].property : property.name => join(" ", concat([property.type, tostring(property.required)], [for child in property.property : child.name], flatten([for item in property.items : concat([item.type], [for child in item.property : child.name], [for child in item.items : child.type])]))) } == { id = "string true", lines = "array false object sku", matrix = "array false array number", total = "object false amount" }
    error_message = "The schema of the answer must reach AWS too."
  }
}

run "tool_schema_without_required" {
  command = plan

  variables {
    targets = {
      orders = {
        lambda = {
          arn = "arn:aws:lambda:us-east-1:111122223333:function:orders"
          tools = {
            save = {
              description = "Save"
              input_schema = jsonencode({
                type     = "object"
                required = []
                properties = {
                  empty = { type = "object", description = "", properties = {}, required = [] }
                  two   = { type = "object", properties = { geo = { type = "object", properties = { lat = { type = "number" } } } } }
                  three = { type = "object", required = [], properties = { geo = { type = "object", required = [], properties = { point = { type = "object", required = [], description = "", properties = { lat = { type = "number" } } } } } } }
                  list  = { type = "array", items = { type = "object", properties = { geo = { type = "object", properties = { lat = { type = "number" } } }, tags = { type = "array", items = { type = "object", required = [], properties = { name = { type = "string" } } } } } } }
                  lists = { type = "array", items = { type = "array", items = { type = "object", properties = { lat = { type = "number" } } } } }
                }
              })
              output_schema = jsonencode({
                type = "object"
                properties = {
                  two   = { type = "object", properties = { geo = { type = "object", properties = { lat = { type = "number" } } } } }
                  list  = { type = "array", items = { type = "object", properties = { geo = { type = "object", properties = { lat = { type = "number" } } } } } }
                  lists = { type = "array", items = { type = "array", items = { type = "object", properties = { lat = { type = "number" } } } } }
                }
              })
            }
          }
        }
      }
    }
  }

  assert {
    condition = { for property in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property : property.name => join(" ", concat([for child in property.property : coalesce(child.properties_json, "none")], flatten([for item in property.items : concat(sort([for child in item.property : coalesce(child.properties_json, child.items_json, "none")]), [for child in item.items : coalesce(child.properties_json, "none")])]))) } == {
      empty = ""
      two   = "{\"properties\":{\"lat\":{\"type\":\"number\"}}}"
      three = "{\"properties\":{\"point\":{\"properties\":{\"lat\":{\"type\":\"number\"}},\"type\":\"object\"}}}"
      list  = "{\"properties\":{\"lat\":{\"type\":\"number\"}}} {\"properties\":{\"name\":{\"type\":\"string\"}},\"type\":\"object\"}"
      lists = "{\"properties\":{\"lat\":{\"type\":\"number\"}}}"
    }
    error_message = "Empty fields must be left out at every depth: the provider reads them back as missing, and the apply would fail."
  }

  assert {
    condition     = { for property in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].output_schema[0].property : property.name => join(" ", concat([for child in property.property : child.properties_json], flatten([for item in property.items : concat([for child in item.property : child.properties_json], [for child in item.items : child.properties_json])]))) } == { for name in ["two", "list", "lists"] : name => "{\"properties\":{\"lat\":{\"type\":\"number\"}}}" }
    error_message = "The same must hold for the schema of the answer."
  }
}

run "runtimes_behind_http" {
  command = apply

  variables {
    protocol = "http"

    targets = {
      blue  = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/blue-AbCdEfGhIj" } }
      green = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/green-AbCdEfGhIj", endpoint = "live" }, login = { type = "caller" } }
      red   = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/red-AbCdEfGhIj" } }
    }

    rules = {
      testers = { priority = 10, description = "Testers see green", paths = ["blue"], principals = ["arn:aws:iam::111122223333:role/tester", "arn:aws:iam::111122223333:role/qa-*"], target = "green" }
      all     = { priority = 1000000, split = { blue = 99, green = 1 } }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_gateway.this.protocol_type != "MCP" && length(aws_bedrockagentcore_gateway.this.protocol_configuration) == 0
    error_message = "A gateway for runtimes has no protocol type."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.this["blue"].target_configuration[0].http[0].agentcore_runtime[0].qualifier == "DEFAULT" && aws_bedrockagentcore_gateway_target.this["blue"].credential_provider_configuration[0].gateway_iam_role[0].service == null && aws_bedrockagentcore_gateway_target.this["green"].target_configuration[0].http[0].agentcore_runtime[0].qualifier == "live" && aws_bedrockagentcore_gateway_target.this["green"].credential_provider_configuration[0].caller_iam_credentials[0].service == "bedrock-agentcore"
    error_message = "Each runtime must have its endpoint and login."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_rule.this["testers"].priority == 10 && aws_bedrockagentcore_gateway_rule.this["testers"].description == "Testers see green" && aws_bedrockagentcore_gateway_rule.this["testers"].condition[0].match_paths[0].any_of == tolist(["/blue/*"]) && [for entry in aws_bedrockagentcore_gateway_rule.this["testers"].condition[1].match_principals[0].any_of : entry.iam_principal[0].operator] == ["StringEquals", "StringLike"] && aws_bedrockagentcore_gateway_rule.this["testers"].action[0].route_to_target[0].static_route[0].target_name == "green"
    error_message = "The rule must have its paths, principals and target."
  }

  assert {
    condition     = length(aws_bedrockagentcore_gateway_rule.this["all"].condition) == 0 && aws_bedrockagentcore_gateway_rule.this["all"].description == "all" && { for part in aws_bedrockagentcore_gateway_rule.this["all"].action[0].route_to_target[0].weighted_route[0].traffic_split : part.target_name => part.weight } == { blue = 99, green = 1 }
    error_message = "The rule for everyone must split the traffic."
  }

  assert {
    condition     = one([for statement in local.role_statements : statement.Resource if statement.Sid == "CallRuntimes"]) == tolist(["arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/blue-AbCdEfGhIj", "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/blue-AbCdEfGhIj/runtime-endpoint/DEFAULT", "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/red-AbCdEfGhIj", "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/red-AbCdEfGhIj/runtime-endpoint/DEFAULT"])
    error_message = "The gateway may not call a runtime that is called as the caller."
  }

  assert {
    condition     = jsondecode(output.invoke_policy_json).Statement[1] == { Sid = "CallRuntimes", Effect = "Allow", Action = ["bedrock-agentcore:InvokeAgentRuntime"], Resource = ["arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/green-AbCdEfGhIj", "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/green-AbCdEfGhIj/runtime-endpoint/live"] }
    error_message = "With login caller the caller needs the right on the runtime too."
  }
}

run "login_with_jwt" {
  command = apply

  variables {
    protocol   = "http"
    authorizer = "jwt"

    jwt = {
      discovery_url = "https://login.example.com/.well-known/openid-configuration"
      audiences     = ["gateway"]
      clients       = ["app"]
      scopes        = ["tools/read"]
      claims        = { team = { value = "shop" }, groups = { any_of = ["agents", "admins"] } }
    }

    oauth_clients = {
      plain = { client_id = "gateway", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/idp-AbCdEf", discovery_url = "https://login.example.com/.well-known/openid-configuration", token_exchange = { actor_token = "M2M", actor_scopes = ["act"] } }
      grant = { client_id = "gateway", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/idp-AbCdEf", discovery_url = "https://login.example.com/.well-known/openid-configuration", token_exchange = { grant = "JWT_AUTHORIZATION_GRANT" } }
    }

    targets = {
      own   = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/own-AbCdEfGhIj" }, login = { type = "token" } }
      other = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/other-AbCdEfGhIj" }, login = { type = "oauth", label = "plain", grant = "token_exchange" } }
    }

    rate_limits = { per-user = { by = ["caller", "$.context.jwt.team"], limits = [{ requests_per_minute = 60 }] } }
  }

  assert {
    condition     = aws_bedrockagentcore_gateway.this.authorizer_type == "CUSTOM_JWT" && aws_bedrockagentcore_gateway.this.authorizer_configuration[0].custom_jwt_authorizer[0].discovery_url == "https://login.example.com/.well-known/openid-configuration" && aws_bedrockagentcore_gateway.this.authorizer_configuration[0].custom_jwt_authorizer[0].allowed_audience == toset(["gateway"]) && aws_bedrockagentcore_gateway.this.authorizer_configuration[0].custom_jwt_authorizer[0].allowed_clients == toset(["app"]) && aws_bedrockagentcore_gateway.this.authorizer_configuration[0].custom_jwt_authorizer[0].allowed_scopes == toset(["tools/read"])
    error_message = "The gateway must check the tokens of the identity provider."
  }

  assert {
    condition     = { for claim in aws_bedrockagentcore_gateway.this.authorizer_configuration[0].custom_jwt_authorizer[0].custom_claim : claim.inbound_token_claim_name => join(" ", [claim.inbound_token_claim_value_type, claim.authorizing_claim_match_value[0].claim_match_operator, join(",", sort(coalesce(claim.authorizing_claim_match_value[0].claim_match_value[0].match_value_string_list, [])))]) } == { team = "STRING EQUALS ", groups = "STRING_ARRAY CONTAINS_ANY admins,agents" }
    error_message = "Claims must match one value or any of a list."
  }

  assert {
    condition     = length(aws_bedrockagentcore_gateway_target.this["own"].credential_provider_configuration[0].jwt_passthrough) == 1 && aws_bedrockagentcore_gateway_target.this["other"].credential_provider_configuration[0].oauth[0].grant_type == "TOKEN_EXCHANGE" && aws_bedrockagentcore_oauth2_credential_provider.this["plain"].oauth2_provider_config[0].custom_oauth2_provider_config[0].on_behalf_of_token_exchange_config[0].token_exchange_grant_type_config[0].actor_token_content == "M2M" && aws_bedrockagentcore_oauth2_credential_provider.this["plain"].oauth2_provider_config[0].custom_oauth2_provider_config[0].on_behalf_of_token_exchange_config[0].token_exchange_grant_type_config[0].actor_token_scopes == toset(["act"]) && length(aws_bedrockagentcore_oauth2_credential_provider.this["grant"].oauth2_provider_config[0].custom_oauth2_provider_config[0].on_behalf_of_token_exchange_config[0].token_exchange_grant_type_config) == 0
    error_message = "The token of the caller is passed on or exchanged."
  }

  assert {
    condition     = !contains([for statement in local.role_statements : statement.Sid], "GetSignedToken")
    error_message = "Without a signed token as actor_token the role may not ask for one."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.rate_limit["per-user"].desired_state).DimensionKeys == ["$.context.jwt.sub", "$.context.jwt.team"] && output.invoke_policy_json == null
    error_message = "With tokens a caller is the claim sub, and there is no policy for AWS roles."
  }
}

run "token_exchange_with_a_signed_token" {
  command = plan

  variables {
    authorizer = "jwt"
    jwt        = { discovery_url = "https://login.example.com/.well-known/openid-configuration", audiences = ["gateway"] }

    oauth_clients = {
      signed = { client_id = "gateway", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/idp-AbCdEf", endpoints = { issuer = "https://login.example.com", authorization = "https://login.example.com/authorize", token = "https://login.example.com/token" }, token_exchange = { actor_token = "AWS_IAM_ID_TOKEN_JWT" } }
      unused = { client_id = "gateway", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/idp-AbCdEf", discovery_url = "https://login.example.com/.well-known/openid-configuration", token_exchange = { actor_token = "AWS_IAM_ID_TOKEN_JWT" } }
    }

    targets = { crm = { mcp_server = { url = "https://crm.example.com/mcp" }, login = { type = "oauth", label = "signed", grant = "token_exchange" } } }
  }

  assert {
    condition     = jsonencode([for statement in local.role_statements : statement if statement.Sid == "GetSignedToken"]) == jsonencode([{ Sid = "GetSignedToken", Effect = "Allow", Action = ["sts:GetWebIdentityToken"], Resource = ["*"], Condition = { "ForAllValues:StringEquals" = { "sts:IdentityTokenAudience" = ["https://login.example.com/token"] }, Null = { "sts:IdentityTokenAudience" = "false" } } }])
    error_message = "The role may ask for a signed token, but only for the identity provider that a target uses."
  }
}

run "token_exchange_with_an_unknown_token_address" {
  command = plan

  variables {
    authorizer    = "jwt"
    jwt           = { discovery_url = "https://login.example.com/.well-known/openid-configuration", audiences = ["gateway"] }
    oauth_clients = { signed = { client_id = "gateway", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/idp-AbCdEf", discovery_url = "https://login.example.com/.well-known/openid-configuration", token_exchange = { actor_token = "AWS_IAM_ID_TOKEN_JWT" } } }
    targets       = { crm = { mcp_server = { url = "https://crm.example.com/mcp" }, login = { type = "oauth", label = "signed", grant = "token_exchange" } } }
  }

  assert {
    condition     = jsonencode([for statement in local.role_statements : statement if statement.Sid == "GetSignedToken"]) == jsonencode([{ Sid = "GetSignedToken", Effect = "Allow", Action = ["sts:GetWebIdentityToken"], Resource = ["*"] }])
    error_message = "With discovery_url the token address is not known, so the right has no limit."
  }
}

run "policies_log_only" {
  command   = apply
  state_key = "policies"

  variables {
    policies = {
      read_orders = <<-EOT
        permit(
          principal is AgentCore::IamEntity,
          action == AgentCore::Action::"orders___get_order",
          resource == AgentCore::Gateway::"{gateway_arn}"
        );
      EOT
      no_deletes  = "@id(\"stop\") forbid(principal, action == AgentCore::Action::\"orders___delete\", resource == AgentCore::Gateway::\"{gateway_arn}\");"
    }
  }

  assert {
    condition     = aws_bedrockagentcore_gateway.this.policy_engine_configuration[0].mode == "LOG_ONLY" && aws_bedrockagentcore_gateway.this.policy_engine_configuration[0].arn == output.policy_engine_arn && output.policy_engine_arn != null && can(regex("^shop_prod_tools_[0-9a-f]{8}$", aws_bedrockagentcore_policy_engine.this["this"].name)) && aws_bedrockagentcore_policy_engine.this["this"].encryption_key_arn == var.kms_key_arn && aws_bedrockagentcore_policy_engine.this["this"].tags["Application"] == "shop"
    error_message = "The first policy makes an engine with your key, which only writes down what it would do."
  }

  assert {
    condition     = keys(aws_bedrockagentcore_policy.permit) == ["read_orders"] && keys(aws_bedrockagentcore_policy.forbid) == ["no_deletes"] && strcontains(aws_bedrockagentcore_policy.permit["read_orders"].definition[0].cedar[0].statement, "Gateway::\"arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/shop-prod-tools-a1b2c3d4e5\"") && endswith(aws_bedrockagentcore_policy.permit["read_orders"].definition[0].cedar[0].statement, ");") && strcontains(aws_bedrockagentcore_policy.forbid["no_deletes"].definition[0].cedar[0].statement, "gateway/shop-prod-tools-a1b2c3d4e5") && aws_bedrockagentcore_policy.permit["read_orders"].validation_mode == "IGNORE_ALL_FINDINGS" && aws_bedrockagentcore_policy.permit["read_orders"].policy_engine_id == "shop_prod_tools_mocked-a1b2c3d4e5"
    error_message = "Each text must become one policy with the ARN of the gateway in it."
  }

  assert {
    condition     = aws_bedrockagentcore_policy.permit["read_orders"].name == "shop_prod_tools_read_orders" && aws_bedrockagentcore_policy.forbid["no_deletes"].name == "shop_prod_tools_no_deletes"
    error_message = "The name of a policy must be unique in the account, so it has the name of the gateway in it."
  }

  assert {
    condition     = aws_bedrockagentcore_policy.forbid["no_deletes"].timeouts.create == "15m" && aws_bedrockagentcore_policy.forbid["no_deletes"].timeouts.update == "15m" && aws_bedrockagentcore_policy.forbid["no_deletes"].timeouts.delete == "15m"
    error_message = "A policy with forbid gets the same time as one with permit."
  }
}

run "policies_enforced" {
  command   = apply
  state_key = "policies"

  variables {
    policies      = { read_orders = "permit(principal, action, resource == AgentCore::Gateway::\"{gateway_arn}\");" }
    policy_mode   = "ENFORCE"
    policy_checks = "strict"
  }

  assert {
    condition     = aws_bedrockagentcore_gateway.this.policy_engine_configuration[0].mode == "ENFORCE" && aws_bedrockagentcore_policy.permit["read_orders"].validation_mode == "FAIL_ON_ANY_FINDINGS" && length(aws_bedrockagentcore_policy.forbid) == 0 && output.id == run.policies_log_only.id
    error_message = "The same gateway must now enforce the policies."
  }

  assert {
    condition     = aws_bedrockagentcore_policy.permit["read_orders"].timeouts.create == "15m" && aws_bedrockagentcore_policy.permit["read_orders"].timeouts.update == "15m" && aws_bedrockagentcore_policy.permit["read_orders"].timeouts.delete == "15m"
    error_message = "AWS needs longer than the 5 minutes of the provider for several policies."
  }
}

run "policies_off" {
  command   = apply
  state_key = "policies"

  assert {
    condition     = length(aws_bedrockagentcore_gateway.this.policy_engine_configuration) == 0 && length(aws_bedrockagentcore_policy_engine.this) == 0 && output.policy_engine_arn == null && output.id == run.policies_log_only.id
    error_message = "Without policies the engine goes and the gateway stays."
  }
}

run "long_policy_engine_name" {
  command = plan

  variables {
    gateway_name = "a-gateway-with-a-name-of-forty-eight-characters1"
    encryption   = "aws_key"
    kms_key_arn  = null
    policies     = { all = "permit(principal, action, resource is AgentCore::Gateway);", a_label_with_a_name_of_forty_eight_characters_x = "permit(principal, action, resource is AgentCore::Gateway);" }
  }

  assert {
    condition     = can(regex("^a_gateway_with_a_name_of_forty_eight_ch_[0-9a-f]{8}$", aws_bedrockagentcore_policy_engine.this["this"].name)) && length(aws_bedrockagentcore_policy_engine.this["this"].name) == 48 && aws_bedrockagentcore_policy_engine.this["this"].encryption_key_arn == null
    error_message = "The name of the engine is shortened with a hash to at most 48 characters."
  }

  assert {
    condition     = can(regex("^all_[0-9a-f]{8}$", aws_bedrockagentcore_policy.permit["all"].name)) && can(regex("^a_label_with_a_name_of_forty_eight_char_[0-9a-f]{8}$", aws_bedrockagentcore_policy.permit["a_label_with_a_name_of_forty_eight_characters_x"].name)) && length(aws_bedrockagentcore_policy.permit["a_label_with_a_name_of_forty_eight_characters_x"].name) == 48
    error_message = "The name of a policy with a long gateway name is the label with a hash, at most 48 characters."
  }
}

run "rate_limits_and_sharing" {
  command   = apply
  state_key = "limits"

  variables {
    targets = { orders = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", tools = { get_order = { description = "Get one order" } } } } }

    rate_limits = {
      per-target = { description = "Protect the shop", by = ["target"], limits = [{ match = { target = "orders" }, requests_per_second = 10, connections = 5 }, { requests_per_second = 100 }] }
      per-caller = { by = ["target", "tool", "caller"], limits = [{ match = { target = "orders", tool = "orders___get_order" }, requests_per_minute = 0 }] }
    }

    shared_with = {
      partner = { role_arn = "arn:aws:iam::444455556666:role/support-agent" }
      twin    = { role_arn = "arn:aws:iam::444455556666:role/support-agent" }
      second  = { role_arn = "arn:aws:iam::777788889999:role/ai/agent" }
    }
  }

  assert {
    condition = aws_cloudcontrolapi_resource.rate_limit["per-target"].type_name == "AWS::BedrockAgentCore::GatewayRateLimit" && aws_cloudcontrolapi_resource.rate_limit["per-target"].desired_state == jsonencode({
      GatewayIdentifier = "shop-prod-tools-a1b2c3d4e5"
      RateLimitId       = "per-target"
      Description       = "Protect the shop"
      DimensionKeys     = ["targetName"]
      Entries = [
        { Dimensions = { targetName = "orders" }, Requests = [{ Rate = 10, Period = "second" }], Connections = [{ Rate = 5, Period = "second" }] },
        { Dimensions = { targetName = "*" }, Requests = [{ Rate = 100, Period = "second" }] },
      ]
    })
    error_message = "The limit for each target must reach AWS."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.rate_limit["per-caller"].desired_state).DimensionKeys == ["targetName", "toolName", "$.context.iam.principal"] && jsondecode(aws_cloudcontrolapi_resource.rate_limit["per-caller"].desired_state).Entries == [{ Dimensions = { targetName = "orders", toolName = "orders___get_order", "$.context.iam.principal" = "*" }, Requests = [{ Rate = 0, Period = "minute" }] }]
    error_message = "What is left out must be *, for each caller."
  }

  assert {
    condition     = jsondecode(aws_bedrockagentcore_resource_policy.this[0].policy) == { Version = "2012-10-17", Statement = [{ Sid = "CallGateway", Effect = "Allow", Principal = { AWS = ["arn:aws:iam::444455556666:role/support-agent", "arn:aws:iam::777788889999:role/ai/agent"] }, Action = "bedrock-agentcore:InvokeGateway", Resource = "arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/shop-prod-tools-a1b2c3d4e5" }] } && aws_bedrockagentcore_resource_policy.this[0].resource_arn == output.arn
    error_message = "Only the named roles may call this gateway."
  }
}

run "rate_limits_and_sharing_off" {
  command   = apply
  state_key = "limits"

  assert {
    condition     = length(aws_cloudcontrolapi_resource.rate_limit) + length(aws_bedrockagentcore_resource_policy.this) == 0 && output.id == run.rate_limits_and_sharing.id
    error_message = "The limits and the policy must go, and the gateway must stay."
  }
}

run "logs_traces_and_alarms" {
  command   = apply
  state_key = "logs"

  variables {
    logs     = { create = true, retention_in_days = 0 }
    traces   = true
    policies = { all = "permit(principal, action, resource is AgentCore::Gateway);" }
    alarms   = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alarms", disabled = ["throttled"], thresholds = { system_errors = 5, user_errors = 50, latency = 3000, denied = 10 } }
  }

  assert {
    condition     = module.log_group[0].name == "/aws/vendedlogs/agentcore-gateway/shop-prod-tools/requests" && module.log_group[0].kms_key_arn == var.kms_key_arn && local.log_types == { agw-log = "APPLICATION_LOGS", agw-trace = "TRACES" } && length(module.log_export) == 1
    error_message = "The log has your key, and logs and traces are sent."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["system_errors", "user_errors", "latency", "denied"]) && local.alarms.system_errors.threshold == 5 && local.alarms.latency.evaluation_periods == 3 && local.alarms.system_errors.metric_queries.requests.expression == "SELECT SUM(SystemErrors) FROM \"AWS/Bedrock-AgentCore\" WHERE Resource = 'arn:aws:bedrock-agentcore:us-east-1:111122223333:gateway/shop-prod-tools-a1b2c3d4e5'" && local.alarms.denied.metric_queries.requests.expression == "SELECT SUM(DenyDecisions) FROM \"AWS/Bedrock-AgentCore\" WHERE PolicyEngine = 'shop_prod_tools_mocked-a1b2c3d4e5' AND OperationName = 'AuthorizeAction'"
    error_message = "Each alarm must look at this gateway or its policy engine only."
  }
}

run "logs_traces_and_alarms_off" {
  command   = apply
  state_key = "logs"

  assert {
    condition     = length(module.log_group) + length(module.log_export) + length(output.alarm_arns) == 0 && output.id == run.logs_traces_and_alarms.id
    error_message = "Logs, traces and alarms must go, and the gateway must stay."
  }
}

run "default_alarms" {
  command = apply

  variables {
    alarms = { create = true }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["system_errors", "throttled"])
    error_message = "Alarms without a good default need an entry in thresholds."
  }
}

run "logs_with_a_long_base_name" {
  command = plan

  variables {
    name         = "a-name-that-is-much-too-long-for-any-gateway"
    gateway_name = "tools"
    traces       = true
  }

  assert {
    condition     = local.export_name == substr(md5("shop-prod-a-name-that-is-much-too-long-for-any-gateway"), 0, 8) && length(module.log_group) == 0 && local.log_types == { agw-trace = "TRACES" }
    error_message = "Log deliveries allow only 60 characters, so a long name becomes a hash."
  }
}

run "own_role" {
  command = apply

  variables {
    role    = { arn = "arn:aws:iam::111122223333:role/own" }
    targets = { tables = { smithy = { schema = "{}" } }, agent = { mcp_server = { url = "https://agent.example.com/mcp" }, login = { service = "lambda" } } }
  }

  assert {
    condition     = length(module.role) == 0 && length(time_sleep.role_rights) == 0 && aws_bedrockagentcore_gateway.this.role_arn == "arn:aws:iam::111122223333:role/own" && output.role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "With an own role the module makes none, and does not ask for its rights."
  }
}

run "more_rights_for_the_role" {
  command = plan

  variables {
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/shop-tables"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    targets                  = { tables = { smithy = { s3 = { uri = "s3://schemas-bucket/tables.json" } } } }
  }

  assert {
    condition     = length(module.role) == 1 && aws_bedrockagentcore_gateway_target.this["tables"].target_configuration[0].mcp[0].smithy_model[0].s3[0].uri == "s3://schemas-bucket/tables.json"
    error_message = "The caller can add policies and a boundary to the role."
  }

  assert {
    condition     = time_sleep.role_rights[0].triggers["rights"] != sha256(jsonencode([local.role_statements, [], null]))
    error_message = "Other policies or another boundary make the gateway wait again."
  }
}

run "limits" {
  command = plan

  variables {
    name        = "a-name-with-exactly-forty-eight-togeth"
    description = join("", [for index in range(200) : "a"])
    tags        = { for index in range(46) : "key-${index}" => "value" }
    mcp         = { session_timeout_seconds = 28800, versions = ["2026-07-28"] }
    targets     = { docs = { knowledge_base = { arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/ABCDEFGHIJ", results = 100 } } }
    rate_limits = { all = { by = ["$.context.iam.sourceIdentity"], limits = [{ requests_per_second = 10000000 }] } }
  }

  assert {
    condition     = length(aws_bedrockagentcore_gateway.this.name) == 48 && length(aws_bedrockagentcore_gateway.this.tags) == 50
    error_message = "The highest values must work."
  }
}

run "partition" {
  command = apply

  providers = {
    aws  = aws.china
    time = time
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    targets     = { orders = { lambda = { arn = "arn:aws-cn:lambda:cn-north-1:111122223333:function:orders", s3 = { uri = "s3://schemas-bucket/orders.json" } } } }
  }

  assert {
    condition     = local.gateway_arn_pattern == "arn:aws-cn:bedrock-agentcore:cn-north-1:111122223333:gateway/shop-prod-tools-*" && one([for statement in local.role_statements : statement.Resource if statement.Sid == "ReadSchemas"]) == tolist(["arn:aws-cn:s3:::schemas-bucket/orders.json"])
    error_message = "The partition must come from the provider."
  }
}

run "gateway_before_a_change" {
  command   = apply
  state_key = "replace"

  providers = {
    aws  = aws.europe
    time = time
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = terraform_data.new_gateway.input.protocol == "mcp" && !terraform_data.new_gateway.input.tool_search
    error_message = "The two settings that make a new gateway must be watched."
  }
}

run "small_change_keeps_the_gateway" {
  command   = apply
  state_key = "replace"

  providers = {
    aws  = aws.europe
    time = time
  }

  variables {
    encryption    = "aws_key"
    kms_key_arn   = null
    description   = "Changed"
    error_details = true
    mcp           = { streaming = true }
  }

  assert {
    condition     = output.id == run.gateway_before_a_change.id
    error_message = "A normal change must keep the gateway and its address."
  }
}

run "tool_search_makes_a_new_gateway" {
  command   = apply
  state_key = "replace"

  providers = {
    aws  = aws.europe
    time = time
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    mcp         = { tool_search = true }
  }

  assert {
    condition     = output.id != run.gateway_before_a_change.id
    error_message = "AWS can turn on the tool search only for a new gateway."
  }
}

run "protocol_makes_a_new_gateway" {
  command   = apply
  state_key = "replace"

  providers = {
    aws  = aws.europe
    time = time
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    protocol    = "http"
  }

  assert {
    condition     = output.id != run.tool_search_makes_a_new_gateway.id
    error_message = "The provider would keep the old protocol without a word, so the module makes a new gateway."
  }
}

run "rejects_bad_application" {
  command = plan

  variables {
    application = "Shop_1"
  }

  expect_failures = [var.application]
}

run "rejects_bad_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "rejects_bad_name" {
  command = plan

  variables {
    name = "tools-"
  }

  expect_failures = [var.name]
}

run "rejects_long_name" {
  command = plan

  variables {
    name = "a-name-that-is-much-too-long-for-any-gateway"
  }

  expect_failures = [var.name]
}

run "rejects_bad_gateway_name" {
  command = plan

  variables {
    gateway_name = "Tools"
  }

  expect_failures = [var.gateway_name]
}

run "rejects_too_many_tags" {
  command = plan

  variables {
    tags = { for index in range(47) : "key-${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "rejects_reserved_tag" {
  command = plan

  variables {
    tags = { "aws:owner" = "me" }
  }

  expect_failures = [var.tags]
}

run "rejects_long_description" {
  command = plan

  variables {
    description = join("", [for index in range(201) : "a"])
  }

  expect_failures = [var.description]
}

run "rejects_bad_protocol" {
  command = plan

  variables {
    protocol = "rest"
  }

  expect_failures = [var.protocol]
}

run "rejects_empty_instructions" {
  command = plan

  variables {
    mcp = { instructions = "" }
  }

  expect_failures = [var.mcp]
}

run "rejects_unknown_mcp_version" {
  command = plan

  variables {
    mcp = { versions = ["2024-11-05"] }
  }

  expect_failures = [var.mcp]
}

run "rejects_short_session" {
  command = plan

  variables {
    mcp = { session_timeout_seconds = 899 }
  }

  expect_failures = [var.mcp]
}

run "rejects_mcp_settings_with_http" {
  command = plan

  variables {
    protocol = "http"
    mcp      = { streaming = true }
  }

  expect_failures = [var.mcp]
}

run "rejects_no_login" {
  command = plan

  variables {
    authorizer = "none"
  }

  expect_failures = [var.authorizer]
}

run "rejects_jwt_without_authorizer" {
  command = plan

  variables {
    jwt = { discovery_url = "https://login.example.com/.well-known/openid-configuration", clients = ["app"] }
  }

  expect_failures = [var.jwt]
}

run "rejects_authorizer_without_jwt" {
  command = plan

  variables {
    authorizer = "jwt"
  }

  expect_failures = [var.jwt]
}

run "rejects_bad_discovery_url" {
  command = plan

  variables {
    authorizer = "jwt"
    jwt        = { discovery_url = "https://login.example.com", clients = ["app"] }
  }

  expect_failures = [var.jwt]
}

run "rejects_jwt_for_every_token" {
  command = plan

  variables {
    authorizer = "jwt"
    jwt        = { discovery_url = "https://login.example.com/.well-known/openid-configuration" }
  }

  expect_failures = [var.jwt]
}

run "rejects_claim_with_two_kinds" {
  command = plan

  variables {
    authorizer = "jwt"
    jwt        = { discovery_url = "https://login.example.com/.well-known/openid-configuration", claims = { team = { value = "a", any_of = ["b"] } } }
  }

  expect_failures = [var.jwt]
}

run "rejects_bad_target_label" {
  command = plan

  variables {
    targets = { bad_label = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", tools = { get = { description = "Get" } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_target_of_no_kind" {
  command = plan

  variables {
    targets = { bad = { description = "Nothing" } }
  }

  expect_failures = [var.targets]
}

run "rejects_target_of_two_kinds" {
  command = plan

  variables {
    targets = { bad = { web_search = {}, knowledge_base = { arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/ABCDEFGHIJ" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_runtime_in_mcp_gateway" {
  command = plan

  variables {
    targets = { bad = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/support_agent-AbCdEfGhIj" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_lambda_in_http_gateway" {
  command = plan

  variables {
    protocol = "http"
    targets  = { bad = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", tools = { get = { description = "Get" } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_reserved_path" {
  command = plan

  variables {
    protocol = "http"
    targets  = { mcp = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/support_agent-AbCdEfGhIj" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_empty_target_description" {
  command = plan

  variables {
    targets = { bad = { description = "", web_search = {} } }
  }

  expect_failures = [var.targets]
}

run "rejects_lambda_without_tools" {
  command = plan

  variables {
    targets = { bad = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_lambda_name" {
  command = plan

  variables {
    targets = { bad = { lambda = { arn = "orders", tools = { get = { description = "Get" } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_schema_that_is_no_object" {
  command = plan

  variables {
    targets = { bad = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", tools = { get = { description = "Get", input_schema = jsonencode({ type = "string" }) } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_schema_with_enum" {
  command = plan

  variables {
    targets = { bad = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", tools = { get = { description = "Get", input_schema = jsonencode({ type = "object", properties = { size = { type = "string", enum = ["s", "m"] } } }) } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_keyword_deep_in_schema" {
  command = plan

  variables {
    targets = { bad = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", tools = { get = { description = "Get", input_schema = jsonencode({ type = "object", properties = { a = { type = "object", properties = { b = { type = "object", properties = { c = { type = "number", minimum = 1 } } } } } } }) } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_required_without_property" {
  command = plan

  variables {
    targets = { bad = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", tools = { get = { description = "Get", output_schema = jsonencode({ type = "object", required = ["id"] }) } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_openapi_with_two_sources" {
  command = plan

  variables {
    targets = { bad = { openapi = { schema = "{}", s3 = { uri = "s3://schemas-bucket/api.json" } }, login = { type = "none" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_smithy_with_whole_service" {
  command = plan

  variables {
    targets = { bad = { smithy = { schema = "{}", actions = ["dynamodb:*"], resources = ["*"] } } }
  }

  expect_failures = [var.targets]
}

run "rejects_api_gateway_method" {
  command = plan

  variables {
    targets = { bad = { api_gateway = { rest_api_id = "a1b2c3d4e5", stage = "prod", methods = { "/pets" = ["ANY"] } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_tool_name_with_wildcard" {
  command = plan

  variables {
    targets = { bad = { api_gateway = { rest_api_id = "a1b2c3d4e5", stage = "prod", methods = { "/pets/*" = ["GET"] }, tool_names = { pets = { path = "/pets/*", method = "GET" } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_plain_http_server" {
  command = plan

  variables {
    targets = { bad = { mcp_server = { url = "http://mcp.example.com" }, login = { type = "none" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_live_list_with_schema" {
  command = plan

  variables {
    targets = { bad = { mcp_server = { url = "https://mcp.example.com", live_list = true, tool_schema = "{}" }, login = { type = "none" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_live_list_with_search" {
  command = plan

  variables {
    mcp     = { tool_search = true }
    targets = { bad = { mcp_server = { url = "https://mcp.example.com", live_list = true }, login = { type = "none" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_knowledge_base_results" {
  command = plan

  variables {
    targets = { bad = { knowledge_base = { arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/ABCDEFGHIJ", results = 101 } } }
  }

  expect_failures = [var.targets]
}

run "rejects_web_search_domain" {
  command = plan

  variables {
    targets = { bad = { web_search = { exclude_domains = ["https://example.com"] } } }
  }

  expect_failures = [var.targets]
}

run "rejects_runtime_endpoint_arn" {
  command = plan

  variables {
    protocol = "http"
    targets  = { bad = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/support_agent-AbCdEfGhIj/runtime-endpoint/DEFAULT" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_bad_s3_uri" {
  command = plan

  variables {
    targets = { bad = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", s3 = { uri = "https://bucket/file.json" } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_login_that_does_not_fit" {
  command = plan

  variables {
    api_keys = { shop = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/api-AbCdEf" } }
    targets  = { bad = { web_search = {}, login = { type = "api_key", label = "shop" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_unknown_login_label" {
  command = plan

  variables {
    targets = { bad = { mcp_server = { url = "https://mcp.example.com" }, login = { type = "api_key", label = "shop" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_label_without_login" {
  command = plan

  variables {
    targets = { bad = { mcp_server = { url = "https://mcp.example.com" }, login = { type = "none", label = "shop" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_role_login_without_service" {
  command = plan

  variables {
    targets = { bad = { mcp_server = { url = "https://mcp.example.com" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_service_with_other_login" {
  command = plan

  variables {
    targets = { bad = { mcp_server = { url = "https://mcp.example.com" }, login = { type = "none", service = "lambda" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_role_login_without_resources" {
  command = plan

  variables {
    targets = { bad = { mcp_server = { url = "https://mcp.example.com" }, login = { service = "bedrock-agentcore" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_smithy_without_rights" {
  command = plan

  variables {
    targets = { bad = { smithy = { schema = "{}" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_foreign_resource" {
  command = plan

  variables {
    targets = { bad = { mcp_server = { url = "https://mcp.example.com" }, login = { service = "s3", resource_arns = ["arn:aws:s3:::bucket"] } } }
  }

  expect_failures = [var.targets]
}

run "rejects_header_and_query" {
  command = plan

  variables {
    api_keys = { shop = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/api-AbCdEf" } }
    targets  = { bad = { mcp_server = { url = "https://mcp.example.com" }, login = { type = "api_key", label = "shop", header = "x-api-key", query = "key" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_code_without_return_url" {
  command = plan

  variables {
    oauth_clients = { shop = { client_id = "app", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/api-AbCdEf", discovery_url = "https://login.example.com/.well-known/openid-configuration" } }
    targets       = { bad = { mcp_server = { url = "https://mcp.example.com" }, login = { type = "oauth", label = "shop", grant = "authorization_code" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_live_list_with_code" {
  command = plan

  variables {
    oauth_clients = { shop = { client_id = "app", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/api-AbCdEf", discovery_url = "https://login.example.com/.well-known/openid-configuration" } }
    targets       = { bad = { mcp_server = { url = "https://mcp.example.com", live_list = true }, login = { type = "oauth", label = "shop", grant = "authorization_code", return_url = "https://app.example.com/done" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_token_exchange_with_iam" {
  command = plan

  variables {
    oauth_clients = { shop = { client_id = "app", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/api-AbCdEf", discovery_url = "https://login.example.com/.well-known/openid-configuration" } }
    targets       = { bad = { mcp_server = { url = "https://mcp.example.com" }, login = { type = "oauth", label = "shop", grant = "token_exchange" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_token_login_with_iam" {
  command = plan

  variables {
    protocol = "http"
    targets  = { bad = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/support_agent-AbCdEfGhIj" }, login = { type = "token" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_caller_login_with_jwt" {
  command = plan

  variables {
    protocol   = "http"
    authorizer = "jwt"
    jwt        = { discovery_url = "https://login.example.com/.well-known/openid-configuration", clients = ["app"] }
    targets    = { bad = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/support_agent-AbCdEfGhIj" }, login = { type = "caller" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_forwarded_login_header" {
  command = plan

  variables {
    targets = { bad = { mcp_server = { url = "https://mcp.example.com" }, login = { type = "none" }, forward = { request_headers = ["Authorization"] } } }
  }

  expect_failures = [var.targets]
}

run "rejects_private_network_for_web_search" {
  command = plan

  variables {
    targets = { bad = { web_search = {}, private_network = { resource_configuration_arn = "arn:aws:vpc-lattice:us-east-1:111122223333:resourceconfiguration/rcfg-0a1b2c3d4e5f60001" } } }
  }

  expect_failures = [var.targets]
}

run "rejects_private_network_without_group" {
  command = plan

  variables {
    targets = { bad = { mcp_server = { url = "https://mcp.example.com" }, login = { type = "none" }, private_network = { vpc_id = "vpc-0a1b2c3d4e5f60001", subnet_ids = ["subnet-0a1b2c3d4e5f60001"] } } }
  }

  expect_failures = [var.targets]
}

run "rejects_api_key_label" {
  command = plan

  variables {
    api_keys = { "shop key" = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/api-AbCdEf" } }
  }

  expect_failures = [var.api_keys]
}

run "rejects_api_key_value" {
  command = plan

  variables {
    api_keys = { shop = { secret_arn = "my-key" } }
  }

  expect_failures = [var.api_keys]
}

run "rejects_oauth_label" {
  command = plan

  variables {
    oauth_clients = { "shop key" = { client_id = "app", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/api-AbCdEf", discovery_url = "https://login.example.com/.well-known/openid-configuration" } }
  }

  expect_failures = [var.oauth_clients]
}

run "rejects_client_secret_value" {
  command = plan

  variables {
    oauth_clients = { shop = { client_id = "app", secret_arn = "my-value", discovery_url = "https://login.example.com/.well-known/openid-configuration" } }
  }

  expect_failures = [var.oauth_clients]
}

run "rejects_oauth_without_address" {
  command = plan

  variables {
    oauth_clients = { shop = { client_id = "app", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/api-AbCdEf" } }
  }

  expect_failures = [var.oauth_clients]
}

run "rejects_actor_scopes_without_token" {
  command = plan

  variables {
    oauth_clients = { shop = { client_id = "app", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/api-AbCdEf", discovery_url = "https://login.example.com/.well-known/openid-configuration", token_exchange = { actor_scopes = ["read"] } } }
  }

  expect_failures = [var.oauth_clients]
}

run "rejects_policy_label" {
  command = plan

  variables {
    policies = { "allow-all" = "permit(principal, action, resource is AgentCore::Gateway);" }
  }

  expect_failures = [var.policies]
}

run "rejects_text_that_is_no_policy" {
  command = plan

  variables {
    policies = { all = "everyone may do everything in this place" }
  }

  expect_failures = [var.policies]
}

run "rejects_guardrail_policy" {
  command = plan

  variables {
    policies = { mask = "forbid(principal, action, resource) when guardrails { BedrockGuardrails::ContentFilter([context.input.text]).count() > 0 };" }
  }

  expect_failures = [var.policies]
}

run "rejects_bad_policy_mode" {
  command = plan

  variables {
    policy_mode = "ON"
  }

  expect_failures = [var.policy_mode]
}

run "rejects_enforcing_nothing" {
  command = plan

  variables {
    policy_mode = "ENFORCE"
  }

  expect_failures = [var.policy_mode]
}

run "rejects_enforcing_only_forbid" {
  command = plan

  variables {
    policy_mode = "ENFORCE"
    policies    = { stop = "forbid(principal, action, resource is AgentCore::Gateway);" }
  }

  expect_failures = [var.policy_mode]
}

run "rejects_bad_policy_checks" {
  command = plan

  variables {
    policy_checks = "all"
  }

  expect_failures = [var.policy_checks]
}

run "rejects_rules_with_mcp" {
  command = plan

  variables {
    targets = { blue = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", tools = { get = { description = "Get" } } } } }
    rules   = { all = { priority = 1, target = "blue" } }
  }

  expect_failures = [var.rules]
}

run "rejects_same_priority" {
  command = plan

  variables {
    protocol = "http"
    targets  = { blue = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/support_agent-AbCdEfGhIj" } }, green = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/support_agent-AbCdEfGhIj" } } }
    rules    = { a = { priority = 1, target = "blue" }, b = { priority = 1, target = "green" } }
  }

  expect_failures = [var.rules]
}

run "rejects_rule_to_unknown_target" {
  command = plan

  variables {
    protocol = "http"
    targets  = { blue = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/support_agent-AbCdEfGhIj" } }, green = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/support_agent-AbCdEfGhIj" } } }
    rules    = { a = { priority = 1, target = "red" } }
  }

  expect_failures = [var.rules]
}

run "rejects_weights" {
  command = plan

  variables {
    protocol = "http"
    targets  = { blue = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/support_agent-AbCdEfGhIj" } }, green = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/support_agent-AbCdEfGhIj" } } }
    rules    = { a = { priority = 1, split = { blue = 90, green = 20 } } }
  }

  expect_failures = [var.rules]
}

run "rejects_rule_principal" {
  command = plan

  variables {
    protocol = "http"
    targets  = { blue = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/support_agent-AbCdEfGhIj" } }, green = { runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:runtime/support_agent-AbCdEfGhIj" } } }
    rules    = { a = { priority = 1, target = "blue", principals = ["111122223333"] } }
  }

  expect_failures = [var.rules]
}

run "rejects_rate_limit_label" {
  command = plan

  variables {
    rate_limits = { "a b" = { by = ["target"], limits = [{ requests_per_second = 1 }] } }
  }

  expect_failures = [var.rate_limits]
}

run "rejects_rate_limit_key" {
  command = plan

  variables {
    rate_limits = { all = { by = ["header"], limits = [{ requests_per_second = 1 }] } }
  }

  expect_failures = [var.rate_limits]
}

run "rejects_claim_with_iam" {
  command = plan

  variables {
    rate_limits = { all = { by = ["$.context.jwt.team"], limits = [{ requests_per_second = 1 }] } }
  }

  expect_failures = [var.rate_limits]
}

run "rejects_two_rate_limits_of_one_kind" {
  command = plan

  variables {
    rate_limits = { first = { by = ["target"], limits = [{ requests_per_second = 1 }] }, second = { by = ["target"], limits = [{ requests_per_second = 2 }] } }
  }

  expect_failures = [var.rate_limits]
}

run "rejects_rate_limit_without_number" {
  command = plan

  variables {
    rate_limits = { all = { by = ["target"], limits = [{}] } }
  }

  expect_failures = [var.rate_limits]
}

run "rejects_value_after_wildcard" {
  command = plan

  variables {
    rate_limits = { all = { by = ["target", "tool"], limits = [{ match = { tool = "a" }, requests_per_second = 1 }] } }
  }

  expect_failures = [var.rate_limits]
}

run "rejects_tool_without_target" {
  command = plan

  variables {
    rate_limits = { all = { by = ["tool"], limits = [{ match = { tool = "refund_order" }, requests_per_second = 0 }] } }
  }

  expect_failures = [var.rate_limits]
}

run "rejects_tool_of_unknown_target" {
  command = plan

  variables {
    rate_limits = { all = { by = ["tool"], limits = [{ match = { tool = "orders___refund_order" }, requests_per_second = 0 }] } }
  }

  expect_failures = [var.rate_limits]
}

run "accepts_the_search_tool" {
  command = plan

  variables {
    mcp         = { tool_search = true }
    rate_limits = { all = { by = ["tool"], limits = [{ match = { tool = "x_amz_bedrock_agentcore_search" }, requests_per_minute = 10 }, { match = { tool = "*" }, requests_per_minute = 100 }] } }
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.rate_limit) == 1
    error_message = "The search of AWS has no target in its name."
  }
}

run "rejects_interceptor_name" {
  command = plan

  variables {
    interceptors = { request = { function_arn = "check" } }
  }

  expect_failures = [var.interceptors]
}

run "rejects_sharing_with_jwt" {
  command = plan

  variables {
    authorizer  = "jwt"
    jwt         = { discovery_url = "https://login.example.com/.well-known/openid-configuration", clients = ["app"] }
    shared_with = { partner = { role_arn = "arn:aws:iam::444455556666:role/agent" } }
  }

  expect_failures = [var.shared_with]
}

run "rejects_sharing_with_account" {
  command = plan

  variables {
    shared_with = { partner = { role_arn = "arn:aws:iam::444455556666:root" } }
  }

  expect_failures = [var.shared_with]
}

run "rejects_sharing_with_everyone" {
  command = plan

  variables {
    shared_with = { partner = { role_arn = "*" } }
  }

  expect_failures = [var.shared_with]
}

run "rejects_encryption_off" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "rejects_key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/shop"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_missing_key" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_bad_role" {
  command = plan

  variables {
    role = { arn = "gateway-role" }
  }

  expect_failures = [var.role]
}

run "rejects_bad_policy_arn" {
  command = plan

  variables {
    managed_policy_arns = ["ReadOnlyAccess"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "rejects_policies_with_own_role" {
  command = plan

  variables {
    role                = { arn = "arn:aws:iam::111122223333:role/own" }
    managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "rejects_boundary_with_own_role" {
  command = plan

  variables {
    role                     = { arn = "arn:aws:iam::111122223333:role/own" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "rejects_retention" {
  command = plan

  variables {
    logs = { retention_in_days = 4 }
  }

  expect_failures = [var.logs]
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

run "rejects_denied_without_policies" {
  command = plan

  variables {
    alarms = { thresholds = { denied = 1 } }
  }

  expect_failures = [var.alarms]
}

run "rejects_bad_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "alarms" }
  }

  expect_failures = [var.alarms]
}

run "rejects_disabled_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { key_state = "Disabled", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "rejects_aws_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { key_state = "Enabled", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "rejects_asymmetric_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "rejects_mac_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "GENERATE_VERIFY_MAC", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "rejects_foreign_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "rejects_tool_search_in_other_region" {
  command = plan

  providers = {
    aws  = aws.china
    time = time
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    mcp         = { tool_search = true }
  }

  expect_failures = [aws_bedrockagentcore_gateway.this]
}

run "rejects_web_search_in_other_region" {
  command = plan

  providers = {
    aws  = aws.china
    time = time
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    targets     = { web = { web_search = {} } }
  }

  expect_failures = [aws_bedrockagentcore_gateway_target.this]
}

run "rejects_knowledge_base_in_other_account" {
  command = plan

  variables {
    targets = { docs = { knowledge_base = { arn = "arn:aws:bedrock:us-east-1:444455556666:knowledge-base/ABCDEFGHIJ" } } }
  }

  expect_failures = [aws_bedrockagentcore_gateway_target.this]
}

run "oauth_client_authentication_fails" {
  command = plan

  variables {
    oauth_clients = { shop = { client_id = "app", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/api-AbCdEf", discovery_url = "https://login.example.com/.well-known/openid-configuration", client_authentication = "PRIVATE_KEY_JWT" } }
  }

  expect_failures = [var.oauth_clients]
}
