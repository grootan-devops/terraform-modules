# Unit tests with a mock AWS provider (account 111122223333, us-east-1). Nothing reaches AWS.
# Positive runs apply against the mock; negative runs plan and expect one failing object each.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLE"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0f0e0d0c-0b0a-4908-8706-050403020100"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  # Subnets found in the link's vpc_id. The positive runs use these two IDs.
  mock_data "aws_subnets" {
    defaults = {
      ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
    }
  }

  mock_resource "aws_apigatewayv2_api" {
    defaults = {
      id            = "a1b2c3d4e5"
      arn           = "arn:aws:apigateway:us-east-1::/apis/a1b2c3d4e5"
      execution_arn = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5"
      api_endpoint  = "https://a1b2c3d4e5.execute-api.us-east-1.amazonaws.com"
    }
  }

  mock_resource "aws_apigatewayv2_stage" {
    defaults = {
      arn           = "arn:aws:apigateway:us-east-1::/apis/a1b2c3d4e5/stages/live"
      execution_arn = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/live"
      invoke_url    = "https://a1b2c3d4e5.execute-api.us-east-1.amazonaws.com/live"
    }
  }

  mock_resource "aws_apigatewayv2_authorizer" {
    defaults = {
      id = "auth123"
    }
  }

  mock_resource "aws_apigatewayv2_integration" {
    defaults = {
      id = "int1234"
    }
  }

  mock_resource "aws_apigatewayv2_deployment" {
    defaults = {
      id = "dep1234"
    }
  }

  mock_resource "aws_apigatewayv2_domain_name" {
    defaults = {
      arn = "arn:aws:apigateway:us-east-1::/domainnames/api.example.com"
    }
  }

  mock_resource "aws_apigatewayv2_vpc_link" {
    defaults = {
      id  = "vl1234"
      arn = "arn:aws:apigateway:us-east-1::/vpclinks/vl1234"
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id  = "sg-0aaaabbbbccccdddd"
      arn = "arn:aws:ec2:us-east-1:111122223333:security-group/sg-0aaaabbbbccccdddd"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/apigateway/shop-dev-orders"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-dev-orders"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0f0e0d0c-0b0a-4908-8706-050403020100"

  integrations = {
    orders = {
      lambda = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-api/invocations" }
    }
  }

  routes = {
    list = {
      route_key     = "GET /orders"
      integration   = "orders"
      authorization = { type = "AWS_IAM" }
    }
  }
}

# ---------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------

run "http_minimal" {
  variables {
    authorizers = {
      cognito = {
        jwt = {
          issuer   = "https://cognito-idp.us-east-1.amazonaws.com/us-east-1_EXAMPLE"
          audience = ["1example23456789"]
        }
      }
    }
    routes = {
      list = {
        route_key     = "GET /orders"
        integration   = "orders"
        authorization = { type = "JWT", authorizer = "cognito", scopes = ["orders/read"] }
      }
    }
  }

  assert {
    condition     = aws_apigatewayv2_api.this.name == "shop-dev-orders" && aws_apigatewayv2_api.this.protocol_type == "HTTP"
    error_message = "The API must be HTTP and named <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["orders"].integration_type == "AWS_PROXY" && aws_apigatewayv2_integration.this["orders"].payload_format_version == "2.0" && aws_apigatewayv2_integration.this["orders"].integration_method == "POST"
    error_message = "A Lambda target on HTTP must derive AWS_PROXY, payload 2.0 and POST."
  }

  assert {
    condition     = aws_apigatewayv2_authorizer.this["cognito"].authorizer_type == "JWT" && aws_apigatewayv2_authorizer.this["cognito"].identity_sources == toset(["$request.header.Authorization"])
    error_message = "A jwt authorizer must be type JWT with the Authorization header as identity source."
  }

  assert {
    condition     = aws_apigatewayv2_route.this["list"].authorization_type == "JWT" && aws_apigatewayv2_route.this["list"].authorizer_id == "auth123" && aws_apigatewayv2_route.this["list"].target == "integrations/int1234"
    error_message = "The route must use the JWT authorizer and target the integration."
  }

  assert {
    condition     = aws_apigatewayv2_stage.this["default"].name == "$default" && aws_apigatewayv2_stage.this["default"].auto_deploy && length(aws_apigatewayv2_deployment.this) == 0
    error_message = "The default stage must be $default with auto deploy and no manual deployment."
  }

  assert {
    condition     = aws_apigatewayv2_stage.this["default"].default_route_settings[0].throttling_rate_limit == 100 && aws_apigatewayv2_stage.this["default"].default_route_settings[0].throttling_burst_limit == 200
    error_message = "Stage throttling must default to rate 100 and burst 200."
  }

  assert {
    condition     = aws_lambda_permission.integration["orders"].function_name == "arn:aws:lambda:us-east-1:111122223333:function:orders-api" && aws_lambda_permission.integration["orders"].qualifier == null && aws_lambda_permission.integration["orders"].source_arn == "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/*" && aws_lambda_permission.integration["orders"].principal == "apigateway.amazonaws.com"
    error_message = "The Lambda permission must grant apigateway.amazonaws.com on <execution_arn>/* for the unqualified function."
  }

  assert {
    condition     = output.access_log_group_name == "/aws/apigateway/shop-dev-orders" && aws_apigatewayv2_stage.this["default"].access_log_settings[0].destination_arn == output.access_log_group_arn
    error_message = "The stage must log to the child log group /aws/apigateway/<rendered_name>."
  }

  assert {
    condition     = strcontains(aws_apigatewayv2_stage.this["default"].access_log_settings[0].format, "$context.stage") && strcontains(aws_apigatewayv2_stage.this["default"].access_log_settings[0].format, "$context.httpMethod")
    error_message = "The default HTTP access log format must be the AWS JSON example plus $context.stage."
  }

  assert {
    condition     = output.alarm_arns == {} && output.kms_key_arn == var.kms_key_arn && output.endpoint == "https://a1b2c3d4e5.execute-api.us-east-1.amazonaws.com"
    error_message = "Alarms off must give {}; kms_key_arn and endpoint must be set."
  }

  assert {
    condition     = keys(output.stage_arns) == ["default"] && output.authorizer_source_arns == {} && output.custom_domains == {} && output.vpc_link_ids == {}
    error_message = "Map outputs must be keyed by input keys and empty when unused."
  }
}

run "governance_tags_win" {
  variables {
    tags = {
      Name        = "caller"
      Application = "caller"
      Environment = "caller"
      ManagedBy   = "caller"
      CostCentre  = "1234"
    }
  }

  assert {
    condition     = aws_apigatewayv2_api.this.tags["Name"] == "shop-dev-orders" && aws_apigatewayv2_api.this.tags["Application"] == "shop" && aws_apigatewayv2_api.this.tags["Environment"] == "dev" && aws_apigatewayv2_api.this.tags["ManagedBy"] == "Terraform" && aws_apigatewayv2_api.this.tags["CostCentre"] == "1234"
    error_message = "Governance tags must override caller tags; other caller tags stay."
  }

  assert {
    condition     = aws_apigatewayv2_stage.this["default"].tags["Name"] == "shop-dev-orders-default"
    error_message = "The stage Name tag must be <rendered>-<stage key>."
  }
}

run "http_complete" {
  variables {
    api = {
      description                  = "Orders API"
      ip_address_type              = "dualstack"
      disable_execute_api_endpoint = true
      cors = {
        allow_origins = ["https://shop.example.com"]
        allow_methods = ["GET", "POST"]
        max_age       = 300
      }
    }
    authorizers = {
      custom = {
        lambda = {
          invoke_arn       = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-auth:live/invocations"
          identity_sources = ["$request.header.Authorization"]
          simple_responses = true
        }
      }
    }
    vpc_links = {
      private = {
        network = {
          vpc_id     = "vpc-0123456789abcdef0"
          subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
        }
        egress_rules = {
          alb = { security_group_id = "sg-0123456789abcdef0", port = 443 }
        }
      }
    }
    integrations = {
      orders = {
        lambda = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-api/invocations" }
      }
      inventory = {
        load_balancer   = { listener_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/app/inventory/50dc6c495c0c9188/f2f7dc8efc522ab2" }
        vpc_link        = "private"
        tls_server_name = "inventory.internal.example.com"
        response_parameters = {
          "500" = { "overwrite:statuscode" = "502" }
        }
      }
      enqueue = {
        aws_service = {
          subtype         = "SQS-SendMessage"
          credentials_arn = "arn:aws:iam::111122223333:role/orders-apigw-sqs"
        }
        request_parameters = {
          QueueUrl    = "https://sqs.us-east-1.amazonaws.com/111122223333/orders"
          MessageBody = "$request.body"
        }
      }
    }
    routes = {
      list = {
        route_key     = "GET /orders"
        integration   = "orders"
        authorization = { type = "CUSTOM", authorizer = "custom" }
      }
      stock = {
        route_key     = "GET /inventory/{id}"
        integration   = "inventory"
        authorization = { type = "AWS_IAM" }
      }
      submit = {
        route_key     = "POST /orders"
        integration   = "enqueue"
        authorization = { type = "CUSTOM", authorizer = "custom" }
      }
    }
    stages = {
      default = {
        name       = "$default"
        throttling = { rate_limit = 50, burst_limit = 100 }
      }
      v1 = {
        variables = { backend = "blue" }
        route_settings = {
          submit = { route_key = "POST /orders", throttling_rate_limit = 10, throttling_burst_limit = 20 }
        }
      }
    }
    custom_domains = {
      public = {
        domain_name     = "api.example.com"
        certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        mutual_tls      = { truststore_uri = "s3://truststores-example/api/truststore.pem" }
        mappings = {
          root = { stage = "default" }
          v1   = { stage = "v1", base_path = "v1" }
        }
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts"
      disabled      = ["http_4xx__v1"]
      thresholds    = { http_5xx__default = 10 }
    }
  }

  assert {
    condition     = aws_apigatewayv2_api.this.disable_execute_api_endpoint && aws_apigatewayv2_api.this.ip_address_type == "dualstack" && aws_apigatewayv2_api.this.cors_configuration[0].allow_origins == toset(["https://shop.example.com"])
    error_message = "API settings and CORS must pass through."
  }

  assert {
    condition     = aws_apigatewayv2_authorizer.this["custom"].authorizer_type == "REQUEST" && aws_apigatewayv2_authorizer.this["custom"].authorizer_payload_format_version == "2.0" && aws_apigatewayv2_authorizer.this["custom"].authorizer_result_ttl_in_seconds == 300 && aws_apigatewayv2_authorizer.this["custom"].enable_simple_responses
    error_message = "An HTTP Lambda authorizer with identity sources must be REQUEST, payload 2.0, TTL 300."
  }

  assert {
    condition     = aws_lambda_permission.authorizer["custom"].function_name == "arn:aws:lambda:us-east-1:111122223333:function:orders-auth" && aws_lambda_permission.authorizer["custom"].qualifier == "live" && aws_lambda_permission.authorizer["custom"].source_arn == "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/authorizers/auth123"
    error_message = "The authorizer permission must parse the alias and use <execution_arn>/authorizers/<id>."
  }

  assert {
    condition     = output.authorizer_source_arns == { custom = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/authorizers/auth123" }
    error_message = "authorizer_source_arns must list Lambda authorizers."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["inventory"].connection_type == "VPC_LINK" && aws_apigatewayv2_integration.this["inventory"].connection_id == "vl1234" && aws_apigatewayv2_integration.this["inventory"].integration_type == "HTTP_PROXY" && aws_apigatewayv2_integration.this["inventory"].integration_method == "ANY" && aws_apigatewayv2_integration.this["inventory"].tls_config[0].server_name_to_verify == "inventory.internal.example.com"
    error_message = "A private ALB integration must use the VPC link, HTTP_PROXY, ANY and the TLS server name."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["enqueue"].integration_type == "AWS_PROXY" && aws_apigatewayv2_integration.this["enqueue"].integration_subtype == "SQS-SendMessage" && aws_apigatewayv2_integration.this["enqueue"].credentials_arn == "arn:aws:iam::111122223333:role/orders-apigw-sqs" && aws_apigatewayv2_integration.this["enqueue"].payload_format_version == "1.0"
    error_message = "An AWS-service integration must be AWS_PROXY with subtype, caller role and payload 1.0."
  }

  assert {
    condition     = length(aws_lambda_permission.integration) == 1 && length(aws_lambda_permission.authorizer) == 1
    error_message = "Only Lambda integrations and Lambda authorizers get a permission."
  }

  assert {
    condition     = aws_security_group.vpc_link["private"].vpc_id == "vpc-0123456789abcdef0" && aws_vpc_security_group_egress_rule.vpc_link["private/alb"].referenced_security_group_id == "sg-0123456789abcdef0" && aws_vpc_security_group_egress_rule.vpc_link["private/alb"].from_port == 443 && aws_vpc_security_group_egress_rule.vpc_link["private/alb"].ip_protocol == "tcp"
    error_message = "The VPC link security group must allow egress only to the listed target group and port."
  }

  assert {
    condition     = aws_security_group.vpc_link["private"].name_prefix == "shop-dev-orders-vpc-link-private-" && aws_security_group.vpc_link["private"].tags["Name"] == "shop-dev-orders-vpc-link-private"
    error_message = "The VPC link security group must use name_prefix (safe with create_before_destroy) and keep the rendered Name tag."
  }

  assert {
    condition     = aws_apigatewayv2_vpc_link.this["private"].security_group_ids == toset(["sg-0aaaabbbbccccdddd"]) && aws_apigatewayv2_vpc_link.this["private"].name == "shop-dev-orders-private"
    error_message = "The VPC link must use its own security group and the rendered name."
  }

  assert {
    condition     = output.vpc_link_security_group_ids == { private = "sg-0aaaabbbbccccdddd" } && output.vpc_link_arns == { private = "arn:aws:apigateway:us-east-1::/vpclinks/vl1234" }
    error_message = "VPC link outputs must be keyed by vpc_links key."
  }

  assert {
    condition     = aws_apigatewayv2_domain_name.this["public"].routing_mode == "API_MAPPING_ONLY" && aws_apigatewayv2_domain_name.this["public"].domain_name_configuration[0].security_policy == "TLS_1_2" && aws_apigatewayv2_domain_name.this["public"].domain_name_configuration[0].endpoint_type == "REGIONAL" && aws_apigatewayv2_domain_name.this["public"].mutual_tls_authentication[0].truststore_uri == "s3://truststores-example/api/truststore.pem"
    error_message = "The custom domain must be REGIONAL, TLS 1.2, API mapping only, with mTLS."
  }

  assert {
    condition     = length(aws_apigatewayv2_api_mapping.this) == 2 && aws_apigatewayv2_api_mapping.this["public/v1"].api_mapping_key == "v1" && aws_apigatewayv2_api_mapping.this["public/root"].api_mapping_key == null
    error_message = "Each mapping must map its stage with the given base path."
  }

  assert {
    condition     = output.custom_domains["public"].arn == "arn:aws:apigateway:us-east-1::/domainnames/api.example.com"
    error_message = "custom_domains must expose the created domain."
  }

  assert {
    condition     = aws_apigatewayv2_stage.this["v1"].name == "v1" && aws_apigatewayv2_stage.this["v1"].stage_variables["backend"] == "blue" && aws_apigatewayv2_stage.this["default"].default_route_settings[0].throttling_rate_limit == 50
    error_message = "Stage names default to the key; variables and throttling pass through."
  }

  assert {
    condition     = aws_apigatewayv2_stage.this["v1"].default_route_settings[0].throttling_rate_limit == 100 && aws_apigatewayv2_stage.this["v1"].default_route_settings[0].throttling_burst_limit == 200 && aws_apigatewayv2_stage.this["v1"].default_route_settings[0].detailed_metrics_enabled == false
    error_message = "An explicit stage without throttling must get the same module defaults as the implicit $default stage (100/200, detailed metrics off)."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["http_5xx__default", "http_4xx__default", "latency_p99__default", "integration_latency_p99__default", "http_5xx__v1", "latency_p99__v1", "integration_latency_p99__v1"])
    error_message = "HTTP alarms must exist per stage, minus the disabled key."
  }

  assert {
    condition     = module.alarms.alarm_names["http_5xx__default"] == "shop-dev-orders-http_5xx__default"
    error_message = "Alarm names must be <rendered>-<key>."
  }

  assert {
    condition     = local.alarm_definitions["http_5xx__default"].threshold == 10 && local.alarm_definitions["http_5xx__v1"].threshold == 5 && local.alarm_definitions["http_5xx__default"].dimensions == { ApiId = "a1b2c3d4e5", Stage = "$default" } && local.alarm_definitions["latency_p99__v1"].extended_statistic == "p99"
    error_message = "Thresholds must be overridable by key; dimensions must be ApiId and the stage name."
  }
}

run "alarm_child_receives_topic_and_dimensions" {
  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts"
    }
  }

  # A root test cannot read resources inside a child module, so these check the map handed to the child.
  assert {
    condition     = local.alarm_definitions["http_5xx__default"].dimensions == { ApiId = "a1b2c3d4e5", Stage = "$default" } && local.alarm_definitions["http_5xx__default"].namespace == "AWS/ApiGateway" && local.alarm_definitions["http_5xx__default"].treat_missing_data == "notBreaching"
    error_message = "The alarm child must receive the AWS/ApiGateway namespace, the ApiId and Stage dimensions and notBreaching."
  }

  assert {
    condition     = local.alarm_sns_topic_arn == "arn:aws:sns:us-east-1:111122223333:alerts" && length(module.alarms.alarm_arns) == 4 && module.alarms.alarm_names["latency_p99__default"] == "shop-dev-orders-latency_p99__default"
    error_message = "The alarm child must create the four HTTP alarms of the stage with the caller's topic."
  }
}

run "http_manual_deployment" {
  variables {
    stages = {
      live = { auto_deploy = false }
    }
    deployment = {
      description = "Release 42"
      triggers    = { release = "42" }
    }
  }

  assert {
    condition     = length(aws_apigatewayv2_deployment.this) == 1 && aws_apigatewayv2_stage.this["live"].deployment_id == "dep1234" && !aws_apigatewayv2_stage.this["live"].auto_deploy
    error_message = "A manual stage must use the module's deployment."
  }

  assert {
    condition     = aws_apigatewayv2_deployment.this[0].triggers["release"] == "42" && length(aws_apigatewayv2_deployment.this[0].triggers["module_configuration"]) == 40
    error_message = "Deployment triggers must merge caller keys with the module hash."
  }
}

run "websocket_minimal" {
  variables {
    api = {
      protocol_type              = "WEBSOCKET"
      route_selection_expression = "$request.body.action"
    }
    integrations = {
      handler = {
        lambda = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:chat/invocations" }
      }
    }
    routes = {
      connect    = { route_key = "$connect", integration = "handler", authorization = { type = "NONE" } }
      disconnect = { route_key = "$disconnect", integration = "handler", authorization = { type = "NONE" } }
      default    = { route_key = "$default", integration = "handler", authorization = { type = "NONE" } }
    }
    stages = {
      live = {}
    }
  }

  assert {
    condition     = aws_apigatewayv2_api.this.protocol_type == "WEBSOCKET" && aws_apigatewayv2_api.this.route_selection_expression == "$request.body.action"
    error_message = "The API must be WEBSOCKET with the route selection expression."
  }

  assert {
    condition     = !aws_apigatewayv2_stage.this["live"].auto_deploy && length(aws_apigatewayv2_deployment.this) == 1 && aws_apigatewayv2_stage.this["live"].deployment_id == "dep1234"
    error_message = "WEBSOCKET stages must use the manual deployment."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["handler"].integration_type == "AWS_PROXY" && aws_apigatewayv2_integration.this["handler"].integration_method == "POST"
    error_message = "A WEBSOCKET Lambda integration must default to AWS_PROXY and POST."
  }

  assert {
    condition     = strcontains(aws_apigatewayv2_stage.this["live"].access_log_settings[0].format, "$context.connectionId") && !strcontains(aws_apigatewayv2_stage.this["live"].access_log_settings[0].format, "$context.httpMethod")
    error_message = "The WEBSOCKET default log format must use WebSocket variables only."
  }

  assert {
    condition     = length(aws_apigatewayv2_route.this) == 3 && length(aws_lambda_permission.integration) == 1
    error_message = "Three routes and one Lambda permission are expected."
  }
}

run "websocket_complete" {
  variables {
    api = {
      protocol_type              = "WEBSOCKET"
      route_selection_expression = "$request.body.action"
    }
    authorizers = {
      connect = {
        lambda = {
          invoke_arn       = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:chat-auth/invocations"
          identity_sources = ["route.request.header.Auth"]
        }
      }
    }
    websocket_models = {
      message = {
        content_type = "application/json"
        schema       = "{\"type\":\"object\",\"properties\":{\"action\":{\"type\":\"string\"}}}"
      }
    }
    integrations = {
      handler = {
        lambda = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:chat/invocations" }
        websocket = {
          responses = {
            default = { integration_response_key = "$default" }
          }
        }
      }
      ping = {
        websocket = {
          type              = "MOCK"
          request_templates = { "$default" = "{\"statusCode\": 200}" }
          responses = {
            default = { integration_response_key = "$default", response_templates = { "$default" = "{\"pong\": true}" } }
          }
        }
      }
    }
    routes = {
      connect = {
        route_key     = "$connect"
        integration   = "handler"
        authorization = { type = "CUSTOM", authorizer = "connect" }
      }
      send = {
        route_key     = "send"
        integration   = "handler"
        authorization = { type = "NONE" }
        websocket = {
          model_selection_expression          = "$request.body.action"
          request_models                      = { "$default" = "message" }
          route_response_selection_expression = "$default"
          responses = {
            default = { route_response_key = "$default", response_models = { "$default" = "message" } }
          }
        }
      }
      ping = {
        route_key     = "ping"
        integration   = "ping"
        authorization = { type = "NONE" }
        websocket = {
          request_parameters = { "route.request.header.X-Trace" = false }
        }
      }
    }
    stages = {
      live = {
        websocket = { logging_level = "ERROR" }
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts"
    }
  }

  assert {
    condition     = aws_apigatewayv2_authorizer.this["connect"].authorizer_type == "REQUEST" && aws_apigatewayv2_authorizer.this["connect"].authorizer_payload_format_version == null && aws_apigatewayv2_route.this["connect"].authorization_type == "CUSTOM"
    error_message = "A WEBSOCKET Lambda authorizer must be REQUEST without HTTP-only settings, on $connect."
  }

  assert {
    condition     = aws_apigatewayv2_model.this["message"].name == "message" && aws_apigatewayv2_route.this["send"].request_models["$default"] == "message" && aws_apigatewayv2_route_response.this["send/default"].response_models["$default"] == "message"
    error_message = "Routes and route responses must reference models by key."
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["ping"].integration_type == "MOCK" && aws_apigatewayv2_integration.this["ping"].integration_uri == null && length(aws_apigatewayv2_integration_response.this) == 2
    error_message = "A MOCK integration has no URI; integration responses are created per entry."
  }

  assert {
    condition     = aws_apigatewayv2_stage.this["live"].default_route_settings[0].logging_level == "ERROR"
    error_message = "WEBSOCKET execution logging level must pass through."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["ws_integration_error__live", "ws_execution_error__live", "ws_client_error__live"])
    error_message = "WEBSOCKET alarms must use the ws_ bases only."
  }
}

run "existing_domain_mapping_only" {
  variables {
    custom_domains = {
      shared = {
        domain_name = "api.example.com"
        create      = false
        mappings = {
          orders = { stage = "default", base_path = "orders" }
        }
      }
    }
  }

  assert {
    condition     = length(aws_apigatewayv2_domain_name.this) == 0 && aws_apigatewayv2_api_mapping.this["shared/orders"].domain_name == "api.example.com"
    error_message = "create = false must only map the existing domain."
  }

  assert {
    condition     = output.custom_domains["shared"].arn == null && output.custom_domains["shared"].target_domain_name == null && output.custom_domains["shared"].hosted_zone_id == null
    error_message = "custom_domains values must be null for existing domains."
  }
}

run "existing_vpc_link" {
  variables {
    vpc_links = {
      shared = { existing_id = "ab12cd" }
    }
    integrations = {
      orders = {
        cloud_map            = { service_arn = "arn:aws:servicediscovery:us-east-1:111122223333:service/srv-abcdefghijklmnop" }
        vpc_link             = "shared"
        plaintext_private_ok = true
      }
    }
  }

  assert {
    condition     = length(aws_apigatewayv2_vpc_link.this) == 0 && length(aws_security_group.vpc_link) == 0 && aws_apigatewayv2_integration.this["orders"].connection_id == "ab12cd"
    error_message = "An existing VPC link must only be referenced."
  }

  assert {
    condition     = output.vpc_link_ids == { shared = "ab12cd" } && output.vpc_link_arns == { shared = null } && output.vpc_link_security_group_ids == {}
    error_message = "VPC link outputs for an existing link: ID set, ARN null, no security group."
  }

  assert {
    condition     = length(aws_apigatewayv2_integration.this["orders"].tls_config) == 0 && length(aws_lambda_permission.integration) == 0
    error_message = "plaintext_private_ok must leave TLS config off; Cloud Map gets no Lambda permission."
  }
}

run "logging_off" {
  variables {
    logging = { enabled = false }
  }

  assert {
    condition     = length(module.access_log_group) == 0 && length(aws_apigatewayv2_stage.this["default"].access_log_settings) == 0
    error_message = "logging.enabled = false must create no log group and no access log settings."
  }

  assert {
    condition     = output.access_log_group_name == null && output.access_log_group_arn == null
    error_message = "Access log outputs must be null when logging is off."
  }
}

# ---------------------------------------------------------------------------
# Baseline negatives
# ---------------------------------------------------------------------------

run "environment_invalid" {
  command = plan
  variables { environment = "qa" }
  expect_failures = [var.environment]
}

run "rendered_name_over_128" {
  command = plan
  variables { name = join("", [for index in range(120) : "n"]) }
  expect_failures = [var.name]
}

run "tags_over_46" {
  command = plan
  variables { tags = { for index in range(47) : "key${index}" => "value" } }
  expect_failures = [var.tags]
}

# kms_key_arn = null is rejected by nullable = false before any validation
# runs. Terraform reports that as a hard error, not a checkable failure, so
# expect_failures cannot catch it and there is no run for it here. The empty
# string is the checkable stand-in.

run "kms_key_empty" {
  command = plan
  variables { kms_key_arn = "" }
  expect_failures = [var.kms_key_arn]
}

run "kms_alias_rejected" {
  command = plan
  variables { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/orders" }
  expect_failures = [var.kms_key_arn]
}

run "kms_key_id_rejected" {
  command = plan
  variables { kms_key_arn = "0f0e0d0c-0b0a-4908-8706-050403020100" }
  expect_failures = [var.kms_key_arn]
}

run "kms_disabled_key" {
  command = plan
  variables { logging = { enabled = false } }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0f0e0d0c-0b0a-4908-8706-050403020100"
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

run "kms_aws_managed_key" {
  command = plan
  variables { logging = { enabled = false } }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0f0e0d0c-0b0a-4908-8706-050403020100"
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

run "kms_asymmetric_key" {
  command = plan
  variables { logging = { enabled = false } }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0f0e0d0c-0b0a-4908-8706-050403020100"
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

run "kms_wrong_usage" {
  command = plan
  variables { logging = { enabled = false } }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0f0e0d0c-0b0a-4908-8706-050403020100"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "GENERATE_VERIFY_MAC"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_account" {
  command = plan
  variables { logging = { enabled = false } }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:444455556666:key/0f0e0d0c-0b0a-4908-8706-050403020100"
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

run "kms_other_region" {
  command = plan
  variables { logging = { enabled = false } }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0f0e0d0c-0b0a-4908-8706-050403020100"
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

run "alarms_unknown_threshold_key" {
  command = plan
  variables { alarms = { create = true, thresholds = { http_5xx__nope = 1 } } }
  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled_key" {
  command = plan
  variables { alarms = { create = true, disabled = ["ws_client_error__default"] } }
  expect_failures = [var.alarms]
}

run "alarms_without_topic_warns" {
  command = plan
  variables { alarms = { create = true } }
  expect_failures = [check.alarm_notifications]
}

run "route_authorization_omitted" {
  command = plan
  variables {
    routes = {
      list = { route_key = "GET /orders", integration = "orders" }
    }
  }
  expect_failures = [var.routes]
}

run "route_unknown_integration_key" {
  command = plan
  variables {
    routes = {
      list = { route_key = "GET /orders", integration = "missing", authorization = { type = "NONE" } }
    }
  }
  expect_failures = [var.routes]
}

run "integration_unknown_vpc_link_key" {
  command = plan
  variables {
    integrations = {
      orders = {
        load_balancer   = { listener_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/app/orders/50dc6c495c0c9188/f2f7dc8efc522ab2" }
        vpc_link        = "missing"
        tls_server_name = "orders.internal.example.com"
      }
    }
  }
  expect_failures = [var.integrations]
}

run "stage_manual_without_routes" {
  command = plan
  variables {
    routes = {}
    stages = { live = { auto_deploy = false } }
  }
  expect_failures = [var.stages]
}

run "logging_retention_invalid" {
  command = plan
  variables { logging = { retention_in_days = 45 } }
  expect_failures = [var.logging]
}

run "logging_name_characters" {
  command = plan
  variables { name = "orders@v2" }
  expect_failures = [var.logging]
}

# ---------------------------------------------------------------------------
# Plan-time validation rules V1 to V22 (spec section 3.2)
# ---------------------------------------------------------------------------

run "v01_protocol_rest" {
  command = plan
  variables { api = { protocol_type = "REST" } }
  expect_failures = [var.api]
}

run "v01_ip_address_type" {
  command = plan
  variables { api = { ip_address_type = "ipv6" } }
  expect_failures = [var.api]
}

run "v02_cors_on_websocket" {
  command = plan
  variables {
    stages = { live = {} }
    api = {
      protocol_type              = "WEBSOCKET"
      route_selection_expression = "$request.body.action"
      cors                       = { allow_origins = ["https://shop.example.com"] }
    }
  }
  expect_failures = [var.api]
}

run "v02_jwt_authorizer_on_websocket" {
  command = plan
  variables {
    stages      = { live = {} }
    api         = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
    authorizers = { cognito = { jwt = { issuer = "https://issuer.example.com", audience = ["client"] } } }
  }
  expect_failures = [var.authorizers]
}

run "v02_authorizer_ttl_on_websocket" {
  command = plan
  variables {
    stages = { live = {} }
    api    = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
    authorizers = {
      connect = {
        lambda = {
          invoke_arn            = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:chat-auth/invocations"
          result_ttl_in_seconds = 60
          identity_sources      = ["route.request.header.Auth"]
        }
      }
    }
  }
  expect_failures = [var.authorizers]
}

run "v02_payload_format_on_websocket" {
  command = plan
  variables {
    stages = { live = {} }
    api    = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
    integrations = {
      orders = {
        lambda                 = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-api/invocations" }
        payload_format_version = "2.0"
      }
    }
  }
  expect_failures = [var.integrations]
}

run "v03_websocket_integration_on_http" {
  command = plan
  variables {
    integrations = {
      orders = {
        lambda    = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-api/invocations" }
        websocket = { type = "AWS" }
      }
    }
  }
  expect_failures = [var.integrations]
}

run "v03_models_on_http" {
  command = plan
  variables { websocket_models = { message = { content_type = "application/json", schema = "{}" } } }
  expect_failures = [var.websocket_models]
}

run "v03_route_selection_on_http" {
  command = plan
  variables { api = { route_selection_expression = "$request.body.action" } }
  expect_failures = [var.api]
}

run "v03_websocket_route_on_http" {
  command = plan
  variables {
    routes = {
      list = { route_key = "GET /orders", integration = "orders", authorization = { type = "NONE" }, websocket = { route_response_selection_expression = "$default" } }
    }
  }
  expect_failures = [var.routes]
}

run "v03_websocket_stage_on_http" {
  command = plan
  variables { stages = { default = { name = "$default", websocket = { logging_level = "ERROR" } } } }
  expect_failures = [var.stages]
}

run "v03_route_selection_missing_on_websocket" {
  command = plan
  variables {
    api    = { protocol_type = "WEBSOCKET" }
    stages = { live = {} }
  }
  expect_failures = [var.api]
}

run "v04_plaintext_http_target" {
  command = plan
  variables { integrations = { orders = { http = { url = "http://backend.example.com/orders" } } } }
  expect_failures = [var.integrations]
}

run "v04_wrong_service_arn" {
  command = plan
  variables { integrations = { orders = { lambda = { invoke_arn = "arn:aws:sqs:us-east-1:111122223333:orders" } } } }
  expect_failures = [var.integrations]
}

run "v05_private_target_without_vpc_link" {
  command = plan
  variables {
    integrations = {
      orders = {
        load_balancer   = { listener_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/app/orders/50dc6c495c0c9188/f2f7dc8efc522ab2" }
        tls_server_name = "orders.internal.example.com"
      }
    }
  }
  expect_failures = [var.integrations]
}

run "v05_lambda_with_vpc_link" {
  command = plan
  variables {
    vpc_links = { shared = { existing_id = "ab12cd" } }
    integrations = {
      orders = {
        lambda   = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-api/invocations" }
        vpc_link = "shared"
      }
    }
  }
  expect_failures = [var.integrations]
}

run "v05_private_target_without_tls" {
  command = plan
  variables {
    vpc_links = { shared = { existing_id = "ab12cd" } }
    integrations = {
      orders = {
        load_balancer = { listener_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/net/orders/50dc6c495c0c9188/f2f7dc8efc522ab2" }
        vpc_link      = "shared"
      }
    }
  }
  expect_failures = [var.integrations]
}

run "v05_target_in_other_account" {
  command = plan
  variables {
    integrations = {
      orders = {
        lambda = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:444455556666:function:orders-api/invocations" }
      }
    }
  }
  expect_failures = [aws_apigatewayv2_integration.this]
}

run "v06_timeout_http" {
  command = plan
  variables {
    integrations = {
      orders = {
        lambda               = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-api/invocations" }
        timeout_milliseconds = 30001
      }
    }
  }
  expect_failures = [var.integrations]
}

run "v06_timeout_websocket" {
  command = plan
  variables {
    stages = { live = {} }
    api    = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
    integrations = {
      orders = {
        lambda               = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-api/invocations" }
        timeout_milliseconds = 29001
      }
    }
  }
  expect_failures = [var.integrations]
}

run "v07_aws_service_bad_subtype" {
  command = plan
  variables {
    integrations = {
      orders = {
        aws_service        = { subtype = "SNS-Publish", credentials_arn = "arn:aws:iam::111122223333:role/orders" }
        request_parameters = { TopicArn = "arn:aws:sns:us-east-1:111122223333:orders" }
      }
    }
  }
  expect_failures = [var.integrations]
}

run "v07_aws_service_credentials_not_role" {
  command = plan
  variables {
    integrations = {
      orders = {
        aws_service        = { subtype = "SQS-SendMessage", credentials_arn = "arn:aws:iam::111122223333:user/orders" }
        request_parameters = { QueueUrl = "https://sqs.us-east-1.amazonaws.com/111122223333/orders", MessageBody = "$request.body" }
      }
    }
  }
  expect_failures = [var.integrations]
}

run "v08_jwt_issuer_not_https" {
  command = plan
  variables { authorizers = { cognito = { jwt = { issuer = "http://issuer.example.com", audience = ["client"] } } } }
  expect_failures = [var.authorizers]
}

run "v08_jwt_without_audience" {
  command = plan
  variables { authorizers = { cognito = { jwt = { issuer = "https://issuer.example.com", audience = [] } } } }
  expect_failures = [var.authorizers]
}

run "v08_lambda_authorizer_bad_invoke_arn" {
  command = plan
  variables { authorizers = { custom = { lambda = { invoke_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders-auth" } } } }
  expect_failures = [var.authorizers]
}

run "v08_lambda_authorizer_caching_without_identity_source" {
  command = plan
  variables {
    authorizers = {
      custom = {
        lambda = {
          invoke_arn            = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-auth/invocations"
          result_ttl_in_seconds = 300
        }
      }
    }
  }
  expect_failures = [var.authorizers]
}

run "v08_lambda_authorizer_payload_version" {
  command = plan
  variables {
    authorizers = {
      custom = {
        lambda = {
          invoke_arn             = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-auth/invocations"
          payload_format_version = "1.0"
          simple_responses       = true
        }
      }
    }
  }
  expect_failures = [var.authorizers]
}

run "v08_lambda_authorizer_both_kinds" {
  command = plan
  variables {
    authorizers = {
      both = {
        jwt    = { issuer = "https://issuer.example.com", audience = ["client"] }
        lambda = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-auth/invocations" }
      }
    }
  }
  expect_failures = [var.authorizers]
}

run "v08_lambda_authorizer_other_account" {
  command = plan
  variables {
    authorizers = {
      custom = { lambda = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:444455556666:function:orders-auth/invocations" } }
    }
  }
  expect_failures = [aws_apigatewayv2_authorizer.this]
}

run "v09_jwt_route_with_lambda_authorizer" {
  command = plan
  variables {
    authorizers = {
      custom = { lambda = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-auth/invocations" } }
    }
    routes = {
      list = { route_key = "GET /orders", integration = "orders", authorization = { type = "JWT", authorizer = "custom" } }
    }
  }
  expect_failures = [var.routes]
}

run "v09_none_with_authorizer" {
  command = plan
  variables {
    authorizers = { cognito = { jwt = { issuer = "https://issuer.example.com", audience = ["client"] } } }
    routes = {
      list = { route_key = "GET /orders", integration = "orders", authorization = { type = "NONE", authorizer = "cognito" } }
    }
  }
  expect_failures = [var.routes]
}

run "v09_scopes_without_jwt" {
  command = plan
  variables {
    routes = {
      list = { route_key = "GET /orders", integration = "orders", authorization = { type = "AWS_IAM", scopes = ["orders/read"] } }
    }
  }
  expect_failures = [var.routes]
}

run "v09_jwt_type_on_websocket" {
  command = plan
  variables {
    stages = { live = {} }
    api    = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
    routes = {
      connect = { route_key = "$connect", integration = "orders", authorization = { type = "JWT" } }
    }
  }
  expect_failures = [var.routes]
}

run "v10_custom_authorizer_outside_connect" {
  command = plan
  variables {
    stages = { live = {} }
    api    = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
    authorizers = {
      connect = { lambda = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:chat-auth/invocations" } }
    }
    routes = {
      send = { route_key = "send", integration = "orders", authorization = { type = "CUSTOM", authorizer = "connect" } }
    }
  }
  expect_failures = [var.routes]
}

run "v11_http_route_key_shape" {
  command = plan
  variables {
    routes = {
      list = { route_key = "get orders", integration = "orders", authorization = { type = "NONE" } }
    }
  }
  expect_failures = [var.routes]
}

run "v11_duplicate_route_key" {
  command = plan
  variables {
    routes = {
      one = { route_key = "GET /orders", integration = "orders", authorization = { type = "NONE" } }
      two = { route_key = "GET /orders", integration = "orders", authorization = { type = "AWS_IAM" } }
    }
  }
  expect_failures = [var.routes]
}

run "v11_unknown_model_key" {
  command = plan
  variables {
    stages = { live = {} }
    api    = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
    routes = {
      send = { route_key = "send", integration = "orders", authorization = { type = "NONE" }, websocket = { request_models = { "$default" = "missing" } } }
    }
  }
  expect_failures = [var.routes]
}

run "v12_log_format_multiline" {
  command = plan
  variables { logging = { format = "$context.requestId\n$context.status" } }
  expect_failures = [var.logging]
}

run "v12_log_format_over_3kb" {
  command = plan
  variables { logging = { format = join("", [for index in range(769) : "abcd"]) } }
  expect_failures = [var.logging]
}

run "v13_stage_name_too_long" {
  command = plan
  variables { stages = { live = { name = join("", [for index in range(129) : "s"]) } } }
  expect_failures = [var.stages]
}

run "v13_stage_variable_key_too_long" {
  command = plan
  variables { stages = { live = { variables = { (join("", [for index in range(65) : "k"])) = "v" } } } }
  expect_failures = [var.stages]
}

run "v13_stage_description_too_long" {
  command = plan
  variables { stages = { live = { description = join("", [for index in range(513) : "dd"]) } } }
  expect_failures = [var.stages]
}

run "v13_deployment_description_too_long" {
  command = plan
  variables { deployment = { description = join("", [for index in range(513) : "dd"]) } }
  expect_failures = [var.deployment]
}

run "v14_logging_level_invalid" {
  command = plan
  variables {
    api    = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
    stages = { live = { websocket = { logging_level = "DEBUG" } } }
  }
  expect_failures = [var.stages]
}

run "v14_data_trace_on_http_route_settings" {
  command = plan
  variables {
    stages = { default = { name = "$default", route_settings = { list = { route_key = "GET /orders", data_trace_enabled = true } } } }
  }
  expect_failures = [var.stages]
}

run "v14_negative_throttling" {
  command = plan
  variables { stages = { default = { name = "$default", throttling = { rate_limit = -1 } } } }
  expect_failures = [var.stages]
}

run "v15_auto_deploy_on_websocket" {
  command = plan
  variables {
    api    = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
    stages = { live = { auto_deploy = true } }
  }
  expect_failures = [var.stages]
}

run "v16_domain_wildcard_not_first" {
  command = plan
  variables {
    custom_domains = {
      public = { domain_name = "api.*.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012" }
    }
  }
  expect_failures = [var.custom_domains]
}

run "v17_created_domain_without_certificate" {
  command = plan
  variables { custom_domains = { public = { domain_name = "api.example.com" } } }
  expect_failures = [var.custom_domains]
}

run "v17_existing_domain_with_certificate" {
  command = plan
  variables {
    custom_domains = {
      public = { domain_name = "api.example.com", create = false, certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012" }
    }
  }
  expect_failures = [var.custom_domains]
}

run "v17_certificate_in_other_region" {
  command = plan
  variables {
    custom_domains = {
      public = { domain_name = "api.example.com", certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012" }
    }
  }
  expect_failures = [aws_apigatewayv2_domain_name.this]
}

run "v18_mtls_with_default_endpoint" {
  command = plan
  variables {
    custom_domains = {
      public = {
        domain_name     = "api.example.com"
        certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        mutual_tls      = { truststore_uri = "s3://truststores-example/api/truststore.pem" }
      }
    }
  }
  expect_failures = [var.custom_domains]
}

run "v18_truststore_uri_shape" {
  command = plan
  variables {
    api = { disable_execute_api_endpoint = true }
    custom_domains = {
      public = {
        domain_name     = "api.example.com"
        certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        mutual_tls      = { truststore_uri = "https://truststores-example.s3.amazonaws.com/truststore.pem" }
      }
    }
  }
  expect_failures = [var.custom_domains]
}

run "v19_base_path_characters" {
  command = plan
  variables {
    custom_domains = {
      public = {
        domain_name     = "api.example.com"
        certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        mappings        = { v1 = { stage = "default", base_path = "v1?x=1" } }
      }
    }
  }
  expect_failures = [var.custom_domains]
}

run "v19_mapping_unknown_stage" {
  command = plan
  variables {
    custom_domains = {
      public = {
        domain_name     = "api.example.com"
        certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        mappings        = { v1 = { stage = "missing" } }
      }
    }
  }
  expect_failures = [var.custom_domains]
}

run "v20_existing_id_and_network" {
  command = plan
  variables {
    vpc_links = {
      both = {
        existing_id  = "ab12cd"
        network      = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa"] }
        egress_rules = { alb = { security_group_id = "sg-0123456789abcdef0", port = 443 } }
      }
    }
  }
  expect_failures = [var.vpc_links]
}

run "v20_network_without_egress_rules" {
  command = plan
  variables {
    vpc_links = {
      private = { network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa"] } }
    }
  }
  expect_failures = [var.vpc_links]
}

run "v20_vpc_link_on_websocket" {
  command = plan
  variables {
    stages    = { live = {} }
    api       = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
    vpc_links = { shared = { existing_id = "ab12cd" } }
  }
  expect_failures = [var.vpc_links]
}

run "v20_subnet_in_other_vpc" {
  command = plan
  variables {
    vpc_links = {
      private = {
        network      = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"] }
        egress_rules = { alb = { security_group_id = "sg-0123456789abcdef0", port = 443 } }
      }
    }
  }
  # Only one of the two subnets is found in vpc_id.
  override_data {
    target = data.aws_subnets.vpc_link["private"]
    values = {
      ids = ["subnet-0aaaaaaaaaaaaaaaa"]
    }
  }
  expect_failures = [aws_apigatewayv2_vpc_link.this]
}

run "v21_too_many_integrations" {
  command = plan
  variables {
    routes       = {}
    integrations = { for index in range(301) : "i${index}" => { http = { url = "https://backend.example.com/${index}" } } }
  }
  expect_failures = [var.integrations]
}

run "v22_cors_without_origins" {
  command = plan
  variables { api = { cors = { allow_methods = ["GET"] } } }
  expect_failures = [var.api]
}

# ---------------------------------------------------------------------------
# Payload format, stage names and stage variables, implicit stage
# ---------------------------------------------------------------------------

run "payload_format_2_on_url_integration" {
  command = plan
  variables {
    integrations = {
      orders = { http = { url = "https://backend.example.com/orders" }, payload_format_version = "2.0" }
    }
  }
  expect_failures = [var.integrations]
}

run "payload_format_2_on_aws_service_integration" {
  command = plan
  variables {
    integrations = {
      orders = {
        aws_service            = { subtype = "SQS-SendMessage", credentials_arn = "arn:aws:iam::111122223333:role/orders" }
        request_parameters     = { QueueUrl = "https://sqs.us-east-1.amazonaws.com/111122223333/orders", MessageBody = "$request.body" }
        payload_format_version = "2.0"
      }
    }
  }
  expect_failures = [var.integrations]
}

run "stage_name_characters" {
  command = plan
  variables { stages = { live = { name = "live.v1" } } }
  expect_failures = [var.stages]
}

run "stage_name_duplicate" {
  command = plan
  variables {
    stages = {
      blue  = { name = "live" }
      green = { name = "live" }
    }
  }
  expect_failures = [var.stages]
}

run "stage_variable_name_characters" {
  command = plan
  variables { stages = { live = { variables = { "backend-colour" = "blue" } } } }
  expect_failures = [var.stages]
}

run "stage_variable_value_characters" {
  command = plan
  variables { stages = { live = { variables = { backend = "blue green" } } } }
  expect_failures = [var.stages]
}

run "stage_variables_allowed_characters" {
  command = plan
  variables {
    stages = {
      live = { variables = { backend_url = "https://inventory.example.com/v1?mode=a&b=c,d#x~y", colour = "blue" } }
    }
  }

  assert {
    condition     = aws_apigatewayv2_stage.this["live"].stage_variables["backend_url"] == "https://inventory.example.com/v1?mode=a&b=c,d#x~y"
    error_message = "Stage variable values with the AWS-allowed punctuation must pass."
  }
}

run "websocket_without_stages" {
  command = plan
  variables {
    api = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
  }
  expect_failures = [var.stages]
}

run "http_stages_override_implicit_default" {
  command = plan
  variables { stages = { live = {} } }

  assert {
    condition     = keys(aws_apigatewayv2_stage.this) == ["live"] && aws_apigatewayv2_stage.this["live"].name == "live"
    error_message = "An explicit stages map must replace the implicit $default stage."
  }
}

# ---------------------------------------------------------------------------
# One negative run for each remaining validation block (standard 08 section 8.9)
# ---------------------------------------------------------------------------

run "application_characters" {
  command = plan
  variables {
    application = "shop#1"
    logging     = { enabled = false }
  }
  expect_failures = [var.application]
}

run "name_characters" {
  command = plan
  variables {
    name    = "orders#1"
    logging = { enabled = false }
  }
  expect_failures = [var.name]
}

run "tags_aws_prefix" {
  command = plan
  variables { tags = { "AWS:team" = "commerce" } }
  expect_failures = [var.tags]
}

run "api_version_empty" {
  command = plan
  variables { api = { version = "" } }
  expect_failures = [var.api]
}

run "api_description_too_long" {
  command = plan
  variables { api = { description = join("", [for index in range(513) : "dd"]) } }
  expect_failures = [var.api]
}

run "authorizers_key_invalid" {
  command = plan
  variables { authorizers = { Cognito = { jwt = { issuer = "https://issuer.example.com", audience = ["client"] } } } }
  expect_failures = [var.authorizers]
}

run "authorizer_name_too_long" {
  command = plan
  # shop-dev-<118 characters> is 127 characters; -cognito makes the authorizer name 135.
  variables {
    name        = join("", [for index in range(118) : "n"])
    authorizers = { cognito = { jwt = { issuer = "https://issuer.example.com", audience = ["client"] } } }
  }
  expect_failures = [var.authorizers]
}

run "authorizer_credentials_not_role" {
  command = plan
  variables {
    authorizers = {
      custom = {
        lambda = {
          invoke_arn      = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-auth/invocations"
          credentials_arn = "arn:aws:iam::111122223333:user/orders-auth"
        }
      }
    }
  }
  expect_failures = [var.authorizers]
}

run "integrations_key_invalid" {
  command = plan
  variables {
    routes       = {}
    integrations = { Orders = { http = { url = "https://backend.example.com/orders" } } }
  }
  expect_failures = [var.integrations]
}

run "integration_two_targets" {
  command = plan
  variables {
    integrations = {
      orders = {
        lambda = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-api/invocations" }
        http   = { url = "https://backend.example.com/orders" }
      }
    }
  }
  expect_failures = [var.integrations]
}

run "integration_no_target_on_http" {
  command = plan
  variables { integrations = { orders = {} } }
  expect_failures = [var.integrations]
}

run "integration_method_on_lambda" {
  command = plan
  variables {
    integrations = {
      orders = {
        lambda = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-api/invocations" }
        method = "GET"
      }
    }
  }
  expect_failures = [var.integrations]
}

run "websocket_integration_type_mismatch" {
  command = plan
  variables {
    api    = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
    stages = { live = {} }
    integrations = {
      orders = {
        lambda    = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-api/invocations" }
        websocket = { type = "HTTP_PROXY" }
      }
    }
  }
  expect_failures = [var.integrations]
}

run "integration_status_code_range" {
  command = plan
  variables {
    integrations = {
      orders = {
        http                = { url = "https://backend.example.com/orders" }
        response_parameters = { "600" = { "overwrite:statuscode" = "502" } }
      }
    }
  }
  expect_failures = [var.integrations]
}

run "routes_key_invalid" {
  command = plan
  variables {
    routes = {
      List = { route_key = "GET /orders", integration = "orders", authorization = { type = "AWS_IAM" } }
    }
  }
  expect_failures = [var.routes]
}

run "route_operation_name_empty" {
  command = plan
  variables {
    routes = {
      list = { route_key = "GET /orders", integration = "orders", authorization = { type = "AWS_IAM" }, operation_name = "" }
    }
  }
  expect_failures = [var.routes]
}

run "stages_key_invalid" {
  command = plan
  variables { stages = { Live = {} } }
  expect_failures = [var.stages]
}

run "stage_route_settings_unknown_route" {
  command = plan
  variables {
    stages = { default = { name = "$default", route_settings = { missing = { route_key = "GET /missing", throttling_rate_limit = 10 } } } }
  }
  expect_failures = [var.stages]
}

run "custom_domains_key_invalid" {
  command = plan
  variables {
    custom_domains = {
      Public = { domain_name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012" }
    }
  }
  expect_failures = [var.custom_domains]
}

run "custom_domains_duplicate_name" {
  command = plan
  variables {
    custom_domains = {
      one = { domain_name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012" }
      two = { domain_name = "API.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012" }
    }
  }
  expect_failures = [var.custom_domains]
}

run "custom_domain_ip_address_type" {
  command = plan
  variables {
    custom_domains = {
      public = { domain_name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012", ip_address_type = "ipv6" }
    }
  }
  expect_failures = [var.custom_domains]
}

run "mapping_duplicate_base_path" {
  command = plan
  variables {
    custom_domains = {
      public = {
        domain_name     = "api.example.com"
        certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        mappings = {
          one = { stage = "default", base_path = "v1" }
          two = { stage = "default", base_path = "v1" }
        }
      }
    }
  }
  expect_failures = [var.custom_domains]
}

run "mapping_key_invalid" {
  command = plan
  variables {
    custom_domains = {
      public = {
        domain_name     = "api.example.com"
        certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        mappings        = { V1 = { stage = "default", base_path = "v1" } }
      }
    }
  }
  expect_failures = [var.custom_domains]
}

run "vpc_links_key_invalid" {
  command = plan
  variables { vpc_links = { Shared = { existing_id = "ab12cd" } } }
  expect_failures = [var.vpc_links]
}

run "egress_rule_port_and_protocol" {
  command = plan
  variables {
    vpc_links = {
      private = {
        network      = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa"] }
        egress_rules = { alb = { security_group_id = "sg-0123456789abcdef0", port = 70000, protocol = "udp" } }
      }
    }
  }
  expect_failures = [var.vpc_links]
}

run "egress_rule_key_invalid" {
  command = plan
  variables {
    vpc_links = {
      private = {
        network      = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa"] }
        egress_rules = { ALB = { security_group_id = "sg-0123456789abcdef0", port = 443 } }
      }
    }
  }
  expect_failures = [var.vpc_links]
}

run "websocket_model_key_and_schema" {
  command = plan
  variables {
    api              = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
    stages           = { live = {} }
    websocket_models = { chat_message = { content_type = "application/json", schema = "not json" } }
  }
  expect_failures = [var.websocket_models]
}

run "deployment_reserved_trigger_key" {
  command = plan
  variables { deployment = { triggers = { module_configuration = "x" } } }
  expect_failures = [var.deployment]
}

run "alarms_sns_topic_not_sns" {
  command = plan
  variables { alarms = { create = true, sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:alerts" } }
  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------
# Same-account preconditions (evaluated at apply when an ARN is unknown at plan)
# ---------------------------------------------------------------------------

run "certificate_in_other_account" {
  command = plan
  variables {
    custom_domains = {
      public = { domain_name = "api.example.com", certificate_arn = "arn:aws:acm:us-east-1:444455556666:certificate/12345678-1234-1234-1234-123456789012" }
    }
  }
  expect_failures = [aws_apigatewayv2_domain_name.this]
}

run "authorizer_credentials_in_other_account" {
  command = plan
  variables {
    authorizers = {
      custom = {
        lambda = {
          invoke_arn      = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-auth/invocations"
          credentials_arn = "arn:aws:iam::444455556666:role/orders-auth"
        }
      }
    }
  }
  expect_failures = [aws_apigatewayv2_authorizer.this]
}

run "aws_service_credentials_in_other_account" {
  command = plan
  variables {
    integrations = {
      orders = {
        aws_service        = { subtype = "SQS-SendMessage", credentials_arn = "arn:aws:iam::444455556666:role/orders" }
        request_parameters = { QueueUrl = "https://sqs.us-east-1.amazonaws.com/111122223333/orders", MessageBody = "$request.body" }
      }
    }
  }
  expect_failures = [aws_apigatewayv2_integration.this]
}

run "websocket_credentials_in_other_account" {
  command = plan
  variables {
    api    = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
    stages = { live = {} }
    integrations = {
      orders = {
        lambda    = { invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:orders-api/invocations" }
        websocket = { type = "AWS", credentials_arn = "arn:aws:iam::444455556666:role/orders" }
      }
    }
  }
  expect_failures = [aws_apigatewayv2_integration.this]
}

run "websocket_http_target" {
  variables {
    api    = { protocol_type = "WEBSOCKET", route_selection_expression = "$request.body.action" }
    stages = { live = {} }
    integrations = {
      orders = { http = { url = "https://backend.example.com/chat" }, websocket = { type = "HTTP" } }
    }
  }

  assert {
    condition     = aws_apigatewayv2_integration.this["orders"].integration_type == "HTTP" && aws_apigatewayv2_integration.this["orders"].integration_method == "POST" && aws_apigatewayv2_integration.this["orders"].integration_uri == "https://backend.example.com/chat" && length(aws_lambda_permission.integration) == 0
    error_message = "A WEBSOCKET http target must pass the type, default to POST and get no Lambda permission."
  }
}
