variables {
  application = "shop"
  environment = "dev"
  name        = "orders"

  functions = {
    orders = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders:live" }
  }

  routes = {
    "GET /orders" = { authorizer = "none", function = "orders" }
  }

  endpoint = { type = "REGIONAL" }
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

  mock_resource "aws_api_gateway_rest_api" {
    defaults = {
      id            = "a1b2c3d4e5"
      arn           = "arn:aws:apigateway:us-east-1::/restapis/a1b2c3d4e5"
      execution_arn = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5"
    }
  }

  mock_resource "aws_api_gateway_stage" {
    defaults = {
      arn        = "arn:aws:apigateway:us-east-1::/restapis/a1b2c3d4e5/stages/live"
      invoke_url = "https://a1b2c3d4e5.execute-api.us-east-1.amazonaws.com/live"
    }
  }

  mock_resource "aws_api_gateway_domain_name" {
    defaults = {
      arn                    = "arn:aws:apigateway:us-east-1::/domainnames/api.example.com"
      domain_name_id         = "dom123"
      regional_domain_name   = "d-regional.execute-api.us-east-1.amazonaws.com"
      regional_zone_id       = "Z1REGIONAL"
      cloudfront_domain_name = "d-edge.cloudfront.net"
      cloudfront_zone_id     = "Z2EDGE"
    }
  }

  mock_resource "aws_api_gateway_client_certificate" {
    defaults = { id = "cert12", pem_encoded_certificate = "public-pem" }
  }

  mock_resource "aws_api_gateway_usage_plan" {
    defaults = { id = "plan12" }
  }

  mock_resource "aws_apigatewayv2_vpc_link" {
    defaults = { id = "link12" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/mocked" }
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

run "defaults" {
  command = apply

  assert {
    condition     = aws_api_gateway_rest_api.this.name == "shop-dev-orders" && aws_api_gateway_rest_api.this.endpoint_configuration[0].types == tolist(["REGIONAL"]) && aws_api_gateway_rest_api.this.endpoint_configuration[0].ip_address_type == "dualstack" && !aws_api_gateway_rest_api.this.disable_execute_api_endpoint && aws_api_gateway_rest_api.this.minimum_compression_size == "-1" && aws_api_gateway_rest_api.this.api_key_source == "HEADER" && aws_api_gateway_rest_api.this.put_rest_api_mode == "overwrite" && aws_api_gateway_rest_api.this.description == "REST API"
    error_message = "A Regional API with its default address."
  }

  assert {
    condition     = aws_api_gateway_rest_api.this.security_policy == "SecurityPolicy_TLS13_1_2_PFS_PQ_2025_09" && aws_api_gateway_rest_api.this.endpoint_access_mode == "STRICT" && jsondecode(aws_api_gateway_rest_api.this.body)["x-amazon-apigateway-security-policy"] == "SecurityPolicy_TLS13_1_2_PFS_PQ_2025_09" && jsondecode(aws_api_gateway_rest_api.this.body)["x-amazon-apigateway-endpoint-access-mode"] == "STRICT"
    error_message = "TLS 1.2 or newer, and the document says the same, so that an import does not reset it."
  }

  assert {
    condition     = aws_api_gateway_rest_api.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-orders", ManagedBy = "Terraform" }) && aws_api_gateway_stage.this.tags == aws_api_gateway_rest_api.this.tags
    error_message = "The governance tags must be set."
  }

  assert {
    condition = jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"].get["x-amazon-apigateway-integration"] == {
      type                = "aws_proxy"
      httpMethod          = "POST"
      uri                 = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders:live/invocations"
      passthroughBehavior = "when_no_match"
    }
    error_message = "The route must call the function."
  }

  assert {
    condition     = length(jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"].get.security) == 0 && join(",", keys(jsondecode(aws_api_gateway_rest_api.this.body).paths)) == "/orders" && join(",", keys(jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"])) == "get" && length(jsondecode(aws_api_gateway_rest_api.this.body).components.securitySchemes) == 0
    error_message = "One route, without anything else."
  }

  assert {
    condition     = aws_lambda_permission.this["orders"].function_name == "arn:aws:lambda:us-east-1:111122223333:function:orders" && aws_lambda_permission.this["orders"].qualifier == "live" && aws_lambda_permission.this["orders"].source_arn == "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/*" && aws_lambda_permission.this["orders"].principal == "apigateway.amazonaws.com" && aws_lambda_permission.this["orders"].action == "lambda:InvokeFunction" && aws_lambda_permission.this["orders"].statement_id == "shop-dev-orders-orders"
    error_message = "Only this API may call the function."
  }

  assert {
    condition     = aws_api_gateway_stage.this.stage_name == "live" && !aws_api_gateway_stage.this.cache_cluster_enabled && !aws_api_gateway_stage.this.xray_tracing_enabled && length(aws_api_gateway_stage.this.access_log_settings) == 0 && length(aws_api_gateway_stage.this.canary_settings) == 0 && aws_api_gateway_stage.this.client_certificate_id == null && aws_api_gateway_stage.this.documentation_version == null && aws_api_gateway_stage.this.deployment_id == aws_api_gateway_deployment.this.id
    error_message = "Everything that costs money is off."
  }

  assert {
    condition     = length(aws_api_gateway_method_settings.this) + length(aws_api_gateway_domain_name.this) + length(aws_api_gateway_base_path_mapping.this) + length(aws_apigatewayv2_routing_rule.this) + length(aws_api_gateway_domain_name_access_association.this) + length(aws_apigatewayv2_vpc_link.this) + length(aws_api_gateway_usage_plan.this) + length(aws_cloudcontrolapi_resource.usage_plan_key) + length(aws_wafv2_web_acl_association.this) + length(aws_api_gateway_client_certificate.this) + length(aws_api_gateway_documentation_version.this) + length(aws_api_gateway_deployment.canary) + length(module.role) + length(module.access_log_group) + length(module.execution_log_group) + length(module.execution_log_delivery) + length(output.alarm_arns) + length(data.aws_kms_key.this) == 0
    error_message = "Nothing optional may exist."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api_policy.this.policy).Statement == [{ Sid = "AllowRoutesWithoutIam", Effect = "Allow", Principal = "*", Action = "execute-api:Invoke", Resource = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/*" }] && output.invoke_policy_json == null
    error_message = "The policy is always there, so that a removed access changes it before the API is published."
  }

  assert {
    condition     = output.id == "a1b2c3d4e5" && output.arn == "arn:aws:apigateway:us-east-1::/restapis/a1b2c3d4e5" && output.execution_arn == "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5" && output.stage_arn == "arn:aws:apigateway:us-east-1::/restapis/a1b2c3d4e5/stages/live" && output.url == "https://a1b2c3d4e5.execute-api.us-east-1.amazonaws.com/live" && can(regex("^[0-9a-f]{40}$", output.version)) && aws_api_gateway_deployment.this.triggers == tomap({ version = output.version })
    error_message = "The outputs must name the API, its address and its version."
  }

  assert {
    condition     = output.domain_target == null && output.domain_zone_id == null && output.domain_arn == null && output.domain_id == null && output.role_arn == null && output.backend_certificate == null && length(output.vpc_link_ids) == 0
    error_message = "Outputs of optional parts must be empty."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                     = null
    description              = null
    openapi                  = null
    authorizers              = null
    models                   = null
    vpc_links                = null
    cors                     = null
    gateway_responses        = null
    access                   = null
    domain                   = null
    stage_name               = null
    stage_variables          = null
    canary                   = null
    throttling               = null
    cache                    = null
    usage_plans              = null
    api_key_source           = null
    binary_media_types       = null
    compress_above_bytes     = null
    documentation            = null
    backend_certificate      = null
    web_acl                  = null
    xray_tracing             = null
    detailed_metrics         = null
    role                     = null
    managed_policy_arns      = null
    permissions_boundary_arn = null
    encryption               = null
    kms_key_arn              = null
    access_logs              = null
    execution_logs           = null
    alarms                   = null
  }

  assert {
    condition     = output.version == run.defaults.version && aws_api_gateway_method_settings.stage.settings[0].throttling_rate_limit == -1 && aws_api_gateway_method_settings.stage.settings[0].throttling_burst_limit == -1 && length(aws_api_gateway_stage.this.access_log_settings) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command = apply

  variables {
    functions      = { orders = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders:live", create_permission = null } }
    routes         = { "GET /orders" = { authorizer = "none", function = "orders", scopes = null, api_key_required = null, operation_name = null, description = null, parameters = null, body_model = null, cache_key_parameters = null, timeout_seconds = null, cache_seconds = null, throttling = null, stream = null, http = null, sqs = null, step_functions = null, event_bus = null, aws_service = null, mock = null } }
    endpoint       = { type = "REGIONAL", vpc_endpoints = null, ip_address_type = null, security_policy = null, strict = null }
    access         = { principals = null, organization_ids = null, ip_ranges = null, vpc_endpoint_ids = null, policy = null }
    access_logs    = { create = null, retention_in_days = null, format = null, firehose = null }
    execution_logs = { create = null, retention_in_days = null, level = null, full_messages = null }
    alarms         = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = output.version == run.defaults.version && aws_api_gateway_stage.this.stage_name == "live" && length(aws_lambda_permission.this) == 1
    error_message = "null fields must use the defaults."
  }
}

run "same_api_same_version" {
  command = apply

  variables {
    tags             = { Team = "orders", Name = "wrong" }
    description      = "Orders of the shop"
    stage_name       = "v1"
    stage_variables  = { backend = "blue" }
    throttling       = { rate = 100, burst = 50 }
    xray_tracing     = true
    detailed_metrics = true
  }

  assert {
    condition     = output.version == run.defaults.version
    error_message = "Tags, throttling, tracing and stage settings are not a new version of the API."
  }

  assert {
    condition     = aws_api_gateway_rest_api.this.tags["Team"] == "orders" && aws_api_gateway_rest_api.this.tags["Name"] == "shop-dev-orders" && aws_api_gateway_rest_api.this.description == "Orders of the shop"
    error_message = "Own tags are added and the governance tags win."
  }

  assert {
    condition     = aws_api_gateway_stage.this.stage_name == "v1" && aws_api_gateway_stage.this.variables == tomap({ backend = "blue" }) && aws_api_gateway_stage.this.xray_tracing_enabled
    error_message = "The stage settings must reach AWS."
  }

  assert {
    condition     = aws_api_gateway_method_settings.stage.method_path == "*/*" && aws_api_gateway_method_settings.stage.settings[0].throttling_rate_limit == 100 && aws_api_gateway_method_settings.stage.settings[0].throttling_burst_limit == 50 && aws_api_gateway_method_settings.stage.settings[0].metrics_enabled && aws_api_gateway_method_settings.stage.settings[0].logging_level == "OFF" && !aws_api_gateway_method_settings.stage.settings[0].caching_enabled && !aws_api_gateway_method_settings.stage.settings[0].data_trace_enabled
    error_message = "Throttling and metrics apply to all routes."
  }
}

run "other_api_other_version" {
  command = apply

  variables {
    routes = { "GET /orders" = { authorizer = "iam", function = "orders" } }
  }

  assert {
    condition     = output.version != run.defaults.version && jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"].get.security == [{ iam = [] }] && jsondecode(aws_api_gateway_rest_api.this.body).components.securitySchemes.iam == { type = "apiKey", name = "Authorization", in = "header", x-amazon-apigateway-authtype = "awsSigv4" }
    error_message = "A new authorizer is a new version."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api_policy.this.policy).Statement[0].Condition == { Null = { "aws:PrincipalArn" = "true" } } && jsondecode(output.invoke_policy_json).Statement == [{ Sid = "CallApi", Effect = "Allow", Action = ["execute-api:Invoke"], Resource = ["arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/live/GET/orders"] }]
    error_message = "A route with iam stays closed without a permission, and the output gives it."
  }
}

run "authorizers" {
  command = apply

  variables {
    functions = {
      orders = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders" }
      check  = { arn = "arn:aws:lambda:us-east-1:444455556666:function:check", create_permission = false }
    }

    authorizers = {
      staff = { jwt = {
        issuers    = [{ issuer = "https://identity.example.com/", audiences = ["api://orders"], claims = { department = "eng", email = null } }, { issuer = "https://other.example.com", audiences = ["a", "b"] }]
        algorithms = ["RS256", "ES256"]
        header     = "X-Token"
      } }
      users   = { cognito = { user_pool_arns = ["arn:aws:cognito-idp:us-east-1:444455556666:userpool/us-east-1_AbCdEfGhI"] } }
      one     = { lambda = { function = "check", cache_seconds = 300 } }
      several = { lambda = { function = "check", sources = ["header.X-Key", "querystring.token", "context.identity.sourceIp"], cache_seconds = 60 } }
      nocache = { lambda = { function = "check", sources = [] } }
    }

    routes = {
      "GET /staff"    = { authorizer = "staff", scopes = ["orders:read"], function = "orders" }
      "GET /users"    = { authorizer = "users", scopes = ["orders/read"], function = "orders", api_key_required = true }
      "GET /one"      = { authorizer = "one", function = "orders" }
      "GET /key-only" = { authorizer = "none", function = "orders", api_key_required = true }
    }
  }

  assert {
    condition = jsondecode(aws_api_gateway_rest_api.this.body).components.securitySchemes.staff == {
      type                         = "apiKey"
      name                         = "X-Token"
      in                           = "header"
      x-amazon-apigateway-authtype = "jwt"
      x-amazon-apigateway-authorizer = {
        type = "jwt"
        jwtConfiguration = {
          defaultAlgorithms = ["RS256", "ES256"]
          issuers = [
            { issuer = "https://identity.example.com/", audiences = ["api://orders"], additionalClaims = [{ claimName = "department", format = "SINGLE_STRING", required = true, expectedValues = ["eng"] }, { claimName = "email", format = "SINGLE_STRING", required = true, expectedValues = [] }] },
            { issuer = "https://other.example.com", audiences = ["a", "b"], additionalClaims = [] },
          ]
        }
      }
    }
    error_message = "The JWT authorizer must have the shape that AWS documents."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).components.securitySchemes.users == { type = "apiKey", name = "Authorization", in = "header", x-amazon-apigateway-authtype = "cognito_user_pools", x-amazon-apigateway-authorizer = { type = "cognito_user_pools", providerARNs = ["arn:aws:cognito-idp:us-east-1:444455556666:userpool/us-east-1_AbCdEfGhI"] } }
    error_message = "The Cognito authorizer must name the pool, also of another account."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).components.securitySchemes.one == { type = "apiKey", name = "Authorization", in = "header", x-amazon-apigateway-authtype = "custom", x-amazon-apigateway-authorizer = { type = "request", authorizerUri = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:444455556666:function:check/invocations", authorizerResultTtlInSeconds = 300, identitySource = "method.request.header.Authorization" } }
    error_message = "The Lambda authorizer reads one header."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).components.securitySchemes.several.name == "Unused" && jsondecode(aws_api_gateway_rest_api.this.body).components.securitySchemes.several["x-amazon-apigateway-authorizer"].identitySource == "method.request.header.X-Key, method.request.querystring.token, context.identity.sourceIp" && jsondecode(aws_api_gateway_rest_api.this.body).components.securitySchemes.several["x-amazon-apigateway-authorizer"].authorizerResultTtlInSeconds == 60 && jsondecode(aws_api_gateway_rest_api.this.body).components.securitySchemes.nocache["x-amazon-apigateway-authorizer"].authorizerResultTtlInSeconds == 0
    error_message = "Several sources are joined."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/staff"].get.security == [{ staff = ["orders:read"] }] && jsonencode(jsondecode(aws_api_gateway_rest_api.this.body).paths["/users"].get.security) == jsonencode([{ users = ["orders/read"] }, { api_key = [] }]) && jsondecode(aws_api_gateway_rest_api.this.body).paths["/key-only"].get.security == [{ api_key = [] }] && jsondecode(aws_api_gateway_rest_api.this.body).components.securitySchemes.api_key == { type = "apiKey", name = "x-api-key", in = "header" }
    error_message = "Each route names its authorizer, scopes and API key."
  }

  assert {
    condition     = join(",", keys(aws_lambda_permission.this)) == "orders" && aws_lambda_permission.this["orders"].qualifier == null
    error_message = "A function of another account gets no permission from here."
  }
}

run "requests" {
  command = apply

  variables {
    models = { Order = "{\"type\":\"object\",\"required\":[\"id\"]}" }
    cache  = { size = "1.6" }

    routes = {
      "POST /orders"     = { authorizer = "none", function = "orders", body_model = "Order", operation_name = "CreateOrder", description = "Creates an order." }
      "PUT /orders/{id}" = { authorizer = "none", function = "orders", body_model = "Order", parameters = { "header.X-Trace" = true } }
      "GET /orders/{id}" = { authorizer = "none", function = "orders", parameters = { "querystring.page" = true, "querystring.sort" = false }, cache_key_parameters = ["path.id", "querystring.page"], timeout_seconds = 0.05, cache_seconds = 3600 }
      "GET /open"        = { authorizer = "none", function = "orders", parameters = { "querystring.sort" = false }, cache_seconds = 1 }
      "GET /chat"        = { authorizer = "none", function = "orders", stream = true, timeout_seconds = 900 }
      "ANY /{proxy+}"    = { authorizer = "none", function = "orders", throttling = { rate = 1, burst = 1 } }
      "GET /"            = { authorizer = "none", function = "orders", timeout_seconds = 300, throttling = { rate = 5, burst = 2 } }
    }
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"].post.requestBody == { required = true, content = { "application/json" = { schema = { "$ref" = "#/components/schemas/Order" } }, "$default" = { schema = { "$ref" = "#/components/schemas/Order" } } } } && jsondecode(aws_api_gateway_rest_api.this.body).components.schemas.Order.required == ["id"] && jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"].post.operationId == "CreateOrder" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"].post.description == "Creates an order."
    error_message = "The body is checked with the schema, whatever content type the caller names."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"].post["x-amazon-apigateway-request-validator"] == "body" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders/{id}"].put["x-amazon-apigateway-request-validator"] == "all" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders/{id}"].get["x-amazon-apigateway-request-validator"] == "parameters" && !contains(keys(jsondecode(aws_api_gateway_rest_api.this.body).paths["/open"].get), "x-amazon-apigateway-request-validator") && jsondecode(aws_api_gateway_rest_api.this.body)["x-amazon-apigateway-request-validators"].all == { validateRequestBody = true, validateRequestParameters = true } && jsondecode(aws_api_gateway_rest_api.this.body)["x-amazon-apigateway-request-validators"].body == { validateRequestBody = true, validateRequestParameters = false } && jsondecode(aws_api_gateway_rest_api.this.body)["x-amazon-apigateway-request-validators"].parameters == { validateRequestBody = false, validateRequestParameters = true }
    error_message = "Each route checks what it names."
  }

  assert {
    condition = jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders/{id}"].get.parameters == [
      { name = "id", in = "path", required = true, schema = { type = "string" } },
      { name = "page", in = "query", required = true, schema = { type = "string" } },
      { name = "sort", in = "query", required = false, schema = { type = "string" } },
      ] && jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders/{id}"].put.parameters == [
      { name = "id", in = "path", required = true, schema = { type = "string" } },
      { name = "X-Trace", in = "header", required = true, schema = { type = "string" } },
    ]
    error_message = "Path, query and header parameters are declared."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders/{id}"].get["x-amazon-apigateway-integration"].cacheKeyParameters == ["method.request.path.id", "method.request.querystring.page"] && jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders/{id}"].get["x-amazon-apigateway-integration"].timeoutInMillis == 50 && jsondecode(aws_api_gateway_rest_api.this.body).paths["/"].get["x-amazon-apigateway-integration"].timeoutInMillis == 300000
    error_message = "Cache keys and timeouts reach the integration."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/chat"].get["x-amazon-apigateway-integration"].responseTransferMode == "STREAM" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/chat"].get["x-amazon-apigateway-integration"].uri == "arn:aws:apigateway:us-east-1:lambda:path/2021-11-15/functions/arn:aws:lambda:us-east-1:111122223333:function:orders:live/response-streaming-invocations" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/chat"].get["x-amazon-apigateway-integration"].timeoutInMillis == 900000
    error_message = "Streaming uses its own address of Lambda."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/{proxy+}"]["x-amazon-apigateway-any-method"].parameters == [{ name = "proxy", in = "path", required = true, schema = { type = "string" } }]
    error_message = "ANY has its own name in OpenAPI."
  }

  assert {
    condition     = aws_api_gateway_stage.this.cache_cluster_enabled && aws_api_gateway_stage.this.cache_cluster_size == "1.6" && !aws_api_gateway_method_settings.stage.settings[0].caching_enabled && aws_api_gateway_method_settings.stage.settings[0].throttling_rate_limit == -1 && aws_api_gateway_method_settings.stage.settings[0].throttling_burst_limit == -1
    error_message = "The cache exists, but no route uses it by itself."
  }

  assert {
    condition     = { for key, settings in aws_api_gateway_method_settings.this : key => [settings.method_path, settings.settings[0].caching_enabled, settings.settings[0].throttling_rate_limit] } == { "GET /orders/{id}" = ["orders/{id}/GET", true, -1], "GET /open" = ["open/GET", true, -1], "GET /" = ["~1/GET", false, 5], "ANY /{proxy+}" = ["{proxy+}/ANY", false, 1] }
    error_message = "Only the named routes get their own settings."
  }

  assert {
    condition     = aws_api_gateway_method_settings.this["GET /orders/{id}"].settings[0].cache_ttl_in_seconds == 3600 && aws_api_gateway_method_settings.this["GET /orders/{id}"].settings[0].cache_data_encrypted && aws_api_gateway_method_settings.this["GET /orders/{id}"].settings[0].require_authorization_for_cache_control && aws_api_gateway_method_settings.this["GET /orders/{id}"].settings[0].unauthorized_cache_control_header_strategy == "FAIL_WITH_403" && aws_api_gateway_method_settings.this["GET /"].settings[0].throttling_burst_limit == 2
    error_message = "The cache is encrypted, and callers cannot empty it."
  }
}

run "settings_inherit" {
  command = apply

  variables {
    cache      = {}
    throttling = { rate = 100, burst = 50 }
    routes     = { "GET /orders" = { authorizer = "none", function = "orders", cache_seconds = 60 } }
  }

  assert {
    condition     = aws_api_gateway_method_settings.this["GET /orders"].settings[0].throttling_rate_limit == 100 && aws_api_gateway_method_settings.this["GET /orders"].settings[0].throttling_burst_limit == 50 && aws_api_gateway_stage.this.cache_cluster_size == "0.5"
    error_message = "A route keeps the general throttling when it sets only the cache."
  }
}

run "http_backends" {
  command   = apply
  state_key = "http"

  variables {
    functions = {}

    vpc_links = {
      new = { subnet_ids = ["subnet-0a", "subnet-0b"], security_group_ids = ["sg-0a"] }
      old = { existing = { id = "abc123" } }
    }

    routes = {
      "ANY /files/{proxy+}" = { authorizer = "none", http = { url = "https://files.example.com/{proxy}", headers = { X-From = "'shop'", X-User = "context.authorizer.principalId" } } }
      "GET /private/{id}"   = { authorizer = "none", stream = true, http = { url = "https://orders.example.com:443/private", method = "POST", vpc_link = "new", load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/orders/0123456789abcdef" } }
      "GET /plain"          = { authorizer = "none", http = { url = "http://orders.internal.example.com", vpc_link = "old", load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/net/orders/0123456789abcdef" } }
    }
  }

  assert {
    condition = jsondecode(aws_api_gateway_rest_api.this.body).paths["/files/{proxy+}"]["x-amazon-apigateway-any-method"]["x-amazon-apigateway-integration"] == {
      type                = "http_proxy"
      httpMethod          = "ANY"
      uri                 = "https://files.example.com/{proxy}"
      passthroughBehavior = "when_no_match"
      connectionType      = "INTERNET"
      requestParameters   = { "integration.request.path.proxy" = "method.request.path.proxy", "integration.request.header.X-From" = "'shop'", "integration.request.header.X-User" = "context.authorizer.principalId" }
    }
    error_message = "An HTTP backend gets the path and the headers."
  }

  assert {
    condition = jsondecode(aws_api_gateway_rest_api.this.body).paths["/private/{id}"].get["x-amazon-apigateway-integration"] == {
      type                 = "http_proxy"
      httpMethod           = "POST"
      uri                  = "https://orders.example.com:443/private"
      passthroughBehavior  = "when_no_match"
      connectionType       = "VPC_LINK"
      connectionId         = "link12"
      integrationTarget    = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/orders/0123456789abcdef"
      responseTransferMode = "STREAM"
      requestParameters    = {}
    }
    error_message = "A private backend is reached through the VPC link and its load balancer."
  }

  assert {
    condition     = join(",", keys(aws_apigatewayv2_vpc_link.this)) == "new" && aws_apigatewayv2_vpc_link.this["new"].name == "shop-dev-orders-new" && aws_apigatewayv2_vpc_link.this["new"].subnet_ids == toset(["subnet-0a", "subnet-0b"]) && aws_apigatewayv2_vpc_link.this["new"].security_group_ids == toset(["sg-0a"]) && output.vpc_link_ids == tomap({ new = "link12", old = "abc123" }) && jsondecode(aws_api_gateway_rest_api.this.body).paths["/plain"].get["x-amazon-apigateway-integration"].connectionId == "abc123" && length(aws_lambda_permission.this) == 0
    error_message = "One link is made, the other one is used."
  }
}

run "http_backends_off" {
  command   = apply
  state_key = "http"

  assert {
    condition     = length(aws_apigatewayv2_vpc_link.this) == 0 && length(aws_lambda_permission.this) == 1 && aws_api_gateway_rest_api.this.id == run.http_backends.id
    error_message = "The link goes and the API stays."
  }
}

run "services" {
  command   = apply
  state_key = "services"

  variables {
    functions                = {}
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/more"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"

    routes = {
      "POST /queue"      = { authorizer = "none", sqs = { queue_arn = "arn:aws:sqs:eu-west-1:111122223333:orders", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
      "POST /fifo"       = { authorizer = "none", sqs = { queue_arn = "arn:aws:sqs:us-east-1:111122223333:orders.fifo", message_group_id = "$input.params('customer')" } }
      "POST /start"      = { authorizer = "none", step_functions = { state_machine_arn = "arn:aws:states:us-east-1:111122223333:stateMachine:orders" } }
      "POST /wait"       = { authorizer = "none", step_functions = { state_machine_arn = "arn:aws:states:us-east-1:111122223333:stateMachine:quick", wait = true, kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
      "POST /event"      = { authorizer = "none", event_bus = { arn = "arn:aws:events:us-east-1:111122223333:event-bus/shop", source = "shop.orders", detail_type = "OrderPlaced" } }
      "GET /items/{id}"  = { authorizer = "none", aws_service = { service = "s3", path = "/shop-items/{id}", method = "GET", actions = ["s3:GetObject"], resources = ["arn:aws:s3:::shop-items/*"], headers = { X-Test = "'1'" } } }
      "POST /items/{id}" = { authorizer = "none", aws_service = { service = "dynamodb", action = "PutItem", actions = ["dynamodb:PutItem"], resources = ["arn:aws:dynamodb:us-east-1:111122223333:table/items"], request_template = "{}", responses = { "2\\d{2}" = { status = 201 }, "4\\d{2}" = { status = 409, template = "exists" } } } }
      "GET /health"      = { authorizer = "none", mock = { body = "{\"ok\":true}" } }
      "GET /gone"        = { authorizer = "none", mock = { status = 410, body = "gone", content_type = "text/plain" } }
    }
  }

  assert {
    condition = jsondecode(aws_api_gateway_rest_api.this.body).paths["/queue"].post["x-amazon-apigateway-integration"] == {
      type                = "aws"
      httpMethod          = "POST"
      uri                 = "arn:aws:apigateway:eu-west-1:sqs:path/111122223333/orders"
      credentials         = "arn:aws:iam::111122223333:role/mocked"
      passthroughBehavior = "never"
      requestTemplates    = { "application/json" = "Action=SendMessage&MessageBody=$util.urlEncode($input.body)" }
      requestParameters   = { "integration.request.header.Content-Type" = "'application/x-www-form-urlencoded'" }
      responses = {
        "2\\d{2}" = { statusCode = "202", responseParameters = {}, responseTemplates = { "application/json" = "{\"requestId\":\"$context.requestId\"}" } }
        default   = { statusCode = "500", responseParameters = {}, responseTemplates = { "application/json" = "{\"message\":\"Internal server error\"}" } }
      }
    }
    error_message = "The body goes to the queue, and errors of AWS stay inside."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/fifo"].post["x-amazon-apigateway-integration"].requestTemplates["application/json"] == "Action=SendMessage&MessageBody=$util.urlEncode($input.body)&MessageGroupId=$util.urlEncode(\"$input.params('customer')\")&MessageDeduplicationId=$context.requestId"
    error_message = "A FIFO queue gets a group and an ID against duplicates."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/start"].post["x-amazon-apigateway-integration"].uri == "arn:aws:apigateway:us-east-1:states:action/StartExecution" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/start"].post["x-amazon-apigateway-integration"].requestTemplates["application/json"] == "{\"stateMachineArn\":\"arn:aws:states:us-east-1:111122223333:stateMachine:orders\",\"input\":\"$util.escapeJavaScript($input.json('$')).replaceAll(\"\\\\'\",\"'\")\"}" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/start"].post["x-amazon-apigateway-integration"].responses["2\\d{2}"].statusCode == "202"
    error_message = "The state machine starts with the body."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/wait"].post["x-amazon-apigateway-integration"].uri == "arn:aws:apigateway:us-east-1:states:action/StartSyncExecution" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/wait"].post["x-amazon-apigateway-integration"].responses["2\\d{2}"].statusCode == "200" && strcontains(jsondecode(aws_api_gateway_rest_api.this.body).paths["/wait"].post["x-amazon-apigateway-integration"].responses["2\\d{2}"].responseTemplates["application/json"], "$input.path('$.output')")
    error_message = "With wait the caller gets the result."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/event"].post["x-amazon-apigateway-integration"].uri == "arn:aws:apigateway:us-east-1:events:action/PutEvents" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/event"].post["x-amazon-apigateway-integration"].requestParameters == { "integration.request.header.X-Amz-Target" = "'AWSEvents.PutEvents'", "integration.request.header.Content-Type" = "'application/x-amz-json-1.1'" } && strcontains(jsondecode(aws_api_gateway_rest_api.this.body).paths["/event"].post["x-amazon-apigateway-integration"].requestTemplates["application/json"], "\"EventBusName\":\"arn:aws:events:us-east-1:111122223333:event-bus/shop\",\"Source\":\"shop.orders\",\"DetailType\":\"OrderPlaced\"") && strcontains(jsondecode(aws_api_gateway_rest_api.this.body).paths["/event"].post["x-amazon-apigateway-integration"].responses["2\\d{2}"].responseTemplates["application/json"], "FailedEntryCount")
    error_message = "The body becomes an event, and a refused event is an error."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/items/{id}"].get["x-amazon-apigateway-integration"].uri == "arn:aws:apigateway:us-east-1:s3:path/shop-items/{id}" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/items/{id}"].get["x-amazon-apigateway-integration"].requestParameters == { "integration.request.path.id" = "method.request.path.id", "integration.request.header.X-Test" = "'1'" } && jsondecode(aws_api_gateway_rest_api.this.body).paths["/items/{id}"].get["x-amazon-apigateway-integration"].passthroughBehavior == "when_no_match" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/items/{id}"].get["x-amazon-apigateway-integration"].httpMethod == "GET" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/items/{id}"].get["x-amazon-apigateway-integration"].responses["2\\d{2}"].responseTemplates["application/json"] == "$input.json('$')"
    error_message = "Any other service works with its path."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/items/{id}"].post["x-amazon-apigateway-integration"].uri == "arn:aws:apigateway:us-east-1:dynamodb:action/PutItem" && { for pattern, answer in jsondecode(aws_api_gateway_rest_api.this.body).paths["/items/{id}"].post["x-amazon-apigateway-integration"].responses : pattern => answer.statusCode } == { "2\\d{2}" = "201", "4\\d{2}" = "409", default = "500" } && join(",", keys(jsondecode(aws_api_gateway_rest_api.this.body).paths["/items/{id}"].post.responses)) == "201,409,500"
    error_message = "Own answers replace the default ones, and each status is declared."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/health"].get["x-amazon-apigateway-integration"] == { type = "mock", passthroughBehavior = "never", contentHandling = "CONVERT_TO_TEXT", requestTemplates = { "application/json" = "{\"statusCode\": 200}" }, responses = { default = { contentHandling = "CONVERT_TO_TEXT", statusCode = "200", responseParameters = {}, responseTemplates = { "application/json" = "{\"ok\":true}" } } } } && jsondecode(aws_api_gateway_rest_api.this.body).paths["/gone"].get["x-amazon-apigateway-integration"].responses.default == { contentHandling = "CONVERT_TO_TEXT", statusCode = "410", responseParameters = {}, responseTemplates = { "text/plain" = "gone" } }
    error_message = "A mock answers by itself, with text also when files are on."
  }

  assert {
    condition = jsonencode({ for sid, statement in merge(local.role_statements, local.key_statements, local.service_statements) : sid => [statement.actions, statement.resources] }) == jsonencode({
      SendMessages        = [["sqs:SendMessage"], ["arn:aws:sqs:us-east-1:111122223333:orders.fifo", "arn:aws:sqs:eu-west-1:111122223333:orders"]]
      StartExecutions     = [["states:StartExecution"], ["arn:aws:states:us-east-1:111122223333:stateMachine:orders"]]
      StartSyncExecutions = [["states:StartSyncExecution"], ["arn:aws:states:us-east-1:111122223333:stateMachine:quick"]]
      PutEvents           = [["events:PutEvents"], ["arn:aws:events:us-east-1:111122223333:event-bus/shop"]]
      UseQueueKeys        = [["kms:Decrypt", "kms:GenerateDataKey"], ["arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"]]
      UseStateMachineKeys = [["kms:Decrypt"], ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"]]
      Service1            = [["s3:GetObject"], ["arn:aws:s3:::shop-items/*"]]
      Service2            = [["dynamodb:PutItem"], ["arn:aws:dynamodb:us-east-1:111122223333:table/items"]]
    })
    error_message = "The role may do only what the routes need."
  }

  assert {
    condition     = local.key_statements.UseQueueKeys.conditions == [{ test = "StringLike", variable = "kms:ViaService", values = ["sqs.*.amazonaws.com"] }] && startswith(module.role[0].name, "shop-dev-orders-rest-integration-us-east-1") && output.role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "Keys work only through their service, and the role has the name of the standard."
  }
}

run "services_own_role" {
  command   = apply
  state_key = "services"

  variables {
    role   = { arn = "arn:aws:iam::111122223333:role/mine" }
    routes = { "POST /queue" = { authorizer = "none", sqs = { queue_arn = "arn:aws:sqs:us-east-1:111122223333:orders" } } }
  }

  assert {
    condition     = length(module.role) == 0 && output.role_arn == "arn:aws:iam::111122223333:role/mine" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/queue"].post["x-amazon-apigateway-integration"].credentials == "arn:aws:iam::111122223333:role/mine"
    error_message = "An own role replaces the one of the module."
  }
}

run "services_off" {
  command   = apply
  state_key = "services"

  assert {
    condition     = length(module.role) == 0 && output.role_arn == null && aws_api_gateway_rest_api.this.id == run.services.id
    error_message = "Without service routes there is no role."
  }
}

run "cors_one_origin" {
  command = apply

  variables {
    cors              = { allow_origins = ["https://app.example.com"], allow_credentials = true, allow_headers = ["Content-Type"], max_age_seconds = 86400 }
    gateway_responses = { THROTTLED = { status = 420, headers = { Retry-After = "'60'" }, template = "slow" }, DEFAULT_5XX = {} }

    routes = {
      "GET /orders"     = { authorizer = "none", function = "orders" }
      "POST /orders"    = { authorizer = "none", function = "orders" }
      "ANY /all"        = { authorizer = "none", function = "orders" }
      "GET /health"     = { authorizer = "none", mock = { body = "ok" } }
      "OPTIONS /custom" = { authorizer = "none", function = "orders" }
    }
  }

  assert {
    condition = jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"].options["x-amazon-apigateway-integration"].responses.default.responseParameters == {
      "method.response.header.Access-Control-Allow-Origin"      = "'https://app.example.com'"
      "method.response.header.Access-Control-Allow-Credentials" = "'true'"
      "method.response.header.Access-Control-Allow-Headers"     = "'Content-Type'"
      "method.response.header.Access-Control-Allow-Methods"     = "'GET,POST,OPTIONS'"
      "method.response.header.Access-Control-Max-Age"           = "'86400'"
    }
    error_message = "OPTIONS names the origin and the methods of the path."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/all"].options["x-amazon-apigateway-integration"].responses.default.responseParameters["method.response.header.Access-Control-Allow-Methods"] == "'DELETE,GET,HEAD,PATCH,POST,PUT,OPTIONS'" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/custom"].options["x-amazon-apigateway-integration"].type == "aws_proxy" && !contains(keys(jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"].options), "security") && toset(keys(jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"].options.responses["204"].headers)) == toset(["Access-Control-Allow-Origin", "Access-Control-Allow-Credentials", "Access-Control-Allow-Headers", "Access-Control-Allow-Methods", "Access-Control-Max-Age"])
    error_message = "An own OPTIONS route stays, and OPTIONS needs no sign-in."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/health"].get["x-amazon-apigateway-integration"].responses.default.responseParameters["method.response.header.Access-Control-Allow-Origin"] == "'https://app.example.com'" && contains(keys(jsondecode(aws_api_gateway_rest_api.this.body).paths["/health"].get.responses["200"].headers), "Access-Control-Allow-Origin")
    error_message = "Own answers of the API have the header too."
  }

  assert {
    condition     = join(",", keys(jsondecode(aws_api_gateway_rest_api.this.body)["x-amazon-apigateway-gateway-responses"])) == "DEFAULT_4XX,DEFAULT_5XX,THROTTLED" && jsondecode(aws_api_gateway_rest_api.this.body)["x-amazon-apigateway-gateway-responses"].THROTTLED == { statusCode = "420", responseParameters = { "gatewayresponse.header.Access-Control-Allow-Origin" = "'https://app.example.com'", "gatewayresponse.header.Access-Control-Allow-Credentials" = "'true'", "gatewayresponse.header.Retry-After" = "'60'" }, responseTemplates = { "application/json" = "slow" } } && jsondecode(aws_api_gateway_rest_api.this.body)["x-amazon-apigateway-gateway-responses"].DEFAULT_4XX.responseTemplates["application/json"] == "{\"message\":$context.error.messageString}" && !contains(keys(jsondecode(aws_api_gateway_rest_api.this.body)["x-amazon-apigateway-gateway-responses"].DEFAULT_4XX), "statusCode")
    error_message = "Errors have the header, or a browser hides them."
  }
}

run "cors_several_origins" {
  command = apply

  variables {
    cors   = { allow_origins = ["https://a.example.com", "http://localhost:3000"], max_age_seconds = 0 }
    routes = { "GET /health" = { authorizer = "none", mock = { body = "ok" } } }
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/health"].options["x-amazon-apigateway-integration"].responses.default.responseTemplates["application/json"] == "#set($origin = $input.params(\"Origin\"))#if($origin == \"\")#set($origin = $input.params(\"origin\"))#end#set($origins = [\"https://a.example.com\",\"http://localhost:3000\"])#if($origins.contains($origin))#set($context.responseOverride.header.Access-Control-Allow-Origin = $origin)#end" && endswith(jsondecode(aws_api_gateway_rest_api.this.body).paths["/health"].get["x-amazon-apigateway-integration"].responses.default.responseTemplates["application/json"], "#endok")
    error_message = "The answer names the origin of the caller when it is on the list."
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/health"].options["x-amazon-apigateway-integration"].responses.default.responseParameters["method.response.header.Vary"] == "'Origin'" && !contains(keys(jsondecode(aws_api_gateway_rest_api.this.body).paths["/health"].options["x-amazon-apigateway-integration"].responses.default.responseParameters), "method.response.header.Access-Control-Allow-Origin") && length(jsondecode(aws_api_gateway_rest_api.this.body)["x-amazon-apigateway-gateway-responses"]) == 0
    error_message = "Several origins need Vary, and errors get no header."
  }
}

run "cors_any_origin" {
  command = apply

  variables {
    cors = { allow_origins = ["*"] }
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"].options["x-amazon-apigateway-integration"].responses.default.responseParameters["method.response.header.Access-Control-Allow-Origin"] == "'*'" && jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"].options["x-amazon-apigateway-integration"].responses.default.responseTemplates == { "application/json" = "" }
    error_message = "A star is one origin."
  }
}

run "own_document_json" {
  command = apply

  variables {
    routes            = {}
    functions         = { orders = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders" } }
    openapi           = "{\"openapi\":\"3.0.1\",\"info\":{\"title\":\"x\",\"version\":\"1\"},\"paths\":{\"/a/{id}\":{\"get\":{\"responses\":{}},\"x-amazon-apigateway-any-method\":{},\"parameters\":[]}},\"x-amazon-apigateway-gateway-responses\":{\"DEFAULT_4XX\":{\"statusCode\":400}}}"
    gateway_responses = { DEFAULT_5XX = { status = 503 } }
  }

  assert {
    condition     = join(",", keys(jsondecode(aws_api_gateway_rest_api.this.body).paths)) == "/a/{id}" && jsondecode(aws_api_gateway_rest_api.this.body).info.title == "x" && jsondecode(aws_api_gateway_rest_api.this.body)["x-amazon-apigateway-security-policy"] == "SecurityPolicy_TLS13_1_2_PFS_PQ_2025_09" && jsondecode(aws_api_gateway_rest_api.this.body)["x-amazon-apigateway-gateway-responses"].DEFAULT_4XX.statusCode == 400 && jsondecode(aws_api_gateway_rest_api.this.body)["x-amazon-apigateway-gateway-responses"].DEFAULT_5XX.statusCode == "503"
    error_message = "The document goes to AWS, with the TLS settings and the answers for errors."
  }

  assert {
    condition     = length(aws_api_gateway_method_settings.this) == 0 && length(aws_lambda_permission.this) == 1 && length(module.role) == 0 && jsondecode(aws_api_gateway_rest_api_policy.this.policy).Statement[0].Condition == { Null = { "aws:PrincipalArn" = "true" } } && jsondecode(output.invoke_policy_json).Statement[0].Resource == ["arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/live/*"]
    error_message = "Permissions work with an own document too, and its routes with iam stay closed."
  }
}

run "own_document_yaml" {
  command = apply

  variables {
    routes  = {}
    openapi = "swagger: '2.0'\ninfo: { title: x, version: '1' }\npaths:\n  /a:\n    get: { responses: {} }\n"
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api.this.body).swagger == "2.0" && !contains(keys(jsondecode(aws_api_gateway_rest_api.this.body)), "x-amazon-apigateway-gateway-responses")
    error_message = "YAML and Swagger work, and nothing is added without a need."
  }
}

run "own_document_formatting" {
  command = apply

  variables {
    routes  = {}
    openapi = "{\"swagger\":\"2.0\",\"paths\":{\"/a\":{\"get\":{\"responses\":{}}}},\"info\":{\"title\":\"x\",\"version\":\"1\"}}"
  }

  assert {
    condition     = output.version == run.own_document_yaml.version
    error_message = "Another order or format is not a new version."
  }
}

run "private" {
  command   = apply
  state_key = "private"

  variables {
    endpoint = { type = "PRIVATE", vpc_endpoints = { shop = "vpce-0b", office = "vpce-0a" }, strict = false }
    access   = { vpc_endpoint_ids = ["vpce-0c"], ip_ranges = ["10.0.0.0/8"] }
    domain   = { name = "orders.internal.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/one" }
  }

  assert {
    condition     = aws_api_gateway_rest_api.this.endpoint_configuration[0].types == tolist(["PRIVATE"]) && aws_api_gateway_rest_api.this.endpoint_configuration[0].vpc_endpoint_ids == toset(["vpce-0a", "vpce-0b"]) && aws_api_gateway_rest_api.this.disable_execute_api_endpoint && aws_api_gateway_rest_api.this.endpoint_access_mode == "BASIC" && jsondecode(aws_api_gateway_rest_api.this.body).servers[0]["x-amazon-apigateway-endpoint-configuration"].vpcEndpointIds == ["vpce-0a", "vpce-0b"]
    error_message = "The API is private and knows its VPC endpoints, also after an import."
  }

  assert {
    condition = jsondecode(aws_api_gateway_rest_api_policy.this.policy) == {
      Version = "2012-10-17"
      Statement = [
        { Sid = "AllowRoutesWithoutIam", Effect = "Allow", Principal = "*", Action = "execute-api:Invoke", Resource = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/*" },
        { Sid = "DenyOtherVpcEndpoints", Effect = "Deny", Principal = "*", Action = "execute-api:Invoke", Resource = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/*", Condition = { StringNotEquals = { "aws:SourceVpce" = ["vpce-0a", "vpce-0b", "vpce-0c"] } } },
        { Sid = "DenyOtherAddresses", Effect = "Deny", Principal = "*", Action = "execute-api:Invoke", Resource = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/*", Condition = { NotIpAddress = { "aws:VpcSourceIp" = ["10.0.0.0/8"] } } },
      ]
    }
    error_message = "Only the given VPC endpoints and addresses get in."
  }

  assert {
    condition     = aws_api_gateway_domain_name.this[0].certificate_arn == "arn:aws:acm:us-east-1:111122223333:certificate/one" && aws_api_gateway_domain_name.this[0].regional_certificate_arn == null && aws_api_gateway_domain_name.this[0].endpoint_configuration[0].types == tolist(["PRIVATE"]) && jsondecode(aws_api_gateway_domain_name.this[0].policy).Statement[1].Condition.StringNotEquals["aws:SourceVpce"] == ["vpce-0a", "vpce-0b", "vpce-0c"] && jsondecode(aws_api_gateway_domain_name.this[0].policy).Statement[0].Resource == "execute-api:/*" && aws_api_gateway_base_path_mapping.this[0].domain_name_id == "dom123"
    error_message = "The private domain has the same limit."
  }

  assert {
    condition     = { for label, link in aws_api_gateway_domain_name_access_association.this : label => link.access_association_source } == { shop = "vpce-0b", office = "vpce-0a" } && aws_api_gateway_domain_name_access_association.this["shop"].access_association_source_type == "VPCE" && aws_api_gateway_domain_name_access_association.this["shop"].domain_name_arn == output.domain_arn && output.domain_id == "dom123" && output.domain_target == null && output.domain_zone_id == null && output.url == "https://orders.internal.example.com"
    error_message = "Each own VPC endpoint is connected with the domain."
  }
}

run "private_existing_domain" {
  command = apply

  variables {
    endpoint = { type = "PRIVATE", vpc_endpoints = { shop = "vpce-0b" } }
    domain   = { name = "orders.internal.example.com", create = false, id = "dom999", base_path = "returns" }
  }

  assert {
    condition     = length(aws_api_gateway_domain_name.this) == 0 && length(aws_api_gateway_domain_name_access_association.this) == 0 && aws_api_gateway_base_path_mapping.this[0].domain_name_id == "dom999" && aws_api_gateway_base_path_mapping.this[0].domain_name == "orders.internal.example.com" && aws_api_gateway_base_path_mapping.this[0].base_path == "returns" && output.domain_arn == null
    error_message = "A second API uses the domain of the first one."
  }
}

run "access" {
  command   = apply
  state_key = "access"

  variables {
    access = { principals = ["444455556666", "arn:aws:iam::777788889999:role/caller"], organization_ids = ["o-f6g7h8i9j0", "o-a1b2c3d4e5"], ip_ranges = ["203.0.113.0/24", "2001:db8::/32"] }
  }

  assert {
    condition = jsondecode(aws_api_gateway_rest_api_policy.this.policy).Statement == [
      { Sid = "AllowRoutesWithoutIam", Effect = "Allow", Principal = "*", Action = "execute-api:Invoke", Resource = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/*" },
      { Sid = "AllowPrincipals", Effect = "Allow", Principal = { AWS = ["arn:aws:iam::444455556666:root", "arn:aws:iam::777788889999:role/caller"] }, Action = "execute-api:Invoke", Resource = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/*" },
      { Sid = "AllowOrganizations", Effect = "Allow", Principal = { AWS = "*" }, Action = "execute-api:Invoke", Resource = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/*", Condition = { StringEquals = { "aws:PrincipalOrgID" = ["o-a1b2c3d4e5", "o-f6g7h8i9j0"] }, StringNotEquals = { "aws:PrincipalAccount" = "111122223333" } } },
      { Sid = "DenyOtherAddresses", Effect = "Deny", Principal = "*", Action = "execute-api:Invoke", Resource = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/*", Condition = { NotIpAddress = { "aws:SourceIp" = ["203.0.113.0/24", "2001:db8::/32"] } } },
    ]
    error_message = "The policy names exactly the given accounts, organization and addresses, and opens nothing for roles of the own account."
  }

  assert {
    condition     = output.version != run.defaults.version
    error_message = "AWS uses a new policy only after a new deployment."
  }
}

run "access_off" {
  command   = apply
  state_key = "access"

  assert {
    condition     = length(jsondecode(aws_api_gateway_rest_api_policy.this.policy).Statement) == 1 && aws_api_gateway_deployment.this.triggers == tomap({ version = run.defaults.version }) && aws_api_gateway_rest_api.this.id == run.access.id
    error_message = "Without access the policy is open again, and a new deployment publishes it."
  }
}

run "access_own_policy" {
  command = apply

  variables {
    access = { policy = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"execute-api:Invoke\",\"Resource\":\"execute-api:/live/GET/orders\"}]}" } }
  }

  assert {
    condition     = jsondecode(aws_api_gateway_rest_api_policy.this.policy).Statement[0].Resource == "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/live/GET/orders" && length(jsondecode(aws_api_gateway_rest_api_policy.this.policy).Statement) == 1
    error_message = "An own policy replaces ours, and execute-api:/ becomes the ARN of the API."
  }
}

run "domain" {
  command   = apply
  state_key = "domain"

  variables {
    domain = { name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/one", base_path = "orders" }
  }

  assert {
    condition     = aws_api_gateway_domain_name.this[0].domain_name == "api.example.com" && aws_api_gateway_domain_name.this[0].regional_certificate_arn == "arn:aws:acm:us-east-1:111122223333:certificate/one" && aws_api_gateway_domain_name.this[0].certificate_arn == null && aws_api_gateway_domain_name.this[0].security_policy == "SecurityPolicy_TLS13_1_2_PFS_PQ_2025_09" && aws_api_gateway_domain_name.this[0].endpoint_access_mode == "STRICT" && aws_api_gateway_domain_name.this[0].routing_mode == "BASE_PATH_MAPPING_ONLY" && aws_api_gateway_domain_name.this[0].policy == null && length(aws_api_gateway_domain_name.this[0].mutual_tls_authentication) == 0 && aws_api_gateway_domain_name.this[0].endpoint_configuration[0].ip_address_type == "dualstack"
    error_message = "The domain has the newest TLS policy."
  }

  assert {
    condition     = aws_api_gateway_rest_api.this.disable_execute_api_endpoint && aws_api_gateway_base_path_mapping.this[0].base_path == "orders" && aws_api_gateway_base_path_mapping.this[0].stage_name == "live" && aws_api_gateway_base_path_mapping.this[0].domain_name_id == null && length(aws_apigatewayv2_routing_rule.this) == 0
    error_message = "The default address is off, and the API is below its path."
  }

  assert {
    condition     = output.url == "https://api.example.com/orders" && output.domain_target == "d-regional.execute-api.us-east-1.amazonaws.com" && output.domain_zone_id == "Z1REGIONAL" && output.domain_arn == "arn:aws:apigateway:us-east-1::/domainnames/api.example.com" && output.domain_id == null
    error_message = "The outputs name the address and the DNS target."
  }
}

run "domain_off" {
  command   = apply
  state_key = "domain"

  assert {
    condition     = length(aws_api_gateway_domain_name.this) == 0 && length(aws_api_gateway_base_path_mapping.this) == 0 && !aws_api_gateway_rest_api.this.disable_execute_api_endpoint && aws_api_gateway_rest_api.this.id == run.domain.id
    error_message = "Without the domain the default address is back."
  }
}

run "domain_mutual_tls" {
  command = apply

  variables {
    domain = {
      name                      = "api.example.com"
      certificate_arn           = "arn:aws:acm:us-east-1:111122223333:certificate/one"
      ownership_certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/two"
      other_routing_rules       = true
      mutual_tls                = { truststore_uri = "s3://shop-trust/ca.pem", truststore_version = "v1" }
    }
  }

  assert {
    condition     = aws_api_gateway_domain_name.this[0].security_policy == "TLS_1_2" && aws_api_gateway_domain_name.this[0].endpoint_access_mode == null && aws_api_gateway_domain_name.this[0].mutual_tls_authentication[0].truststore_uri == "s3://shop-trust/ca.pem" && aws_api_gateway_domain_name.this[0].mutual_tls_authentication[0].truststore_version == "v1" && aws_api_gateway_domain_name.this[0].ownership_verification_certificate_arn == "arn:aws:acm:us-east-1:111122223333:certificate/two" && aws_api_gateway_domain_name.this[0].routing_mode == "ROUTING_RULE_THEN_BASE_PATH_MAPPING"
    error_message = "Mutual TLS works only with TLS_1_2."
  }

  assert {
    condition     = aws_api_gateway_rest_api.this.disable_execute_api_endpoint && aws_api_gateway_base_path_mapping.this[0].base_path == null && output.url == "https://api.example.com"
    error_message = "Nobody can go around the certificate check."
  }
}

run "domain_rules" {
  command = apply

  variables {
    domain = {
      name                  = "api.example.com"
      keep_default_endpoint = true
      create                = false
      rules = {
        beta  = { priority = 10, base_path = "v1/orders", headers = { x-version = "beta*", x-team = "shop" } }
        path  = { priority = 1000000, base_path = "v2/orders", strip_base_path = false }
        heads = { priority = 1, headers = { x-version = "alpha" } }
      }
    }
  }

  assert {
    condition     = length(aws_api_gateway_domain_name.this) == 0 && length(aws_api_gateway_base_path_mapping.this) == 0 && { for label, rule in aws_apigatewayv2_routing_rule.this : label => [rule.priority, length(rule.condition), rule.action[0].invoke_api[0].strip_base_path] } == { beta = [10, 3, true], path = [1000000, 1, false], heads = [1, 1, true] }
    error_message = "Rules replace the path of the API on a domain of another call."
  }

  assert {
    condition     = tolist(aws_apigatewayv2_routing_rule.this["path"].condition[0].match_base_paths[0].any_of) == tolist(["v2/orders"]) && aws_apigatewayv2_routing_rule.this["heads"].condition[0].match_headers[0].any_of[0].header == "x-version" && aws_apigatewayv2_routing_rule.this["heads"].condition[0].match_headers[0].any_of[0].value_glob == "alpha" && aws_apigatewayv2_routing_rule.this["heads"].action[0].invoke_api[0].stage == "live"
    error_message = "Rules match paths and headers."
  }

  assert {
    condition     = !aws_api_gateway_rest_api.this.disable_execute_api_endpoint && output.url == "https://a1b2c3d4e5.execute-api.us-east-1.amazonaws.com/live"
    error_message = "The default address stays on when asked."
  }
}

run "domain_rules_and_path" {
  command = apply

  variables {
    domain = { name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/one", base_path = "", rules = { beta = { priority = 10, headers = { x-version = "beta" } } } }
  }

  assert {
    condition     = aws_api_gateway_domain_name.this[0].routing_mode == "ROUTING_RULE_THEN_BASE_PATH_MAPPING" && length(aws_api_gateway_base_path_mapping.this) == 1 && length(aws_apigatewayv2_routing_rule.this) == 1
    error_message = "Rules and a path work together."
  }
}

run "edge" {
  command = apply

  variables {
    endpoint = { type = "EDGE", ip_address_type = "ipv4" }
    domain   = { name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/one" }
  }

  assert {
    condition     = aws_api_gateway_rest_api.this.security_policy == "SecurityPolicy_TLS12_PFS_2025_EDGE" && aws_api_gateway_rest_api.this.endpoint_configuration[0].ip_address_type == "ipv4" && aws_api_gateway_domain_name.this[0].certificate_arn == "arn:aws:acm:us-east-1:111122223333:certificate/one" && output.domain_target == "d-edge.cloudfront.net" && output.domain_zone_id == "Z2EDGE"
    error_message = "EDGE has its own TLS policies, certificate and DNS target."
  }
}

run "tls_policy" {
  command = apply

  variables {
    endpoint = { type = "REGIONAL", security_policy = "SecurityPolicy_TLS13_1_3_2025_09" }
  }

  assert {
    condition     = aws_api_gateway_rest_api.this.security_policy == "SecurityPolicy_TLS13_1_3_2025_09"
    error_message = "Only TLS 1.3 is a choice."
  }
}

run "canary" {
  command   = apply
  state_key = "canary"

  variables {
    canary = { percent_traffic = 12.5, stable_version = "0123456789012345678901234567890123456789", variables = { backend = "green" } }
  }

  assert {
    condition     = aws_api_gateway_deployment.this.triggers["version"] == "0123456789012345678901234567890123456789" && aws_api_gateway_deployment.canary[0].triggers["version"] == output.version && aws_api_gateway_stage.this.deployment_id == aws_api_gateway_deployment.this.id && aws_api_gateway_stage.this.canary_settings[0].deployment_id == aws_api_gateway_deployment.canary[0].id && aws_api_gateway_stage.this.canary_settings[0].percent_traffic == 12.5 && aws_api_gateway_stage.this.canary_settings[0].stage_variable_overrides == tomap({ backend = "green" }) && !aws_api_gateway_stage.this.canary_settings[0].use_stage_cache
    error_message = "The old version stays, and a part of the requests gets the new one."
  }
}

run "canary_off" {
  command   = apply
  state_key = "canary"

  assert {
    condition     = length(aws_api_gateway_deployment.canary) == 0 && length(aws_api_gateway_stage.this.canary_settings) == 0 && aws_api_gateway_deployment.this.triggers["version"] == output.version && aws_api_gateway_rest_api.this.id == run.canary.id
    error_message = "Without the canary everybody gets the new version."
  }
}

run "usage_plans" {
  command   = apply
  state_key = "plans"

  variables {
    api_key_source = "AUTHORIZER"

    usage_plans = {
      gold = { description = "Big customers", rate = 100, burst = 200, quota = { limit = 1000000, period = "MONTH", offset = 27 }, api_key_ids = { acme = "a1b2c3d4e5", beta = "f6g7h8i9j0" } }
      free = { quota = { limit = 1, period = "WEEK", offset = 6 } }
      open = {}
    }
  }

  assert {
    condition     = aws_api_gateway_usage_plan.this["gold"].name == "shop-dev-orders-gold" && aws_api_gateway_usage_plan.this["gold"].description == "Big customers" && one(aws_api_gateway_usage_plan.this["gold"].api_stages).api_id == "a1b2c3d4e5" && one(aws_api_gateway_usage_plan.this["gold"].api_stages).stage == "live" && aws_api_gateway_usage_plan.this["gold"].throttle_settings[0].rate_limit == 100 && aws_api_gateway_usage_plan.this["gold"].throttle_settings[0].burst_limit == 200 && aws_api_gateway_usage_plan.this["gold"].quota_settings[0].limit == 1000000 && aws_api_gateway_usage_plan.this["gold"].quota_settings[0].period == "MONTH" && aws_api_gateway_usage_plan.this["gold"].quota_settings[0].offset == 27 && aws_api_gateway_usage_plan.this["gold"].tags["Name"] == "shop-dev-orders-gold"
    error_message = "The plan has its limits."
  }

  assert {
    condition     = length(aws_api_gateway_usage_plan.this["free"].throttle_settings) == 0 && length(aws_api_gateway_usage_plan.this["open"].quota_settings) == 0 && aws_api_gateway_rest_api.this.api_key_source == "AUTHORIZER"
    error_message = "Limits are optional."
  }

  assert {
    condition     = join(",", keys(aws_cloudcontrolapi_resource.usage_plan_key)) == "gold/acme,gold/beta" && aws_cloudcontrolapi_resource.usage_plan_key["gold/acme"].type_name == "AWS::ApiGateway::UsagePlanKey" && jsondecode(aws_cloudcontrolapi_resource.usage_plan_key["gold/acme"].desired_state) == { KeyId = "a1b2c3d4e5", KeyType = "API_KEY", UsagePlanId = "plan12" }
    error_message = "Keys are connected by ID, so that their value stays out of the state."
  }
}

run "usage_plans_off" {
  command   = apply
  state_key = "plans"

  assert {
    condition     = length(aws_api_gateway_usage_plan.this) == 0 && length(aws_cloudcontrolapi_resource.usage_plan_key) == 0 && aws_api_gateway_rest_api.this.id == run.usage_plans.id
    error_message = "The plans go and the API stays."
  }
}

run "extras" {
  command   = apply
  state_key = "extras"

  variables {
    binary_media_types   = ["image/png", "*/*"]
    compress_above_bytes = 0
    documentation        = { version = "1.0.0", description = "First" }
    backend_certificate  = { create = true }
    web_acl              = { arn = "arn:aws:wafv2:us-east-1:111122223333:regional/webacl/shop/one" }
  }

  assert {
    condition     = aws_api_gateway_rest_api.this.binary_media_types == tolist(["image/png", "*/*"]) && aws_api_gateway_rest_api.this.minimum_compression_size == "0"
    error_message = "File types and compression must reach AWS."
  }

  assert {
    condition     = aws_api_gateway_documentation_version.this[0].version == "1.0.0" && aws_api_gateway_documentation_version.this[0].description == "First" && aws_api_gateway_stage.this.documentation_version == "1.0.0" && aws_api_gateway_stage.this.client_certificate_id == "cert12" && output.backend_certificate == "public-pem"
    error_message = "The stage shows the documentation and the certificate."
  }

  assert {
    condition     = aws_wafv2_web_acl_association.this[0].web_acl_arn == "arn:aws:wafv2:us-east-1:111122223333:regional/webacl/shop/one" && aws_wafv2_web_acl_association.this[0].resource_arn == "arn:aws:apigateway:us-east-1::/restapis/a1b2c3d4e5/stages/live"
    error_message = "WAF protects the stage."
  }
}

run "extras_off" {
  command   = apply
  state_key = "extras"

  assert {
    condition     = length(aws_api_gateway_documentation_version.this) + length(aws_api_gateway_client_certificate.this) + length(aws_wafv2_web_acl_association.this) == 0 && aws_api_gateway_stage.this.client_certificate_id == null && aws_api_gateway_stage.this.documentation_version == null && aws_api_gateway_rest_api.this.minimum_compression_size == "-1"
    error_message = "All of it goes again."
  }
}

run "own_backend_certificate" {
  command = apply

  variables {
    backend_certificate = { existing = { arn = "arn:aws:acm:us-east-1:111122223333:certificate/client" } }
  }

  assert {
    condition     = aws_api_gateway_stage.this.client_certificate_id == "arn:aws:acm:us-east-1:111122223333:certificate/client" && length(aws_api_gateway_client_certificate.this) == 0
    error_message = "A certificate of ACM is used by its ARN."
  }
}

run "logs" {
  command   = apply
  state_key = "logs"

  variables {
    kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    access_logs    = { create = true }
    execution_logs = { create = true, level = "INFO", full_messages = true, retention_in_days = 7 }
    routes         = { "GET /orders" = { authorizer = "none", function = "orders", throttling = { rate = 1, burst = 1 } } }
    canary         = { percent_traffic = 1, stable_version = "0123456789012345678901234567890123456789" }
  }

  assert {
    condition     = module.canary_access_log_group[0].name == "/aws/vendedlogs/api-gateway/shop-dev-orders/rest-access/Canary" && module.access_log_group[0].name == "/aws/vendedlogs/api-gateway/shop-dev-orders/rest-access" && module.access_log_group[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_api_gateway_stage.this.access_log_settings[0].destination_arn == "arn:aws:logs:us-east-1:111122223333:log-group:/mocked" && jsondecode(aws_api_gateway_stage.this.access_log_settings[0].format).requestId == "$context.requestId" && jsondecode(aws_api_gateway_stage.this.access_log_settings[0].format).extendedRequestId == "$context.extendedRequestId"
    error_message = "Access logs go to an encrypted log group."
  }

  assert {
    condition     = module.execution_log_group[0].name == "/aws/vendedlogs/api-gateway/shop-dev-orders/rest-execution" && module.execution_log_group[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && module.execution_log_delivery[0].log_source_names == tomap({ execution = "shop-dev-orders-rest-execution" })
    error_message = "Execution logs go to a log group of ours and not to the one of AWS."
  }

  assert {
    condition     = alltrue([for settings in [aws_api_gateway_method_settings.stage, aws_api_gateway_method_settings.this["GET /orders"]] : settings.settings[0].logging_level == "INFO" && settings.settings[0].data_trace_enabled])
    error_message = "All routes write logs, also those with own settings."
  }
}

run "logs_off" {
  command   = apply
  state_key = "logs"

  assert {
    condition     = length(module.access_log_group) + length(module.canary_access_log_group) + length(module.execution_log_group) + length(module.execution_log_delivery) == 0 && length(aws_api_gateway_stage.this.access_log_settings) == 0 && aws_api_gateway_rest_api.this.id == run.logs.id
    error_message = "The logs go and the API stays."
  }
}

run "logs_aws_key" {
  command = apply

  variables {
    encryption  = "aws_key"
    access_logs = { create = true, format = "$context.requestId", retention_in_days = 0 }
  }

  assert {
    condition     = length(data.aws_kms_key.this) == 0 && aws_api_gateway_stage.this.access_log_settings[0].format == "$context.requestId" && aws_api_gateway_method_settings.stage.settings[0].throttling_rate_limit == -1 && aws_api_gateway_method_settings.stage.settings[0].throttling_burst_limit == -1
    error_message = "aws_key needs no key of yours."
  }
}

run "logs_firehose" {
  command = apply

  variables {
    access_logs = { create = true, firehose = { arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/amazon-apigateway-shop" } }
  }

  assert {
    condition     = length(module.access_log_group) == 0 && aws_api_gateway_stage.this.access_log_settings[0].destination_arn == "arn:aws:firehose:us-east-1:111122223333:deliverystream/amazon-apigateway-shop"
    error_message = "Firehose needs no log group and no key."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alarms", thresholds = { latency = 1000, few_requests = 10, client_errors = 0.2 }, disabled = ["integration_latency"] }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["server_errors", "client_errors", "latency", "few_requests"]) && { for key, alarm in local.alarms : key => alarm.threshold } == { server_errors = 0.05, client_errors = 0.2, latency = 1000, few_requests = 10 }
    error_message = "Own thresholds and disabled must win."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.dimensions == { ApiName = "shop-dev-orders", Stage = "live" } && alarm.namespace == "AWS/ApiGateway"]) && local.alarms.few_requests.treat_missing_data == "breaching" && local.alarms.server_errors.treat_missing_data == "notBreaching" && local.alarms.server_errors.metric_name == "5XXError" && local.alarms.client_errors.metric_name == "4XXError" && local.alarms.latency.extended_statistic == "p90"
    error_message = "The alarms watch only this API."
  }
}

run "alarms_defaults" {
  command   = apply
  state_key = "alarms"

  variables {
    alarms = { create = true }
  }

  assert {
    condition     = { for key, alarm in local.alarms : key => alarm.threshold } == { server_errors = 0.05, client_errors = 0.05, latency = 2500, integration_latency = 2000 }
    error_message = "few_requests needs a threshold of yours."
  }
}

run "alarms_off" {
  command   = apply
  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "The alarms go again."
  }
}

run "china" {
  command = apply

  variables {
    functions   = { orders = { arn = "arn:aws-cn:lambda:cn-north-1:111122223333:function:orders" } }
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    access      = { principals = ["444455556666"] }

    execution_logs = { create = true }

    routes = {
      "GET /orders" = { authorizer = "none", function = "orders" }
      "POST /queue" = { authorizer = "none", sqs = { queue_arn = "arn:aws-cn:sqs:cn-north-1:111122223333:orders", kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
    }
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  override_module {
    target  = module.execution_log_group
    outputs = { arn = "arn:aws-cn:logs:cn-north-1:111122223333:log-group:/mocked" }
  }

  assert {
    condition     = startswith(jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"].get["x-amazon-apigateway-integration"].uri, "arn:aws-cn:apigateway:cn-north-1:lambda:path/") && startswith(jsondecode(aws_api_gateway_rest_api.this.body).paths["/queue"].post["x-amazon-apigateway-integration"].uri, "arn:aws-cn:apigateway:cn-north-1:sqs:path/") && local.policy_principals == ["arn:aws-cn:iam::444455556666:root"] && local.key_statements.UseQueueKeys.conditions[0].values == ["sqs.*.amazonaws.com.cn"]
    error_message = "ARNs must use the partition."
  }
}

run "reject_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "reject_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "reject_name" {
  command = plan

  variables {
    name = "orders-"
  }

  expect_failures = [var.name]
}

run "reject_name_length" {
  command = plan

  variables {
    name = "orders-orders-orders-orders-orders-orders"
  }

  expect_failures = [var.name]
}

run "reject_tags_count" {
  command = plan

  variables {
    tags = { for index in range(47) : "tag-${index}" => "x" }
  }

  expect_failures = [var.tags]
}

run "reject_tags_reserved" {
  command = plan

  variables {
    tags = { "AWS:x" = "x" }
  }

  expect_failures = [var.tags]
}

run "reject_description_empty" {
  command = plan

  variables {
    description = ""
  }

  expect_failures = [var.description]
}

run "reject_routes_and_openapi" {
  command = plan

  variables {
    openapi = "{\"openapi\":\"3.0.1\",\"paths\":{}}"
  }

  expect_failures = [var.routes]
}

run "reject_no_api" {
  command = plan

  variables {
    routes = {}
  }

  expect_failures = [var.routes]
}

run "reject_route_key" {
  command = plan

  variables {
    routes = { "orders" = { authorizer = "none", function = "orders" } }
  }

  expect_failures = [var.routes]
}

run "reject_route_key_slash" {
  command = plan

  variables {
    routes = { "GET /orders/" = { authorizer = "none", function = "orders" } }
  }

  expect_failures = [var.routes]
}

run "reject_route_key_proxy" {
  command = plan

  variables {
    routes = { "GET /{proxy+}/orders" = { authorizer = "none", function = "orders" } }
  }

  expect_failures = [var.routes]
}

run "reject_route_two_targets" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", function = "orders", mock = {} } }
  }

  expect_failures = [var.routes]
}

run "reject_route_no_target" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "reject_route_authorizer" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "users", function = "orders" } }
  }

  expect_failures = [var.routes]
}

run "reject_route_authorizer_null" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = null, function = "orders" } }
  }

  expect_failures = [var.routes]
}

run "reject_route_scopes_none" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", function = "orders", scopes = ["a"] } }
  }

  expect_failures = [var.routes]
}

run "reject_route_scopes_lambda" {
  command = plan

  variables {
    routes      = { "GET /orders" = { authorizer = "check", function = "orders", scopes = ["a"] } }
    authorizers = { check = { lambda = { function = "orders" } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_function" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", function = "other" } }
  }

  expect_failures = [var.routes]
}

run "reject_route_model" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", function = "orders", body_model = "Order" } }
  }

  expect_failures = [var.routes]
}

run "reject_route_parameters" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", function = "orders", parameters = { page = true } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_cache_key" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", function = "orders", cache_key_parameters = ["path.id"] } }
  }

  expect_failures = [var.routes]
}

run "reject_route_stream" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", mock = {}, stream = true } }
  }

  expect_failures = [var.routes]
}

run "reject_route_timeout_low" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", function = "orders", timeout_seconds = 0.04 } }
  }

  expect_failures = [var.routes]
}

run "reject_route_timeout_high" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", function = "orders", timeout_seconds = 301 } }
  }

  expect_failures = [var.routes]
}

run "reject_route_timeout_stream" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", function = "orders", stream = true, timeout_seconds = 901 } }
  }

  expect_failures = [var.routes]
}

run "reject_route_timeout_mock" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", mock = {}, timeout_seconds = 1 } }
  }

  expect_failures = [var.routes]
}

run "reject_route_http_plain" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", http = { url = "http://example.com" } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_http_method" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", http = { url = "https://example.com", method = "get" } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_http_link" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", http = { url = "https://example.com", vpc_link = "x", load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/x/1" } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_http_no_balancer" {
  command = plan

  variables {
    routes    = { "GET /orders" = { authorizer = "none", http = { url = "https://example.com", vpc_link = "x" } } }
    vpc_links = { x = { existing = { id = "abc123" } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_http_only_balancer" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", http = { url = "https://example.com", load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/x/1" } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_queue" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", sqs = { queue_arn = "orders" } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_fifo_without_group" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", sqs = { queue_arn = "arn:aws:sqs:us-east-1:111122223333:orders.fifo" } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_group_without_fifo" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", sqs = { queue_arn = "arn:aws:sqs:us-east-1:111122223333:orders", message_group_id = "x" } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_state_machine" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", step_functions = { state_machine_arn = "orders" } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_key_alias" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", sqs = { queue_arn = "arn:aws:sqs:us-east-1:111122223333:orders", kms_key_arn = "alias/x" } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_event_source" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", event_bus = { arn = "arn:aws:events:us-east-1:111122223333:event-bus/shop", source = "aws.shop", detail_type = "x" } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_event_bus" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", event_bus = { arn = "shop", source = "shop", detail_type = "x" } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_service_action_and_path" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", aws_service = { service = "s3", action = "x", path = "y", actions = ["s3:GetObject"], resources = ["arn:aws:s3:::x/*"] } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_service_method" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", aws_service = { service = "s3", path = "y", method = "ANY", actions = ["s3:GetObject"], resources = ["arn:aws:s3:::x/*"] } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_service_star_action" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", aws_service = { service = "s3", path = "y", actions = ["s3:*"], resources = ["arn:aws:s3:::x/*"] } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_service_star_resource" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", aws_service = { service = "s3", path = "y", actions = ["s3:GetObject"], resources = ["*"] } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_mock_status" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", mock = { status = 199 } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_service_status" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", aws_service = { service = "s3", path = "y", actions = ["s3:GetObject"], resources = ["arn:aws:s3:::x/*"], responses = { default = { status = 600 } } } } }
  }

  expect_failures = [var.routes]
}

run "reject_openapi_invalid" {
  command = plan

  variables {
    routes  = {}
    openapi = "paths: {}"
  }

  expect_failures = [var.openapi]
}

run "reject_openapi_policy" {
  command = plan

  variables {
    routes  = {}
    openapi = "{\"openapi\":\"3.0.1\",\"paths\":{},\"x-amazon-apigateway-policy\":{}}"
  }

  expect_failures = [var.openapi]
}

run "reject_openapi_with_cors" {
  command = plan

  variables {
    routes  = {}
    openapi = "{\"openapi\":\"3.0.1\",\"paths\":{}}"
    cors    = { allow_origins = ["*"] }
  }

  expect_failures = [var.openapi]
}

run "reject_function_arn" {
  command = plan

  variables {
    functions = { orders = { arn = "orders" } }
  }

  expect_failures = [var.functions]
}

run "reject_function_label" {
  command = plan

  variables {
    functions = { orders = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders" }, "a b" = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders" } }
  }

  expect_failures = [var.functions]
}

run "reject_authorizer_two_kinds" {
  command = plan

  variables {
    authorizers = { x = { cognito = { user_pool_arns = ["arn:aws:cognito-idp:us-east-1:111122223333:userpool/us-east-1_AbC"] }, lambda = { function = "orders" } } }
  }

  expect_failures = [var.authorizers]
}

run "reject_authorizer_reserved" {
  command = plan

  variables {
    authorizers = { iam = { lambda = { function = "orders" } } }
  }

  expect_failures = [var.authorizers]
}

run "reject_authorizer_issuer" {
  command = plan

  variables {
    authorizers = { x = { jwt = { issuers = [{ issuer = "http://x.example.com", audiences = ["a"] }] } } }
  }

  expect_failures = [var.authorizers]
}

run "reject_authorizer_claim" {
  command = plan

  variables {
    authorizers = { x = { jwt = { issuers = [{ issuer = "https://x.example.com", audiences = ["a"], claims = { scope = "a" } }] } } }
  }

  expect_failures = [var.authorizers]
}

run "reject_authorizer_algorithm" {
  command = plan

  variables {
    authorizers = { x = { jwt = { issuers = [{ issuer = "https://x.example.com", audiences = ["a"] }], algorithms = ["HS256"] } } }
  }

  expect_failures = [var.authorizers]
}

run "reject_authorizer_pool" {
  command = plan

  variables {
    authorizers = { x = { cognito = { user_pool_arns = ["us-east-1_AbC"] } } }
  }

  expect_failures = [var.authorizers]
}

run "reject_authorizer_function" {
  command = plan

  variables {
    authorizers = { x = { lambda = { function = "other" } } }
  }

  expect_failures = [var.authorizers]
}

run "reject_authorizer_cache" {
  command = plan

  variables {
    authorizers = { x = { lambda = { function = "orders", cache_seconds = 3601 } } }
  }

  expect_failures = [var.authorizers]
}

run "reject_authorizer_cache_without_source" {
  command = plan

  variables {
    authorizers = { x = { lambda = { function = "orders", sources = [], cache_seconds = 60 } } }
  }

  expect_failures = [var.authorizers]
}

run "reject_authorizer_source" {
  command = plan

  variables {
    authorizers = { x = { lambda = { function = "orders", sources = ["Authorization"] } } }
  }

  expect_failures = [var.authorizers]
}

run "reject_model_name" {
  command = plan

  variables {
    models = { "my-order" = "{}" }
  }

  expect_failures = [var.models]
}

run "reject_model_schema" {
  command = plan

  variables {
    models = { Order = "order" }
  }

  expect_failures = [var.models]
}

run "reject_vpc_link_subnets" {
  command = plan

  variables {
    vpc_links = { x = { subnet_ids = ["subnet-0a"], security_group_ids = ["sg-0a"] } }
  }

  expect_failures = [var.vpc_links]
}

run "reject_vpc_link_both" {
  command = plan

  variables {
    vpc_links = { x = { existing = { id = "abc123" }, subnet_ids = ["subnet-0a", "subnet-0b"] } }
  }

  expect_failures = [var.vpc_links]
}

run "reject_vpc_link_ids" {
  command = plan

  variables {
    vpc_links = { x = { subnet_ids = ["a", "b"], security_group_ids = ["sg-0a"] } }
  }

  expect_failures = [var.vpc_links]
}

run "reject_cors_origin" {
  command = plan

  variables {
    cors = { allow_origins = ["app.example.com"] }
  }

  expect_failures = [var.cors]
}

run "reject_cors_credentials" {
  command = plan

  variables {
    cors = { allow_origins = ["*"], allow_credentials = true }
  }

  expect_failures = [var.cors]
}

run "reject_cors_age" {
  command = plan

  variables {
    cors = { allow_origins = ["*"], max_age_seconds = 86401 }
  }

  expect_failures = [var.cors]
}

run "reject_gateway_response_type" {
  command = plan

  variables {
    gateway_responses = { REQUEST_TOO_LARGE = {} }
  }

  expect_failures = [var.gateway_responses]
}

run "reject_gateway_response_status" {
  command = plan

  variables {
    gateway_responses = { THROTTLED = { status = 600 } }
  }

  expect_failures = [var.gateway_responses]
}

run "reject_endpoint_type" {
  command = plan

  variables {
    endpoint = { type = "PUBLIC" }
  }

  expect_failures = [var.endpoint]
}

run "private_by_default" {
  command = plan

  variables {
    endpoint = { vpc_endpoints = { shop = "vpce-0a" } }
  }

  assert {
    condition     = aws_api_gateway_rest_api.this.endpoint_configuration[0].types == tolist(["PRIVATE"]) && aws_api_gateway_rest_api.this.endpoint_configuration[0].vpc_endpoint_ids == toset(["vpce-0a"])
    error_message = "Without a type the internet must not reach the API."
  }
}

run "reject_endpoint_empty" {
  command = plan

  variables {
    endpoint = {}
  }

  expect_failures = [var.endpoint]
}

run "reject_endpoint_private_without_vpce" {
  command = plan

  variables {
    endpoint = { type = "PRIVATE" }
  }

  expect_failures = [var.endpoint]
}

run "reject_endpoint_public_with_vpce" {
  command = plan

  variables {
    endpoint = { type = "REGIONAL", vpc_endpoints = { x = "vpce-0a" } }
  }

  expect_failures = [var.endpoint]
}

run "reject_endpoint_private_ipv4" {
  command = plan

  variables {
    endpoint = { type = "PRIVATE", vpc_endpoints = { x = "vpce-0a" }, ip_address_type = "ipv4" }
  }

  expect_failures = [var.endpoint]
}

run "reject_endpoint_tls_old" {
  command = plan

  variables {
    endpoint = { type = "REGIONAL", security_policy = "TLS_1_0" }
  }

  expect_failures = [var.endpoint]
}

run "reject_endpoint_tls_edge" {
  command = plan

  variables {
    endpoint = { type = "EDGE", security_policy = "SecurityPolicy_TLS13_1_3_2025_09" }
  }

  expect_failures = [var.endpoint]
}

run "reject_access_principal" {
  command = plan

  variables {
    access = { principals = ["*"] }
  }

  expect_failures = [var.access]
}

run "reject_access_organization" {
  command = plan

  variables {
    access = { organization_ids = ["shop"] }
  }

  expect_failures = [var.access]
}

run "reject_access_ip" {
  command = plan

  variables {
    access = { ip_ranges = ["203.0.113.1"] }
  }

  expect_failures = [var.access]
}

run "reject_access_vpce_public" {
  command = plan

  variables {
    access = { vpc_endpoint_ids = ["vpce-0a"] }
  }

  expect_failures = [var.access]
}

run "reject_access_policy_and_more" {
  command = plan

  variables {
    access = { policy = { json = "{\"Statement\":[]}" }, principals = ["444455556666"] }
  }

  expect_failures = [var.access]
}

run "reject_access_policy_json" {
  command = plan

  variables {
    access = { policy = { json = "x" } }
  }

  expect_failures = [var.access]
}

run "reject_domain_name" {
  command = plan

  variables {
    domain = { name = "API", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/one" }
  }

  expect_failures = [var.domain]
}

run "reject_domain_no_certificate" {
  command = plan

  variables {
    domain = { name = "api.example.com" }
  }

  expect_failures = [var.domain]
}

run "reject_domain_existing_certificate" {
  command = plan

  variables {
    domain = { name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/one", create = false }
  }

  expect_failures = [var.domain]
}

run "reject_domain_existing_private_id" {
  command = plan

  variables {
    endpoint = { type = "PRIVATE", vpc_endpoints = { x = "vpce-0a" } }
    domain   = { name = "api.example.com", create = false }
  }

  expect_failures = [var.domain]
}

run "reject_domain_existing_public_id" {
  command = plan

  variables {
    domain = { name = "api.example.com", create = false, id = "x" }
  }

  expect_failures = [var.domain]
}

run "reject_domain_ownership" {
  command = plan

  variables {
    domain = { name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/one", ownership_certificate_arn = "x" }
  }

  expect_failures = [var.domain]
}

run "reject_domain_base_path" {
  command = plan

  variables {
    domain = { name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/one", base_path = "v1/orders" }
  }

  expect_failures = [var.domain]
}

run "reject_domain_rules_private" {
  command = plan

  variables {
    endpoint = { type = "PRIVATE", vpc_endpoints = { x = "vpce-0a" } }
    domain   = { name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/one", rules = { x = { priority = 1, base_path = "a" } } }
  }

  expect_failures = [var.domain]
}

run "reject_domain_rule_empty" {
  command = plan

  variables {
    domain = { name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/one", rules = { x = { priority = 1 } } }
  }

  expect_failures = [var.domain]
}

run "reject_domain_rule_same_priority" {
  command = plan

  variables {
    domain = { name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/one", rules = { x = { priority = 1, base_path = "a" }, y = { priority = 1, base_path = "b" } } }
  }

  expect_failures = [var.domain]
}

run "reject_domain_rule_path" {
  command = plan

  variables {
    domain = { name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/one", rules = { x = { priority = 1, base_path = "/a" } } }
  }

  expect_failures = [var.domain]
}

run "reject_domain_mutual_tls_edge" {
  command = plan

  variables {
    endpoint = { type = "EDGE" }
    domain   = { name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/one", mutual_tls = { truststore_uri = "s3://a-bucket/x.pem" } }
  }

  expect_failures = [var.domain]
}

run "reject_domain_mutual_tls_open" {
  command = plan

  variables {
    domain = { keep_default_endpoint = true, name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/one", mutual_tls = { truststore_uri = "s3://a-bucket/x.pem" } }
  }

  expect_failures = [var.domain]
}

run "reject_stage_name" {
  command = plan

  variables {
    stage_name = "a b"
  }

  expect_failures = [var.stage_name]
}

run "reject_canary_percent" {
  command = plan

  variables {
    canary = { percent_traffic = 101, stable_version = "0123456789012345678901234567890123456789" }
  }

  expect_failures = [var.canary]
}

run "reject_canary_version" {
  command = plan

  variables {
    canary = { percent_traffic = 10, stable_version = "v1" }
  }

  expect_failures = [var.canary]
}

run "reject_throttling" {
  command = plan

  variables {
    throttling = { rate = 0, burst = 1 }
  }

  expect_failures = [var.throttling]
}

run "reject_cache_size" {
  command = plan

  variables {
    cache = { size = "1" }
  }

  expect_failures = [var.cache]
}

run "reject_usage_plan_half" {
  command = plan

  variables {
    usage_plans = { x = { rate = 1 } }
  }

  expect_failures = [var.usage_plans]
}

run "reject_usage_plan_quota" {
  command = plan

  variables {
    usage_plans = { x = { quota = { limit = 1, period = "DAY", offset = 1 } } }
  }

  expect_failures = [var.usage_plans]
}

run "reject_usage_plan_key_value" {
  command = plan

  variables {
    usage_plans = { x = { api_key_ids = { acme = "ThisIsTheValueOfAKeyAndNotItsId" } } }
  }

  expect_failures = [var.usage_plans]
}

run "reject_api_key_source" {
  command = plan

  variables {
    api_key_source = "QUERY"
  }

  expect_failures = [var.api_key_source]
}

run "reject_binary_media_type" {
  command = plan

  variables {
    binary_media_types = ["png"]
  }

  expect_failures = [var.binary_media_types]
}

run "reject_compress" {
  command = plan

  variables {
    compress_above_bytes = 10485761
  }

  expect_failures = [var.compress_above_bytes]
}

run "reject_documentation" {
  command = plan

  variables {
    documentation = { version = "a b" }
  }

  expect_failures = [var.documentation]
}

run "reject_backend_certificate_both" {
  command = plan

  variables {
    backend_certificate = { create = true, existing = { arn = "arn:aws:acm:us-east-1:111122223333:certificate/one" } }
  }

  expect_failures = [var.backend_certificate]
}

run "reject_web_acl" {
  command = plan

  variables {
    web_acl = { arn = "arn:aws:wafv2:us-east-1:111122223333:global/webacl/shop/one" }
  }

  expect_failures = [var.web_acl]
}

run "reject_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "reject_kms_key_alias" {
  command = plan

  variables {
    access_logs = { create = true }
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "reject_kms_key_missing" {
  command = plan

  variables {
    access_logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "reject_kms_key_not_needed" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "reject_access_logs_retention" {
  command = plan

  variables {
    access_logs = { retention_in_days = 2 }
  }

  expect_failures = [var.access_logs]
}

run "reject_access_logs_format" {
  command = plan

  variables {
    access_logs = { format = "$context.status" }
  }

  expect_failures = [var.access_logs]
}

run "reject_access_logs_firehose" {
  command = plan

  variables {
    access_logs = { firehose = { arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/shop" } }
  }

  expect_failures = [var.access_logs]
}

run "reject_execution_logs_retention" {
  command = plan

  variables {
    execution_logs = { retention_in_days = 2 }
  }

  expect_failures = [var.execution_logs]
}

run "reject_execution_logs_level" {
  command = plan

  variables {
    execution_logs = { level = "DEBUG" }
  }

  expect_failures = [var.execution_logs]
}

run "reject_alarms_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "alarms" }
  }

  expect_failures = [var.alarms]
}

run "reject_alarms_key" {
  command = plan

  variables {
    alarms = { thresholds = { errors = 1 } }
  }

  expect_failures = [var.alarms]
}

run "reject_balancer_account" {
  command = plan

  variables {
    routes    = { "GET /orders" = { authorizer = "none", http = { url = "https://example.com", vpc_link = "x", load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:444455556666:loadbalancer/app/x/1" } } }
    vpc_links = { x = { existing = { id = "abc123" } } }
  }

  expect_failures = [aws_api_gateway_rest_api.this]
}

run "reject_certificate_region" {
  command = plan

  variables {
    domain = { name = "api.example.com", certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/one" }
  }

  expect_failures = [aws_api_gateway_domain_name.this]
}

run "reject_certificate_region_edge" {
  command = plan

  variables {
    endpoint = { type = "EDGE" }
    domain   = { name = "api.example.com", certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/one" }
  }

  expect_failures = [aws_api_gateway_domain_name.this]
}

run "reject_kms_disabled" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    access_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Disabled", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "reject_kms_aws_managed" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    access_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "reject_kms_spec" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    access_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "reject_kms_usage" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    access_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "SIGN_VERIFY", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "reject_kms_account" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    access_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "reject_kms_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    access_logs = { create = true }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "reject_route_throttling" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", function = "orders", throttling = { rate = 0, burst = 0 } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_cache_off" {
  command = plan

  variables {
    routes = { "GET /orders" = { authorizer = "none", function = "orders", cache_seconds = 60 } }
  }

  expect_failures = [var.routes]
}

run "reject_route_cache_stream" {
  command = plan

  variables {
    cache  = {}
    routes = { "GET /orders" = { authorizer = "none", function = "orders", cache_seconds = 60, stream = true } }
  }

  expect_failures = [var.routes]
}

run "reject_route_header_without_quotes" {
  command = plan

  variables {
    routes = { "GET /x" = { authorizer = "none", http = { url = "https://example.com", headers = { X-Shop = "shop" } } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_url_name" {
  command = plan

  variables {
    routes = { "GET /x/{id}" = { authorizer = "none", http = { url = "https://example.com/{order}" } } }
  }

  expect_failures = [var.routes]
}

run "reject_route_same_name_twice" {
  command = plan

  variables {
    routes = { "GET /a/{x}/{x}" = { authorizer = "none", function = "orders" } }
  }

  expect_failures = [var.routes]
}

run "reject_route_other_name_at_place" {
  command = plan

  variables {
    routes = { "GET /orders/{id}" = { authorizer = "none", function = "orders" }, "GET /orders/{order}/items" = { authorizer = "none", function = "orders" } }
  }

  expect_failures = [var.routes]
}

run "reject_gateway_response_header" {
  command = plan

  variables {
    gateway_responses = { THROTTLED = { headers = { Retry-After = "60" } } }
  }

  expect_failures = [var.gateway_responses]
}

run "reject_domain_rule_header" {
  command = plan

  variables {
    domain = { name = "api.example.com", create = false, rules = { x = { priority = 1, headers = { Origin = "a" } } } }
  }

  expect_failures = [var.domain]
}

run "reject_domain_rule_star" {
  command = plan

  variables {
    domain = { name = "api.example.com", create = false, rules = { x = { priority = 1, headers = { x-version = "1*2" } } } }
  }

  expect_failures = [var.domain]
}

run "reject_stage_variable" {
  command = plan

  variables {
    stage_variables = { "a-b" = "x" }
  }

  expect_failures = [var.stage_variables]
}

run "reject_cache_without_route" {
  command = plan

  variables {
    cache = {}
  }

  expect_failures = [aws_api_gateway_stage.this]
}

run "reject_usage_plan_zero" {
  command = plan

  variables {
    usage_plans = { x = { rate = 0, burst = 0 } }
  }

  expect_failures = [var.usage_plans]
}

run "reject_role_arn" {
  command = plan

  variables {
    role = { arn = "mine" }
  }

  expect_failures = [var.role]
}

run "reject_role_with_policies" {
  command = plan

  variables {
    role                = { arn = "arn:aws:iam::111122223333:role/mine" }
    managed_policy_arns = ["arn:aws:iam::111122223333:policy/x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "reject_role_with_boundary" {
  command = plan

  variables {
    role                     = { arn = "arn:aws:iam::111122223333:role/mine" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "reject_policy_arn" {
  command = plan

  variables {
    managed_policy_arns = ["x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "reject_boundary_arn" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "names_that_fit" {
  command = plan

  variables {
    routes = {
      "GET /orders/{id}"       = { authorizer = "none", http = { url = "https://$${stageVariables.host}/{id}", headers = { X-Id = "method.request.path.id", X-Shop = "'shop'" } } }
      "GET /orders/{id}/items" = { authorizer = "none", function = "orders" }
      "GET /shops/{shop}"      = { authorizer = "none", function = "orders" }
    }
  }

  assert {
    condition     = length(jsondecode(aws_api_gateway_rest_api.this.body).paths) == 3
    error_message = "The same name at the same place, and stage variables in a URL, must pass."
  }
}

run "function_of_another_region" {
  command = apply

  variables {
    functions = { orders = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:orders" } }
  }

  assert {
    condition     = aws_lambda_permission.this["orders"].region == "eu-west-1" && startswith(jsondecode(aws_api_gateway_rest_api.this.body).paths["/orders"].get["x-amazon-apigateway-integration"].uri, "arn:aws:apigateway:eu-west-1:lambda:path/")
    error_message = "The permission and the address must use the Region of the function."
  }
}
