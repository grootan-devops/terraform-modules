variables {
  application = "shop"
  environment = "dev"
  name        = "orders"

  routes = {
    "GET /orders" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:list-orders" }, authorizer = "none" }
  }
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
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    }
  }

  mock_resource "aws_apigatewayv2_api" {
    defaults = {
      id            = "a1b2c3d4e5"
      arn           = "arn:aws:apigateway:us-east-1::/apis/a1b2c3d4e5"
      execution_arn = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5"
    }
  }

  mock_resource "aws_apigatewayv2_stage" {
    defaults = {
      id            = "live"
      execution_arn = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/live"
      invoke_url    = "https://a1b2c3d4e5.execute-api.us-east-1.amazonaws.com/"
    }
  }

  mock_resource "aws_apigatewayv2_authorizer" {
    defaults = { id = "auth01" }
  }

  mock_resource "aws_apigatewayv2_integration" {
    defaults = { id = "int01" }
  }

  mock_resource "aws_apigatewayv2_route" {
    defaults = { id = "route01" }
  }

  mock_resource "aws_apigatewayv2_domain_name" {
    defaults = {
      id = "api.example.com"
      domain_name_configuration = {
        target_domain_name = "d-mocked.execute-api.us-east-1.amazonaws.com"
        hosted_zone_id     = "Z0123456789ABCDEFGHIJ"
      }
    }
  }

  mock_resource "aws_apigatewayv2_vpc_link" {
    defaults = { id = "vlink01" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/shop-dev-orders-http-services-us-east-1" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mock" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mock" }
  }
}

run "defaults" {
  command   = apply
  state_key = "main"

  assert {
    condition     = aws_apigatewayv2_api.this.name == "shop-dev-orders" && aws_apigatewayv2_api.this.protocol_type == "HTTP" && aws_apigatewayv2_api.this.ip_address_type == "dualstack" && !aws_apigatewayv2_api.this.disable_execute_api_endpoint && aws_apigatewayv2_api.this.route_selection_expression == "$request.method $request.path" && length(aws_apigatewayv2_api.this.cors_configuration) == 0 && aws_apigatewayv2_api.this.description == null
    error_message = "The API must be an HTTP API with the address of AWS and without CORS."
  }

  assert {
    condition     = aws_apigatewayv2_api.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-orders", ManagedBy = "Terraform" }) && aws_apigatewayv2_stage.this.tags == aws_apigatewayv2_api.this.tags
    error_message = "The API and the stage must have the governance tags."
  }

  assert {
    condition     = aws_apigatewayv2_stage.this.name == "$default" && aws_apigatewayv2_stage.this.auto_deploy && length(aws_apigatewayv2_stage.this.access_log_settings) == 0 && length(aws_apigatewayv2_stage.this.route_settings) == 0
    error_message = "One stage that deploys by itself, without logs."
  }

  assert {
    condition     = aws_apigatewayv2_stage.this.default_route_settings[0].throttling_rate_limit == 10000 && aws_apigatewayv2_stage.this.default_route_settings[0].throttling_burst_limit == 5000 && !aws_apigatewayv2_stage.this.default_route_settings[0].detailed_metrics_enabled && !aws_apigatewayv2_stage.this.default_route_settings[0].data_trace_enabled
    error_message = "The stage must only have the limit of the account, never 0, and no paid metrics."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["GET /orders"].integration_type == "AWS_PROXY" && aws_apigatewayv2_integration.this["GET /orders"].integration_uri == "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:list-orders/invocations" && aws_apigatewayv2_integration.this["GET /orders"].integration_method == "POST" && aws_apigatewayv2_integration.this["GET /orders"].payload_format_version == "2.0" && aws_apigatewayv2_integration.this["GET /orders"].timeout_milliseconds == 30000 && aws_apigatewayv2_integration.this["GET /orders"].connection_type == "INTERNET" && aws_apigatewayv2_integration.this["GET /orders"].credentials_arn == null
    error_message = "The route must call the function with format 2.0 and the longest timeout."
  }

  assert {
    condition     = aws_apigatewayv2_route.this["GET /orders"].route_key == "GET /orders" && aws_apigatewayv2_route.this["GET /orders"].target == "integrations/int01" && aws_apigatewayv2_route.this["GET /orders"].authorization_type == "NONE" && aws_apigatewayv2_route.this["GET /orders"].authorizer_id == null && aws_apigatewayv2_route.this["GET /orders"].request_models == null
    error_message = "The route must be open, as the caller chose."
  }

  assert {
    condition     = aws_lambda_permission.this["route GET /orders"].function_name == "arn:aws:lambda:us-east-1:111122223333:function:list-orders" && aws_lambda_permission.this["route GET /orders"].qualifier == null && aws_lambda_permission.this["route GET /orders"].principal == "apigateway.amazonaws.com" && aws_lambda_permission.this["route GET /orders"].action == "lambda:InvokeFunction" && aws_lambda_permission.this["route GET /orders"].source_arn == "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/*/*/orders"
    error_message = "Only this route may call the function."
  }

  assert {
    condition     = length(aws_apigatewayv2_authorizer.this) == 0 && length(aws_apigatewayv2_vpc_link.this) == 0 && length(aws_apigatewayv2_domain_name.this) == 0 && length(aws_apigatewayv2_api_mapping.this) == 0 && length(aws_apigatewayv2_route_response.this) == 0 && length(aws_apigatewayv2_integration_response.this) == 0 && length(aws_apigatewayv2_model.this) == 0 && length(module.service_role) == 0 && length(module.access_log_group) == 0 && length(module.execution_log_group) == 0 && length(data.aws_kms_key.this) == 0
    error_message = "Nothing optional exists."
  }

  assert {
    condition     = output.id == "a1b2c3d4e5" && output.arn == "arn:aws:apigateway:us-east-1::/apis/a1b2c3d4e5" && output.url == "https://a1b2c3d4e5.execute-api.us-east-1.amazonaws.com" && output.domain_target == null && output.domain_zone_id == null && output.send_policy_json == null && output.send_url == null && output.role_arn == null && length(output.vpc_link_ids) == 0 && length(output.alarm_arns) == 0
    error_message = "The outputs must name the API."
  }

  assert {
    condition     = jsondecode(output.invoke_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "CallApi", Effect = "Allow", Action = ["execute-api:Invoke"], Resource = ["arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/live/*"] }] }
    error_message = "The policy must allow calls to this API only."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                       = null
    description                = null
    protocol                   = null
    authorizers                = null
    route_selection_expression = null
    cors                       = null
    stage_name                 = null
    throttling                 = null
    detailed_metrics           = null
    ip_address_type            = null
    domain                     = null
    vpc_links                  = null
    role                       = null
    managed_policy_arns        = null
    permissions_boundary_arn   = null
    access_logs                = null
    execution_logs             = null
    encryption                 = null
    kms_key_arn                = null
    alarms                     = null

    routes = {
      "$default" = {
        lambda              = { arn = "arn:aws:lambda:us-east-1:111122223333:function:list-orders:live", create_permission = null }
        url                 = null
        private             = null
        aws_service         = null
        mock                = null
        authorizer          = "none"
        scopes              = null
        throttling          = null
        method              = null
        timeout_seconds     = null
        request_parameters  = null
        response_parameters = null
        reply               = null
        response_template   = null
        message_schema      = null
      }
    }
  }

  assert {
    condition     = aws_apigatewayv2_api.this.protocol_type == "HTTP" && aws_apigatewayv2_stage.this.name == "$default" && aws_apigatewayv2_stage.this.default_route_settings[0].throttling_rate_limit == 10000 && aws_apigatewayv2_integration.this["$default"].timeout_milliseconds == 30000 && length(aws_apigatewayv2_integration.this["$default"].response_parameters) == 0 && length(aws_apigatewayv2_stage.this.route_settings) == 0
    error_message = "null must be the same as not set."
  }

  assert {
    condition     = aws_lambda_permission.this["route $default"].function_name == "arn:aws:lambda:us-east-1:111122223333:function:list-orders" && aws_lambda_permission.this["route $default"].qualifier == "live" && aws_lambda_permission.this["route $default"].source_arn == "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/*/$default"
    error_message = "The permission must be on the alias, for the route $default."
  }
}

run "smaller_limit_region" {
  command = plan

  override_data {
    target = data.aws_region.current
    values = { region = "eu-south-1" }
  }

  assert {
    condition     = aws_apigatewayv2_stage.this.default_route_settings[0].throttling_rate_limit == 2500 && aws_apigatewayv2_stage.this.default_route_settings[0].throttling_burst_limit == 1250
    error_message = "In a Region with a smaller account limit the stage must not ask for more."
  }
}

run "settings" {
  command = apply

  variables {
    description      = "Orders of the shop."
    tags             = { Team = "orders", Environment = "wrong" }
    stage_name       = "v1"
    ip_address_type  = "dualstack"
    detailed_metrics = true
    throttling       = { rate = 0.5 + 0.5, burst = 1 }

    cors = {
      allow_origins     = ["https://www.example.com"]
      allow_methods     = ["GET", "POST"]
      allow_headers     = ["authorization"]
      expose_headers    = ["x-request-id"]
      allow_credentials = true
      max_age_seconds   = 86400
    }

    routes = {
      "GET /orders/{id}" = {
        url                 = "https://backend.example.com/orders/{id}"
        authorizer          = "none"
        method              = "GET"
        timeout_seconds     = 0.05
        throttling          = { rate = 5, burst = 10 }
        request_parameters  = { "append:header.x-request-id" = "$context.requestId" }
        response_parameters = { "500" = { "overwrite:statuscode" = "502" }, "404" = { "append:header.x-reason" = "missing" } }
      }
      "$default"              = { url = "https://backend.example.com", authorizer = "none" }
      "ANY /reports/{proxy+}" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:reports", create_permission = false }, authorizer = "none", timeout_seconds = 30 }
    }
  }

  assert {
    condition     = aws_apigatewayv2_api.this.description == "Orders of the shop." && aws_apigatewayv2_api.this.ip_address_type == "dualstack" && aws_apigatewayv2_api.this.tags["Team"] == "orders" && aws_apigatewayv2_api.this.tags["Environment"] == "dev" && aws_apigatewayv2_stage.this.name == "v1" && aws_apigatewayv2_stage.this.description == "Orders of the shop."
    error_message = "The settings must reach the API, and the governance tags win."
  }

  assert {
    condition     = aws_apigatewayv2_api.this.cors_configuration[0].allow_origins == toset(["https://www.example.com"]) && aws_apigatewayv2_api.this.cors_configuration[0].allow_methods == toset(["GET", "POST"]) && aws_apigatewayv2_api.this.cors_configuration[0].allow_headers == toset(["authorization"]) && aws_apigatewayv2_api.this.cors_configuration[0].expose_headers == toset(["x-request-id"]) && aws_apigatewayv2_api.this.cors_configuration[0].allow_credentials && aws_apigatewayv2_api.this.cors_configuration[0].max_age == 86400
    error_message = "Every field of cors must reach the API."
  }

  assert {
    condition     = aws_apigatewayv2_stage.this.default_route_settings[0].throttling_rate_limit == 1 && aws_apigatewayv2_stage.this.default_route_settings[0].throttling_burst_limit == 1 && aws_apigatewayv2_stage.this.default_route_settings[0].detailed_metrics_enabled
    error_message = "The limits and metrics must reach the stage."
  }

  assert {
    condition     = [for setting in aws_apigatewayv2_stage.this.route_settings : [setting.route_key, setting.throttling_rate_limit, setting.throttling_burst_limit, setting.detailed_metrics_enabled]] == [["GET /orders/{id}", 5, 10, true]]
    error_message = "The route must have its own limits and keep the metrics."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["GET /orders/{id}"].integration_type == "HTTP_PROXY" && aws_apigatewayv2_integration.this["GET /orders/{id}"].integration_uri == "https://backend.example.com/orders/{id}" && aws_apigatewayv2_integration.this["GET /orders/{id}"].integration_method == "GET" && aws_apigatewayv2_integration.this["GET /orders/{id}"].payload_format_version == "1.0" && aws_apigatewayv2_integration.this["GET /orders/{id}"].timeout_milliseconds == 50
    error_message = "The URL, method and timeout must reach the route."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["GET /orders/{id}"].request_parameters == tomap({ "append:header.x-request-id" = "$context.requestId" }) && { for response in aws_apigatewayv2_integration.this["GET /orders/{id}"].response_parameters : response.status_code => response.mappings } == { "404" = tomap({ "append:header.x-reason" = "missing" }), "500" = tomap({ "overwrite:statuscode" = "502" }) }
    error_message = "The changes of requests and answers must reach the route."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["$default"].integration_method == "ANY" && length(aws_lambda_permission.this) == 0
    error_message = "A URL gets the method of the client, and create_permission = false makes no permission."
  }
}

run "authorizers" {
  command   = apply
  state_key = "main"

  variables {
    authorizers = {
      users   = { jwt = { issuer = "https://cognito-idp.us-east-1.amazonaws.com/us-east-1_AbCdEf123", audiences = ["1a2b3c"] } }
      cookie  = { jwt = { issuer = "https://login.example.com/", audiences = ["shop"], sources = ["querystring.token"] } }
      api-key = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:check-key:live", sources = ["header.X-Api-Key", "context.routeKey"], cache_seconds = 3600, simple_response = false } }
      plain   = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:check-all" } }
      partner = { lambda = { arn = "arn:aws:lambda:us-east-1:444455556666:function:check", create_permission = false, sources = [] } }
    }

    routes = {
      "GET /orders" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:list-orders" }, authorizer = "users", scopes = ["orders/read"] }
      "GET /cookie" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:list-orders" }, authorizer = "cookie" }
      "GET /key"    = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:list-orders" }, authorizer = "api-key" }
      "GET /jobs"   = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:list-orders" }, authorizer = "iam" }
      "GET /health" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:list-orders" }, authorizer = "none" }
    }
  }

  assert {
    condition     = { for key, route in aws_apigatewayv2_route.this : key => route.authorization_type } == { "GET /orders" = "JWT", "GET /cookie" = "JWT", "GET /key" = "CUSTOM", "GET /jobs" = "AWS_IAM", "GET /health" = "NONE" }
    error_message = "Each route must have the check that it names."
  }

  assert {
    condition     = { for key, route in aws_apigatewayv2_route.this : key => route.authorizer_id if route.authorizer_id != null } == { "GET /orders" = "auth01", "GET /cookie" = "auth01", "GET /key" = "auth01" } && aws_apigatewayv2_route.this["GET /orders"].authorization_scopes == toset(["orders/read"])
    error_message = "Only jwt and lambda have an authorizer, and the scopes must reach the route."
  }

  assert {
    condition     = aws_apigatewayv2_authorizer.this["users"].authorizer_type == "JWT" && aws_apigatewayv2_authorizer.this["users"].name == "users" && aws_apigatewayv2_authorizer.this["users"].jwt_configuration[0].issuer == "https://cognito-idp.us-east-1.amazonaws.com/us-east-1_AbCdEf123" && aws_apigatewayv2_authorizer.this["users"].jwt_configuration[0].audience == toset(["1a2b3c"]) && aws_apigatewayv2_authorizer.this["users"].identity_sources == toset(["$request.header.Authorization"]) && aws_apigatewayv2_authorizer.this["users"].authorizer_uri == null && aws_apigatewayv2_authorizer.this["users"].authorizer_payload_format_version == null && aws_apigatewayv2_authorizer.this["cookie"].identity_sources == toset(["$request.querystring.token"])
    error_message = "The JWT check must have the issuer, the audience and the place of the token."
  }

  assert {
    condition     = aws_apigatewayv2_authorizer.this["api-key"].authorizer_type == "REQUEST" && aws_apigatewayv2_authorizer.this["api-key"].authorizer_uri == "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:check-key:live/invocations" && aws_apigatewayv2_authorizer.this["api-key"].authorizer_result_ttl_in_seconds == 3600 && !aws_apigatewayv2_authorizer.this["api-key"].enable_simple_responses && aws_apigatewayv2_authorizer.this["api-key"].authorizer_payload_format_version == "2.0" && aws_apigatewayv2_authorizer.this["api-key"].identity_sources == toset(["$context.routeKey", "$request.header.X-Api-Key"])
    error_message = "The function check must have every setting."
  }

  assert {
    condition     = aws_apigatewayv2_authorizer.this["plain"].authorizer_result_ttl_in_seconds == 0 && aws_apigatewayv2_authorizer.this["plain"].enable_simple_responses && aws_apigatewayv2_authorizer.this["plain"].identity_sources == toset(["$request.header.Authorization"]) && length(aws_apigatewayv2_authorizer.this["partner"].identity_sources) == 0
    error_message = "Without settings every request is checked, by the Authorization header."
  }

  assert {
    condition     = aws_lambda_permission.this["authorizer api-key"].source_arn == "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/authorizers/auth01" && aws_lambda_permission.this["authorizer api-key"].qualifier == "live" && !contains(keys(aws_lambda_permission.this), "authorizer partner") && length(aws_lambda_permission.this) == 7 && length(distinct([for permission in aws_lambda_permission.this : permission.statement_id])) == 7
    error_message = "Only this check may call its function, and each permission has its own name."
  }
}

run "authorizers_off" {
  command   = apply
  state_key = "main"

  assert {
    condition     = length(aws_apigatewayv2_authorizer.this) == 0 && length(aws_apigatewayv2_route.this) == 1 && aws_apigatewayv2_api.this.name == "shop-dev-orders"
    error_message = "The checks go and the API stays."
  }
}

run "private" {
  command   = apply
  state_key = "private"

  variables {
    vpc_links = {
      main   = { subnet_ids = ["subnet-1a2b3c4d", "subnet-5e6f7a8b"], security_group_ids = ["sg-1a2b3c4d"] }
      shared = { existing = { id = "abc123" } }
    }

    routes = {
      "ANY /{proxy+}" = { private = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/app/web/50dc6c495c0c9188/0467ef3c8400ae65", vpc_link = "main", tls_server_name = "web.example.com" }, authorizer = "none" }
      "GET /stock"    = { private = { arn = "arn:aws:servicediscovery:us-east-1:111122223333:service/srv-1a2b3c?stage=prod", vpc_link = "shared", plain_http = true }, authorizer = "none", method = "GET" }
    }
  }

  assert {
    condition     = aws_apigatewayv2_vpc_link.this["main"].name == "shop-dev-orders-main" && aws_apigatewayv2_vpc_link.this["main"].subnet_ids == toset(["subnet-1a2b3c4d", "subnet-5e6f7a8b"]) && aws_apigatewayv2_vpc_link.this["main"].security_group_ids == toset(["sg-1a2b3c4d"]) && aws_apigatewayv2_vpc_link.this["main"].tags["Name"] == "shop-dev-orders-main" && output.vpc_link_ids == tomap({ main = "vlink01", shared = "abc123" }) && toset(keys(aws_apigatewayv2_vpc_link.this)) == toset(["main"])
    error_message = "The link must have the subnets and security groups of the caller."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["ANY /{proxy+}"].integration_type == "HTTP_PROXY" && aws_apigatewayv2_integration.this["ANY /{proxy+}"].connection_type == "VPC_LINK" && aws_apigatewayv2_integration.this["ANY /{proxy+}"].connection_id == "vlink01" && aws_apigatewayv2_integration.this["ANY /{proxy+}"].tls_config[0].server_name_to_verify == "web.example.com" && aws_apigatewayv2_integration.this["ANY /{proxy+}"].integration_uri == "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/app/web/50dc6c495c0c9188/0467ef3c8400ae65" && aws_apigatewayv2_integration.this["ANY /{proxy+}"].integration_method == "ANY"
    error_message = "The route must go through the link with TLS."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["GET /stock"].connection_id == "abc123" && length(aws_apigatewayv2_integration.this["GET /stock"].tls_config) == 0 && aws_apigatewayv2_integration.this["GET /stock"].integration_method == "GET" && length(aws_lambda_permission.this) == 0
    error_message = "The route must use the link of another API, without TLS as the caller chose."
  }
}

run "private_off" {
  command   = apply
  state_key = "private"

  assert {
    condition     = length(aws_apigatewayv2_vpc_link.this) == 0 && aws_apigatewayv2_api.this.name == "shop-dev-orders"
    error_message = "The link goes and the API stays."
  }
}

run "services" {
  command   = apply
  state_key = "services"

  variables {
    routes = {
      "POST /send"      = { aws_service = { action = "sqs:SendMessage", arn = "arn:aws:sqs:eu-west-1:444455556666:jobs", parameters = { MessageBody = "$request.body", DelaySeconds = "5" }, kms_key_arn = "arn:aws:kms:eu-west-1:444455556666:key/11111111-1111-4111-8111-111111111111" }, authorizer = "iam" }
      "POST /again"     = { aws_service = { action = "sqs:SendMessage", arn = "arn:aws:sqs:eu-west-1:444455556666:jobs", parameters = { MessageBody = "$request.body" } }, authorizer = "iam" }
      "GET /receive"    = { aws_service = { action = "sqs:ReceiveMessage", arn = "arn:aws:sqs:eu-west-1:444455556666:jobs" }, authorizer = "iam" }
      "DELETE /message" = { aws_service = { action = "sqs:DeleteMessage", arn = "arn:aws:sqs:eu-west-1:444455556666:jobs", parameters = { ReceiptHandle = "$request.querystring.handle" } }, authorizer = "iam" }
      "DELETE /all"     = { aws_service = { action = "sqs:PurgeQueue", arn = "arn:aws:sqs:eu-west-1:444455556666:jobs" }, authorizer = "iam" }
      "POST /event"     = { aws_service = { action = "events:PutEvents", arn = "arn:aws:events:us-east-1:111122223333:event-bus/shop", parameters = { Detail = "$request.body", DetailType = "order", Source = "shop.api" } }, authorizer = "iam" }
      "POST /record"    = { aws_service = { action = "kinesis:PutRecord", arn = "arn:aws:kinesis:us-east-1:111122223333:stream/clicks", parameters = { Data = "$request.body.data", PartitionKey = "$request.body.key" }, kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }, authorizer = "iam" }
      "POST /start"     = { aws_service = { action = "states:StartExecution", arn = "arn:aws:states:us-east-1:111122223333:stateMachine:order", parameters = { Input = "$request.body" } }, authorizer = "iam" }
      "POST /wait"      = { aws_service = { action = "states:StartSyncExecution", arn = "arn:aws:states:us-east-1:111122223333:stateMachine:order" }, authorizer = "iam" }
      "POST /stop"      = { aws_service = { action = "states:StopExecution", arn = "arn:aws:states:us-east-1:111122223333:stateMachine:order", parameters = { ExecutionArn = "$request.body.arn" } }, authorizer = "iam" }
    }

    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/more"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  assert {
    condition     = { for key, integration in aws_apigatewayv2_integration.this : key => integration.integration_subtype } == { "POST /send" = "SQS-SendMessage", "POST /again" = "SQS-SendMessage", "GET /receive" = "SQS-ReceiveMessage", "DELETE /message" = "SQS-DeleteMessage", "DELETE /all" = "SQS-PurgeQueue", "POST /event" = "EventBridge-PutEvents", "POST /record" = "Kinesis-PutRecord", "POST /start" = "StepFunctions-StartExecution", "POST /wait" = "StepFunctions-StartSyncExecution", "POST /stop" = "StepFunctions-StopExecution" }
    error_message = "Each action must have the name that API Gateway uses."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["POST /send"].request_parameters == tomap({ QueueUrl = "https://sqs.eu-west-1.amazonaws.com/444455556666/jobs", MessageBody = "$request.body", DelaySeconds = "5", Region = "eu-west-1" }) && aws_apigatewayv2_integration.this["POST /event"].request_parameters == tomap({ EventBusName = "arn:aws:events:us-east-1:111122223333:event-bus/shop", Detail = "$request.body", DetailType = "order", Source = "shop.api", Region = "us-east-1" }) && aws_apigatewayv2_integration.this["POST /record"].request_parameters == tomap({ StreamName = "clicks", Data = "$request.body.data", PartitionKey = "$request.body.key", Region = "us-east-1" })
    error_message = "The module must name the queue, bus and stream from the ARN."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["POST /start"].request_parameters == tomap({ StateMachineArn = "arn:aws:states:us-east-1:111122223333:stateMachine:order", Input = "$request.body", Region = "us-east-1" }) && aws_apigatewayv2_integration.this["POST /stop"].request_parameters == tomap({ ExecutionArn = "$request.body.arn", Region = "us-east-1" })
    error_message = "The module must name the state machine from the ARN."
  }

  assert {
    condition     = alltrue([for integration in aws_apigatewayv2_integration.this : integration.integration_type == "AWS_PROXY" && integration.credentials_arn == "arn:aws:iam::111122223333:role/shop-dev-orders-http-services-us-east-1" && integration.payload_format_version == "1.0" && integration.integration_method == null && integration.integration_uri == null]) && output.role_arn == "arn:aws:iam::111122223333:role/shop-dev-orders-http-services-us-east-1"
    error_message = "Every service is called with the role."
  }

  assert {
    condition = jsondecode(local.service_policy_json).Statement == [
      { Sid = "sqsPurgeQueue", Effect = "Allow", Action = ["sqs:PurgeQueue"], Resource = ["arn:aws:sqs:eu-west-1:444455556666:jobs"] },
      { Sid = "sqsDeleteMessage", Effect = "Allow", Action = ["sqs:DeleteMessage"], Resource = ["arn:aws:sqs:eu-west-1:444455556666:jobs"] },
      { Sid = "sqsReceiveMessage", Effect = "Allow", Action = ["sqs:ReceiveMessage"], Resource = ["arn:aws:sqs:eu-west-1:444455556666:jobs"] },
      { Sid = "sqsSendMessage", Effect = "Allow", Action = ["sqs:SendMessage"], Resource = ["arn:aws:sqs:eu-west-1:444455556666:jobs"] },
      { Sid = "eventsPutEvents", Effect = "Allow", Action = ["events:PutEvents"], Resource = ["arn:aws:events:us-east-1:111122223333:event-bus/shop"] },
      { Sid = "kinesisPutRecord", Effect = "Allow", Action = ["kinesis:PutRecord"], Resource = ["arn:aws:kinesis:us-east-1:111122223333:stream/clicks"] },
      { Sid = "statesStartExecution", Effect = "Allow", Action = ["states:StartExecution"], Resource = ["arn:aws:states:us-east-1:111122223333:stateMachine:order"] },
      { Sid = "statesStopExecution", Effect = "Allow", Action = ["states:StopExecution"], Resource = ["arn:aws:states:us-east-1:111122223333:execution:order:*"] },
      { Sid = "statesStartSyncExecution", Effect = "Allow", Action = ["states:StartSyncExecution"], Resource = ["arn:aws:states:us-east-1:111122223333:stateMachine:order"] },
      { Sid = "UseKeys", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", "arn:aws:kms:eu-west-1:444455556666:key/11111111-1111-4111-8111-111111111111"], Condition = { StringLike = { "kms:ViaService" = ["kinesis.*.amazonaws.com", "sqs.*.amazonaws.com"] } } },
    ]
    error_message = "The role may do only the named actions on the named ARNs."
  }
}

run "own_role" {
  command = apply

  variables {
    role   = { arn = "arn:aws:iam::111122223333:role/own" }
    routes = { "POST /send" = { aws_service = { action = "sqs:SendMessage", arn = "arn:aws:sqs:eu-west-1:444455556666:jobs", parameters = { MessageBody = "$request.body" } }, authorizer = "iam" } }
  }

  assert {
    condition     = length(module.service_role) == 0 && aws_apigatewayv2_integration.this["POST /send"].credentials_arn == "arn:aws:iam::111122223333:role/own" && output.role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "Your own role must be used, and none created."
  }
}

run "fifo_queue" {
  command = plan

  variables {
    routes = { "POST /send" = { aws_service = { action = "sqs:SendMessage", arn = "arn:aws:sqs:us-east-1:111122223333:jobs.fifo", parameters = { MessageBody = "$request.body", MessageGroupId = "$request.path.customer" } }, authorizer = "iam" } }
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["POST /send"].request_parameters["QueueUrl"] == "https://sqs.us-east-1.amazonaws.com/111122223333/jobs.fifo" && aws_apigatewayv2_integration.this["POST /send"].request_parameters["MessageGroupId"] == "$request.path.customer"
    error_message = "A FIFO queue must get the group."
  }
}

run "function_in_another_region" {
  command = plan

  variables {
    authorizers = { check = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:check" } } }
    routes      = { "GET /orders" = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:list-orders" }, authorizer = "check" } }
  }

  assert {
    condition     = alltrue([for permission in aws_lambda_permission.this : permission.region == "eu-west-1"]) && length(aws_lambda_permission.this) == 2 && startswith(aws_apigatewayv2_integration.this["GET /orders"].integration_uri, "arn:aws:apigateway:eu-west-1:lambda:")
    error_message = "The permission must be made in the Region of the function."
  }
}

run "services_off" {
  command   = apply
  state_key = "services"

  assert {
    condition     = length(module.service_role) == 0 && output.role_arn == null && aws_apigatewayv2_api.this.name == "shop-dev-orders"
    error_message = "The role goes and the API stays."
  }
}

run "domain" {
  command   = apply
  state_key = "domain"

  variables {
    ip_address_type = "dualstack"
    domain = {
      name                      = "api.example.com"
      base_path                 = "orders/v1"
      certificate_arn           = "arn:aws:acm:us-east-1:111122223333:certificate/11111111-1111-4111-8111-111111111111"
      ownership_certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/own"
      mutual_tls                = { truststore_uri = "s3://shop-certificates/clients.pem", truststore_version = "3" }
    }
  }

  assert {
    condition     = aws_apigatewayv2_domain_name.this[0].domain_name == "api.example.com" && aws_apigatewayv2_domain_name.this[0].routing_mode == "API_MAPPING_ONLY" && aws_apigatewayv2_domain_name.this[0].domain_name_configuration[0].certificate_arn == "arn:aws:acm:us-east-1:111122223333:certificate/11111111-1111-4111-8111-111111111111" && aws_apigatewayv2_domain_name.this[0].domain_name_configuration[0].ownership_verification_certificate_arn == "arn:aws:acm:us-east-1:111122223333:certificate/own" && aws_apigatewayv2_domain_name.this[0].domain_name_configuration[0].security_policy == "TLS_1_2" && aws_apigatewayv2_domain_name.this[0].domain_name_configuration[0].endpoint_type == "REGIONAL" && aws_apigatewayv2_domain_name.this[0].domain_name_configuration[0].ip_address_type == "dualstack" && aws_apigatewayv2_domain_name.this[0].tags["Name"] == "api.example.com"
    error_message = "The domain must have the certificate and TLS 1.2 or newer."
  }

  assert {
    condition     = aws_apigatewayv2_domain_name.this[0].mutual_tls_authentication[0].truststore_uri == "s3://shop-certificates/clients.pem" && aws_apigatewayv2_domain_name.this[0].mutual_tls_authentication[0].truststore_version == "3"
    error_message = "The domain must ask clients for a certificate."
  }

  assert {
    condition     = aws_apigatewayv2_api_mapping.this[0].api_mapping_key == "orders/v1" && aws_apigatewayv2_api_mapping.this[0].stage == "live" && aws_apigatewayv2_api_mapping.this[0].api_id == "a1b2c3d4e5" && aws_apigatewayv2_api.this.disable_execute_api_endpoint
    error_message = "The API must be on the domain only."
  }

  assert {
    condition     = output.url == "https://api.example.com/orders/v1" && output.domain_target == "d-mocked.execute-api.us-east-1.amazonaws.com" && output.domain_zone_id == "Z0123456789ABCDEFGHIJ"
    error_message = "The outputs must name the domain."
  }
}

run "shared_domain" {
  command = apply

  variables {
    domain = { name = "api.example.com", create = false, keep_default_endpoint = true }
  }

  assert {
    condition     = length(aws_apigatewayv2_domain_name.this) == 0 && aws_apigatewayv2_api_mapping.this[0].domain_name == "api.example.com" && aws_apigatewayv2_api_mapping.this[0].api_mapping_key == null && !aws_apigatewayv2_api.this.disable_execute_api_endpoint && output.url == "https://api.example.com" && output.domain_target == null && output.domain_zone_id == null
    error_message = "With create = false the domain exists already."
  }
}

run "domain_off" {
  command   = apply
  state_key = "domain"

  assert {
    condition     = length(aws_apigatewayv2_domain_name.this) == 0 && length(aws_apigatewayv2_api_mapping.this) == 0 && !aws_apigatewayv2_api.this.disable_execute_api_endpoint
    error_message = "Without domain the address of AWS works again."
  }
}

run "logs" {
  command   = apply
  state_key = "logs"

  variables {
    access_logs = { create = true }
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  assert {
    condition     = length(module.access_log_group) == 1 && aws_apigatewayv2_stage.this.access_log_settings[0].destination_arn == "arn:aws:logs:us-east-1:111122223333:log-group:mock" && jsondecode(aws_apigatewayv2_stage.this.access_log_settings[0].format).integrationErrorMessage == "$context.integrationErrorMessage" && jsondecode(aws_apigatewayv2_stage.this.access_log_settings[0].format).httpMethod == "$context.httpMethod" && !contains(keys(jsondecode(aws_apigatewayv2_stage.this.access_log_settings[0].format)), "connectionId") && data.aws_kms_key.this[0].key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "The stage must write JSON to the encrypted log group."
  }

  assert {
    condition     = length(aws_apigatewayv2_stage.this.access_log_settings[0].format) <= 3072
    error_message = "The format must fit the limit of AWS."
  }
}

run "logs_aws_key" {
  command = apply

  variables {
    access_logs = { create = true, retention_in_days = 0, format = "$context.requestId $context.status" }
    encryption  = "aws_key"
  }

  assert {
    condition     = length(data.aws_kms_key.this) == 0 && aws_apigatewayv2_stage.this.access_log_settings[0].format == "$context.requestId $context.status"
    error_message = "Your format must reach the stage, and no key is checked."
  }
}

run "logs_off" {
  command   = apply
  state_key = "logs"

  assert {
    condition     = length(module.access_log_group) == 0 && length(aws_apigatewayv2_stage.this.access_log_settings) == 0 && aws_apigatewayv2_stage.this.name == "$default"
    error_message = "The logs go and the stage stays."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alarms"
      thresholds    = { server_errors = 1, requests = 10000 }
    }
  }

  assert {
    condition     = { for key, alarm in local.alarms : key => [alarm.metric_name, alarm.threshold] } == { server_errors = ["5xx", 1], latency = ["Latency", 5000], requests = ["Count", 10000] }
    error_message = "The alarms must have their defaults or your thresholds."
  }

  assert {
    condition     = local.alarms["latency"].extended_statistic == "p99" && local.alarms["latency"].statistic == null && local.alarms["server_errors"].statistic == "Sum" && local.alarms["server_errors"].dimensions == { ApiId = "a1b2c3d4e5", Stage = "$default" }
    error_message = "The alarms must look at this API only."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["server_errors", "latency", "requests"])
    error_message = "The output must have each alarm."
  }
}

run "alarms_disabled" {
  command = apply

  variables {
    alarms = { create = true, disabled = ["server_errors", "requests"], thresholds = { client_errors = 50, requests = 10 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["client_errors", "latency"])
    error_message = "disabled must win over thresholds."
  }
}

run "alarms_off" {
  command   = apply
  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "Without create there is no alarm."
  }
}

run "websocket" {
  command   = apply
  state_key = "websocket"

  variables {
    protocol = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "$default" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:chat" } }
    }
  }

  assert {
    condition     = aws_apigatewayv2_api.this.protocol_type == "WEBSOCKET" && aws_apigatewayv2_api.this.route_selection_expression == "$request.body.action" && aws_apigatewayv2_stage.this.name == "live" && aws_apigatewayv2_stage.this.auto_deploy && aws_apigatewayv2_stage.this.default_route_settings[0].logging_level == "OFF"
    error_message = "Each change must be deployed, also a removed route, and there are no logs."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["$connect"].integration_type == "MOCK" && aws_apigatewayv2_integration.this["$connect"].integration_method == null && aws_apigatewayv2_integration.this["$connect"].request_templates["$default"] == "{\"statusCode\":200}" && aws_apigatewayv2_integration.this["$connect"].template_selection_expression == "\\$default" && aws_apigatewayv2_integration.this["$connect"].timeout_milliseconds == 29000 && aws_apigatewayv2_integration_response.this["$connect"].integration_response_key == "$default" && aws_apigatewayv2_integration_response.this["$connect"].response_templates == null
    error_message = "mock must answer with 200."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["$default"].integration_type == "AWS_PROXY" && aws_apigatewayv2_integration.this["$default"].integration_method == "POST" && aws_apigatewayv2_integration.this["$default"].payload_format_version == "1.0" && aws_apigatewayv2_integration.this["$default"].integration_subtype == null && length(aws_apigatewayv2_integration_response.this) == 1 && length(aws_apigatewayv2_route_response.this) == 0
    error_message = "The function must get the message, without an answer to the client."
  }

  assert {
    condition     = aws_lambda_permission.this["route $default"].source_arn == "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/*/$default" && aws_apigatewayv2_route.this["$default"].authorization_type == "NONE" && aws_apigatewayv2_route.this["$default"].route_response_selection_expression == null
    error_message = "Only this route may call the function."
  }

  assert {
    condition     = jsondecode(output.send_policy_json).Statement == [{ Sid = "SendToClients", Effect = "Allow", Action = ["execute-api:ManageConnections"], Resource = ["arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/live/DELETE/@connections/*", "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/live/GET/@connections/*", "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/live/POST/@connections/*"] }]
    error_message = "The policy must allow messages to the clients of this API only."
  }
}

run "websocket_complete" {
  command   = apply
  state_key = "websocket"

  variables {
    protocol                   = "WEBSOCKET"
    route_selection_expression = "$request.body.type"
    stage_name                 = "chat"
    encryption                 = "aws_key"
    access_logs                = { create = true }
    execution_logs             = { create = true, level = "INFO", full_messages = true, retention_in_days = 7 }
    domain                     = { name = "chat.example.com", base_path = "v1", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/11111111-1111-4111-8111-111111111111" }
    alarms                     = { create = true, thresholds = { client_errors = 10, connections = 20, messages = 30 } }

    authorizers = {
      token = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:check", sources = ["querystring.token", "context.connectionId"] } }
    }

    routes = {
      "$connect" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:chat" }, authorizer = "token" }
      "$default" = { mock = true, reply = true, response_template = "{ \"error\": \"unknown type\" }" }
      "ask"      = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:chat" }, reply = true, message_schema = "{ \"type\": \"object\" }", throttling = { rate = 5, burst = 10 } }
      "forward"  = { url = "https://backend.example.com/messages", timeout_seconds = 29 }
      "order"    = { aws_service = { action = "states:StartExecution", arn = "arn:aws:states:us-east-1:111122223333:stateMachine:order", body_template = "{}" }, request_parameters = { "integration.request.header.X-Source" = "'chat'" }, reply = true }
    }
  }

  assert {
    condition     = aws_apigatewayv2_api.this.route_selection_expression == "$request.body.type" && aws_apigatewayv2_stage.this.name == "chat" && aws_apigatewayv2_stage.this.default_route_settings[0].logging_level == "INFO" && aws_apigatewayv2_stage.this.default_route_settings[0].data_trace_enabled && [for setting in aws_apigatewayv2_stage.this.route_settings : [setting.route_key, setting.logging_level, setting.data_trace_enabled]] == [["ask", "INFO", true]] && length(module.execution_log_group) == 1
    error_message = "The settings and logs must reach the stage and its routes."
  }

  assert {
    condition     = contains(keys(jsondecode(aws_apigatewayv2_stage.this.access_log_settings[0].format)), "connectionId") && !contains(keys(jsondecode(aws_apigatewayv2_stage.this.access_log_settings[0].format)), "httpMethod")
    error_message = "The access logs must have the fields of a WebSocket API."
  }

  assert {
    condition     = aws_apigatewayv2_route.this["$connect"].authorization_type == "CUSTOM" && aws_apigatewayv2_authorizer.this["token"].identity_sources == toset(["route.request.querystring.token", "context.connectionId"]) && aws_apigatewayv2_authorizer.this["token"].authorizer_payload_format_version == null && aws_apigatewayv2_authorizer.this["token"].enable_simple_responses == null && aws_apigatewayv2_authorizer.this["token"].authorizer_uri == "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:check/invocations"
    error_message = "The function must check the client when it connects."
  }

  assert {
    condition     = toset(keys(aws_apigatewayv2_route_response.this)) == toset(["$default", "ask", "order"]) && aws_apigatewayv2_route_response.this["ask"].route_response_key == "$default" && aws_apigatewayv2_route.this["ask"].route_response_selection_expression == "$default"
    error_message = "reply must send the answer to the client."
  }

  assert {
    condition     = aws_apigatewayv2_model.this["ask"].schema == "{ \"type\": \"object\" }" && aws_apigatewayv2_model.this["ask"].content_type == "application/json" && can(regex("^[a-z0-9]+$", aws_apigatewayv2_model.this["ask"].name)) && aws_apigatewayv2_route.this["ask"].request_models["$default"] == aws_apigatewayv2_model.this["ask"].name && aws_apigatewayv2_route.this["ask"].model_selection_expression == "\\$default"
    error_message = "message_schema must check the messages."
  }

  assert {
    condition     = aws_apigatewayv2_integration_response.this["$default"].response_templates["$default"] == "{ \"error\": \"unknown type\" }" && aws_apigatewayv2_integration_response.this["$default"].template_selection_expression == "\\$default" && toset(keys(aws_apigatewayv2_integration_response.this)) == toset(["$default", "order"])
    error_message = "The answer of mock must reach the client."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["order"].integration_type == "AWS" && aws_apigatewayv2_integration.this["order"].integration_uri == "arn:aws:apigateway:us-east-1:states:action/StartExecution" && aws_apigatewayv2_integration.this["order"].integration_method == "POST" && aws_apigatewayv2_integration.this["order"].request_templates["$default"] == "{}" && aws_apigatewayv2_integration.this["order"].request_parameters == tomap({ "integration.request.header.X-Source" = "'chat'" }) && aws_apigatewayv2_integration.this["order"].credentials_arn == output.role_arn && aws_apigatewayv2_integration.this["order"].integration_subtype == null
    error_message = "The route must start the state machine with the role."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["forward"].integration_type == "HTTP_PROXY" && aws_apigatewayv2_integration.this["forward"].integration_method == "POST"
    error_message = "The message must go to the URL with POST."
  }

  assert {
    condition     = jsondecode(local.service_policy_json).Statement == [{ Sid = "statesStartExecution", Effect = "Allow", Action = ["states:StartExecution"], Resource = ["arn:aws:states:us-east-1:111122223333:stateMachine:order"] }]
    error_message = "The role may start only this state machine."
  }

  assert {
    condition     = output.url == "wss://chat.example.com/v1" && output.send_url == "https://chat.example.com/v1"
    error_message = "The outputs must name the domain."
  }

  assert {
    condition     = { for key, alarm in local.alarms : key => [alarm.metric_name, alarm.threshold] } == { integration_errors = ["IntegrationError", 5], execution_errors = ["ExecutionError", 1], backend_latency = ["IntegrationLatency", 5000], client_errors = ["ClientError", 10], connections = ["ConnectCount", 20], messages = ["MessageCount", 30] }
    error_message = "The alarms must be those of a WebSocket API."
  }
}

run "websocket_off" {
  command   = apply
  state_key = "websocket"

  variables {
    protocol = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "$default" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:chat" } }
    }
  }

  assert {
    condition     = length(aws_apigatewayv2_route_response.this) == 0 && length(aws_apigatewayv2_model.this) == 0 && length(module.execution_log_group) == 0 && aws_apigatewayv2_stage.this.default_route_settings[0].logging_level == "OFF" && aws_apigatewayv2_stage.this.auto_deploy
    error_message = "Everything optional goes and the API stays."
  }
}

run "china" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  variables {
    routes = {
      "GET /orders" = { lambda = { arn = "arn:aws-cn:lambda:cn-north-1:111122223333:function:list-orders" }, authorizer = "none" }
      "POST /send"  = { aws_service = { action = "sqs:SendMessage", arn = "arn:aws-cn:sqs:cn-north-1:111122223333:jobs", parameters = { MessageBody = "$request.body" }, kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111" }, authorizer = "iam" }
    }
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["GET /orders"].integration_uri == "arn:aws-cn:apigateway:cn-north-1:lambda:path/2015-03-31/functions/arn:aws-cn:lambda:cn-north-1:111122223333:function:list-orders/invocations" && aws_apigatewayv2_integration.this["POST /send"].request_parameters["QueueUrl"] == "https://sqs.cn-north-1.amazonaws.com.cn/111122223333/jobs" && strcontains(local.service_policy_json, "sqs.*.amazonaws.com.cn")
    error_message = "ARNs and addresses must be those of the partition."
  }
}

run "refuse_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "refuse_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "refuse_name" {
  command = plan

  variables {
    name = "orders-"
  }

  expect_failures = [var.name]
}

run "refuse_long_name" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "refuse_tags_count" {
  command = plan

  variables {
    tags = { for number in range(47) : "key${number}" => "value" }
  }

  expect_failures = [var.tags]
}

run "refuse_tags_value" {
  command = plan

  variables {
    tags = { "a#b" = "c" }
  }

  expect_failures = [var.tags]
}

run "refuse_tags_reserved" {
  command = plan

  variables {
    tags = { "aws:x" = "c" }
  }

  expect_failures = [var.tags]
}

run "refuse_description" {
  command = plan

  variables {
    description = join("", [for number in range(205) : "aaaaa"])
  }

  expect_failures = [var.description]
}

run "refuse_protocol" {
  command = plan

  variables {
    protocol = "REST"
  }

  expect_failures = [var.protocol]
}

run "refuse_no_routes" {
  command = plan

  variables {
    routes = {}
  }

  expect_failures = [var.routes]
}

run "refuse_route_key" {
  command = plan

  variables {
    routes = { "get /a" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_route_key_websocket" {
  command = plan

  variables {
    protocol = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "a b"      = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } }
    }
  }

  expect_failures = [var.routes]
}

run "refuse_no_target" {
  command = plan

  variables {
    routes = { "GET /a" = { authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_two_targets" {
  command = plan

  variables {
    routes = { "GET /a" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, url = "https://example.com", authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_no_authorizer" {
  command = plan

  variables {
    routes = { "GET /a" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
  }

  expect_failures = [var.routes]
}

run "refuse_websocket_no_connect" {
  command = plan

  variables {
    protocol = "WEBSOCKET"
    routes   = { "$default" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
  }

  expect_failures = [var.routes]
}

run "refuse_websocket_connect_open" {
  command = plan

  variables {
    protocol = "WEBSOCKET"
    routes   = { "$connect" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
  }

  expect_failures = [var.routes]
}

run "refuse_websocket_authorizer_on_message" {
  command = plan

  variables {
    protocol = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, authorizer = "iam" }
    }
  }

  expect_failures = [var.routes]
}

run "refuse_unknown_authorizer" {
  command = plan

  variables {
    routes = { "GET /a" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, authorizer = "users" } }
  }

  expect_failures = [var.routes]
}

run "refuse_scopes_without_jwt" {
  command = plan

  variables {
    routes = { "GET /a" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, authorizer = "iam", scopes = ["read"] } }
  }

  expect_failures = [var.routes]
}

run "refuse_lambda_arn" {
  command = plan

  variables {
    routes = { "GET /a" = { lambda = { arn = "list-orders" }, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_plain_url" {
  command = plan

  variables {
    routes = { "GET /a" = { url = "http://example.com", authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_private_websocket" {
  command = plan

  variables {
    protocol = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { private = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/app/web/50dc6c495c0c9188/0467ef3c8400ae65", vpc_link = "main", plain_http = true } }
    }
  }

  expect_failures = [var.routes]
}

run "refuse_private_arn" {
  command = plan

  variables {
    vpc_links = { main = { existing = { id = "abc123" } } }
    routes    = { "GET /a" = { private = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/web/1", vpc_link = "main", plain_http = true }, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_private_unknown_link" {
  command = plan

  variables {
    routes    = { "GET /a" = { private = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/app/web/50dc6c495c0c9188/0467ef3c8400ae65", vpc_link = "other", plain_http = true }, authorizer = "none" } }
    vpc_links = { main = { subnet_ids = ["subnet-1", "subnet-2"], security_group_ids = ["sg-1"] } }
  }

  expect_failures = [var.routes]
}

run "refuse_private_no_tls" {
  command = plan

  variables {
    vpc_links = { main = { existing = { id = "abc123" } } }
    routes    = { "GET /a" = { private = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/app/web/50dc6c495c0c9188/0467ef3c8400ae65", vpc_link = "main" }, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_private_tls_and_plain" {
  command = plan

  variables {
    vpc_links = { main = { existing = { id = "abc123" } } }
    routes    = { "GET /a" = { private = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/app/web/50dc6c495c0c9188/0467ef3c8400ae65", vpc_link = "main", tls_server_name = "a.example.com", plain_http = true }, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_service_other_arn" {
  command = plan

  variables {
    routes = { "GET /a" = { aws_service = { action = "sqs:PurgeQueue", arn = "arn:aws:states:us-east-1:111122223333:stateMachine:order" }, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_service_new_event_bus" {
  command = plan

  variables {
    routes = { "GET /a" = { aws_service = { action = "events:PutEvents", arn = "arn:aws:events:us-east-1:111122223333:event-busv2/orders/EXAMPLE1234567890abcdef", parameters = { Detail = "a", DetailType = "b", Source = "c" } }, authorizer = "iam" } }
  }

  expect_failures = [var.routes]
}

run "refuse_service_wildcard" {
  command = plan

  variables {
    protocol = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { aws_service = { action = "states:*", arn = "arn:aws:states:us-east-1:111122223333:stateMachine:order", body_template = "{}" } }
    }
  }

  expect_failures = [var.routes]
}

run "refuse_service_fifo_without_group" {
  command = plan

  variables {
    routes = { "POST /send" = { aws_service = { action = "sqs:SendMessage", arn = "arn:aws:sqs:us-east-1:111122223333:jobs.fifo", parameters = { MessageBody = "$request.body" } }, authorizer = "iam" } }
  }

  expect_failures = [var.routes]
}

run "refuse_service_action" {
  command = plan

  variables {
    routes = { "GET /a" = { aws_service = { action = "dynamodb:PutItem", arn = "arn:aws:dynamodb:us-east-1:111122223333:table/a" }, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_service_missing_parameter" {
  command = plan

  variables {
    routes = { "GET /a" = { aws_service = { action = "sqs:SendMessage", arn = "arn:aws:sqs:eu-west-1:444455556666:jobs" }, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_service_unknown_parameter" {
  command = plan

  variables {
    routes = { "GET /a" = { aws_service = { action = "sqs:SendMessage", arn = "arn:aws:sqs:eu-west-1:444455556666:jobs", parameters = { MessageBody = "a", QueueUrl = "$request.header.url" } }, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_service_template_http" {
  command = plan

  variables {
    routes = { "GET /a" = { aws_service = { action = "sqs:PurgeQueue", arn = "arn:aws:sqs:eu-west-1:444455556666:jobs", body_template = "{}" }, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_service_no_template" {
  command = plan

  variables {
    protocol = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { aws_service = { action = "states:StartExecution", arn = "arn:aws:states:us-east-1:111122223333:stateMachine:order" } }
    }
  }

  expect_failures = [var.routes]
}

run "refuse_service_parameters_websocket" {
  command = plan

  variables {
    protocol = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { aws_service = { action = "states:StartExecution", arn = "arn:aws:states:us-east-1:111122223333:stateMachine:order", body_template = "{}", parameters = { Input = "a" } } }
    }
  }

  expect_failures = [var.routes]
}

run "refuse_service_key" {
  command = plan

  variables {
    routes = { "GET /a" = { aws_service = { action = "sqs:PurgeQueue", arn = "arn:aws:sqs:eu-west-1:444455556666:jobs", kms_key_arn = "alias/a" }, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_method_lambda" {
  command = plan

  variables {
    routes = { "GET /a" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, method = "GET", authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_method_value" {
  command = plan

  variables {
    routes = { "GET /a" = { url = "https://example.com", method = "FETCH", authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_timeout_low" {
  command = plan

  variables {
    routes = { "GET /a" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, timeout_seconds = 0.049, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_timeout_http" {
  command = plan

  variables {
    routes = { "GET /a" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, timeout_seconds = 30.001, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_timeout_websocket" {
  command = plan

  variables {
    protocol = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, timeout_seconds = 29.001 }
    }
  }

  expect_failures = [var.routes]
}

run "refuse_route_throttling" {
  command = plan

  variables {
    routes = { "GET /a" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, throttling = { rate = 0, burst = 1 }, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_request_parameters_service" {
  command = plan

  variables {
    routes = { "GET /a" = { aws_service = { action = "sqs:PurgeQueue", arn = "arn:aws:sqs:eu-west-1:444455556666:jobs" }, request_parameters = { "overwrite:path" = "/" }, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_response_status" {
  command = plan

  variables {
    routes = { "GET /a" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, response_parameters = { "100" = { "overwrite:statuscode" = "200" } }, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_response_parameters_websocket" {
  command = plan

  variables {
    protocol = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, response_parameters = { "200" = { "overwrite:statuscode" = "201" } } }
    }
  }

  expect_failures = [var.routes]
}

run "refuse_mock_http" {
  command = plan

  variables {
    routes = { "GET /a" = { mock = true, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_reply_http" {
  command = plan

  variables {
    routes = { "GET /a" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, reply = true, authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_schema_http" {
  command = plan

  variables {
    routes = { "GET /a" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, message_schema = "{}", authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_response_template_http" {
  command = plan

  variables {
    routes = { "GET /a" = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, response_template = "{}", authorizer = "none" } }
  }

  expect_failures = [var.routes]
}

run "refuse_response_template_lambda" {
  command = plan

  variables {
    protocol = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, response_template = "{}" }
    }
  }

  expect_failures = [var.routes]
}

run "refuse_schema_json" {
  command = plan

  variables {
    protocol = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, message_schema = "{" }
    }
  }

  expect_failures = [var.routes]
}

run "refuse_authorizer_label" {
  command = plan

  variables {
    authorizers = { iam = { jwt = { issuer = "https://login.example.com", audiences = ["a"] } } }
  }

  expect_failures = [var.authorizers]
}

run "refuse_authorizer_both" {
  command = plan

  variables {
    authorizers = { a = { jwt = { issuer = "https://login.example.com", audiences = ["a"] }, lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
  }

  expect_failures = [var.authorizers]
}

run "refuse_authorizer_empty" {
  command = plan

  variables {
    authorizers = { a = {} }
  }

  expect_failures = [var.authorizers]
}

run "refuse_jwt_websocket" {
  command = plan

  variables {
    authorizers = { a = { jwt = { issuer = "https://login.example.com", audiences = ["a"] } } }
    protocol    = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } }
    }
  }

  expect_failures = [var.authorizers]
}

run "refuse_jwt_issuer" {
  command = plan

  variables {
    authorizers = { a = { jwt = { issuer = "login.example.com", audiences = ["a"] } } }
  }

  expect_failures = [var.authorizers]
}

run "refuse_jwt_audiences" {
  command = plan

  variables {
    authorizers = { a = { jwt = { issuer = "https://login.example.com", audiences = [] } } }
  }

  expect_failures = [var.authorizers]
}

run "refuse_authorizer_arn" {
  command = plan

  variables {
    authorizers = { a = { lambda = { arn = "check" } } }
  }

  expect_failures = [var.authorizers]
}

run "refuse_authorizer_simple_websocket" {
  command = plan

  variables {
    authorizers = { a = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a", simple_response = true } } }
    protocol    = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } }
    }
  }

  expect_failures = [var.authorizers]
}

run "refuse_authorizer_cache_websocket" {
  command = plan

  variables {
    authorizers = { a = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a", cache_seconds = 10 } } }
    protocol    = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } }
    }
  }

  expect_failures = [var.authorizers]
}

run "refuse_authorizer_cache" {
  command = plan

  variables {
    authorizers = { a = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a", cache_seconds = 3601 } } }
  }

  expect_failures = [var.authorizers]
}

run "refuse_authorizer_cache_without_source" {
  command = plan

  variables {
    authorizers = { a = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a", cache_seconds = 10, sources = [] } } }
  }

  expect_failures = [var.authorizers]
}

run "refuse_source" {
  command = plan

  variables {
    authorizers = { a = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a", sources = ["$request.header.A"] } } }
  }

  expect_failures = [var.authorizers]
}

run "refuse_jwt_two_sources" {
  command = plan

  variables {
    authorizers = { a = { jwt = { issuer = "https://login.example.com", audiences = ["a"], sources = ["header.A", "header.B"] } } }
  }

  expect_failures = [var.authorizers]
}

run "refuse_selection_http" {
  command = plan

  variables {
    route_selection_expression = "$request.body.action"
  }

  expect_failures = [var.route_selection_expression]
}

run "refuse_selection_value" {
  command = plan

  variables {
    route_selection_expression = "action"
    protocol                   = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } }
    }
  }

  expect_failures = [var.route_selection_expression]
}

run "refuse_cors_websocket" {
  command = plan

  variables {
    cors     = { allow_origins = ["*"] }
    protocol = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } }
    }
  }

  expect_failures = [var.cors]
}

run "refuse_cors_origin" {
  command = plan

  variables {
    cors = { allow_origins = ["https://www.example.com/"] }
  }

  expect_failures = [var.cors]
}

run "refuse_cors_credentials" {
  command = plan

  variables {
    cors = { allow_origins = ["*"], allow_credentials = true }
  }

  expect_failures = [var.cors]
}

run "refuse_cors_method" {
  command = plan

  variables {
    cors = { allow_origins = ["*"], allow_methods = ["get"] }
  }

  expect_failures = [var.cors]
}

run "refuse_cors_age" {
  command = plan

  variables {
    cors = { allow_origins = ["*"], max_age_seconds = 86401 }
  }

  expect_failures = [var.cors]
}

run "refuse_stage_name" {
  command = plan

  variables {
    stage_name = "a b"
  }

  expect_failures = [var.stage_name]
}

run "refuse_stage_name_websocket" {
  command = plan

  variables {
    stage_name = "$default"
    protocol   = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } }
    }
  }

  expect_failures = [var.stage_name]
}

run "refuse_throttling_rate" {
  command = plan

  variables {
    throttling = { rate = 0, burst = 1 }
  }

  expect_failures = [var.throttling]
}

run "refuse_throttling_burst" {
  command = plan

  variables {
    throttling = { rate = 1, burst = 1.5 }
  }

  expect_failures = [var.throttling]
}

run "refuse_ip_address_type" {
  command = plan

  variables {
    ip_address_type = "ipv6"
  }

  expect_failures = [var.ip_address_type]
}

run "refuse_domain_name" {
  command = plan

  variables {
    domain = { name = "https://api.example.com", create = false }
  }

  expect_failures = [var.domain]
}

run "refuse_domain_path" {
  command = plan

  variables {
    domain = { name = "api.example.com", create = false, base_path = "/orders" }
  }

  expect_failures = [var.domain]
}

run "refuse_domain_path_websocket" {
  command = plan

  variables {
    domain   = { name = "api.example.com", create = false, base_path = "a/b" }
    protocol = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } }
    }
  }

  expect_failures = [var.domain]
}

run "refuse_domain_certificate" {
  command = plan

  variables {
    domain = { name = "api.example.com", certificate_arn = "a" }
  }

  expect_failures = [var.domain]
}

run "refuse_domain_mutual_tls_shared" {
  command = plan

  variables {
    domain = { name = "api.example.com", create = false, mutual_tls = { truststore_uri = "s3://a/b.pem" } }
  }

  expect_failures = [var.domain]
}

run "refuse_domain_truststore" {
  command = plan

  variables {
    domain = { name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/11111111-1111-4111-8111-111111111111", mutual_tls = { truststore_uri = "https://a/b.pem" } }
  }

  expect_failures = [var.domain]
}

run "refuse_domain_without_certificate" {
  command = plan

  variables {
    domain = { name = "api.example.com" }
  }

  expect_failures = [var.domain]
}

run "refuse_domain_existing_with_certificate" {
  command = plan

  variables {
    domain = { name = "api.example.com", create = false, certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/11111111-1111-4111-8111-111111111111" }
  }

  expect_failures = [var.domain]
}

run "refuse_domain_mutual_tls_with_default_endpoint" {
  command = plan

  variables {
    domain = {
      name                  = "api.example.com"
      certificate_arn       = "arn:aws:acm:us-east-1:111122223333:certificate/11111111-1111-4111-8111-111111111111"
      keep_default_endpoint = true
      mutual_tls            = { truststore_uri = "s3://shop-certificates/clients.pem" }
    }
  }

  expect_failures = [var.domain]
}

run "refuse_vpc_link_websocket" {
  command = plan

  variables {
    vpc_links = { main = { subnet_ids = ["subnet-1", "subnet-2"], security_group_ids = ["sg-1"] } }
    protocol  = "WEBSOCKET"
    routes = {
      "$connect" = { mock = true, authorizer = "none" }
      "x"        = { lambda = { arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } }
    }
  }

  expect_failures = [var.vpc_links]
}

run "refuse_vpc_link_one_subnet" {
  command = plan

  variables {
    vpc_links = { main = { subnet_ids = ["subnet-1"], security_group_ids = ["sg-1"] } }
  }

  expect_failures = [var.vpc_links]
}

run "refuse_vpc_link_existing_and_new" {
  command = plan

  variables {
    vpc_links = { main = { existing = { id = "abc123" }, subnet_ids = ["subnet-1", "subnet-2"], security_group_ids = ["sg-1"] } }
  }

  expect_failures = [var.vpc_links]
}

run "refuse_role_arn" {
  command = plan

  variables {
    role = { arn = "own" }
  }

  expect_failures = [var.role]
}

run "refuse_policy_arns" {
  command = plan

  variables {
    managed_policy_arns = ["more"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "refuse_policy_arns_own_role" {
  command = plan

  variables {
    role                = { arn = "arn:aws:iam::111122223333:role/own" }
    managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "refuse_boundary" {
  command = plan

  variables {
    permissions_boundary_arn = "limit"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "refuse_boundary_own_role" {
  command = plan

  variables {
    role                     = { arn = "arn:aws:iam::111122223333:role/own" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/more"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "refuse_access_logs_days" {
  command = plan

  variables {
    access_logs = { retention_in_days = 2 }
  }

  expect_failures = [var.access_logs]
}

run "refuse_access_logs_format" {
  command = plan

  variables {
    access_logs = { format = "a\nb" }
  }

  expect_failures = [var.access_logs]
}

run "refuse_execution_logs_http" {
  command = plan

  variables {
    execution_logs = { create = true }
    encryption     = "aws_key"
  }

  expect_failures = [var.execution_logs]
}

run "refuse_execution_logs_level" {
  command = plan

  variables {
    execution_logs = { level = "OFF" }
  }

  expect_failures = [var.execution_logs]
}

run "refuse_execution_logs_days" {
  command = plan

  variables {
    execution_logs = { retention_in_days = 2 }
  }

  expect_failures = [var.execution_logs]
}

run "refuse_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "refuse_key_alias" {
  command = plan

  variables {
    access_logs = { create = true }
    kms_key_arn = "alias/a"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuse_key_missing" {
  command = plan

  variables {
    access_logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "refuse_key_without_logs" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuse_alarms_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "a" }
  }

  expect_failures = [var.alarms]
}

run "refuse_alarms_key" {
  command = plan

  variables {
    alarms = { disabled = ["connections"] }
  }

  expect_failures = [var.alarms]
}

run "refuse_alarms_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { latency = 0 } }
  }

  expect_failures = [var.alarms]
}

run "refuse_key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Disabled", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  variables {
    access_logs = { create = true }
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuse_key_of_aws" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  variables {
    access_logs = { create = true }
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuse_key_spec" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  variables {
    access_logs = { create = true }
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuse_key_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "GENERATE_VERIFY_MAC", aws_account_id = "111122223333" }
  }

  variables {
    access_logs = { create = true }
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuse_key_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "444455556666" }
  }

  variables {
    access_logs = { create = true }
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuse_key_region" {
  command = plan

  variables {
    access_logs = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}
