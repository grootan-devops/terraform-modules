variables {
  application = "shop"
  environment = "dev"
  name        = "live"
  channels    = { default = {} }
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

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/appsync/apis/abc123" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_appsync_domain_name" {
    defaults = { appsync_domain_name = "d111111abcdef8.cloudfront.net", hosted_zone_id = "Z2FDTNDATAQYW2" }
  }

  mock_resource "aws_appsync_api" {
    defaults = {
      api_id  = "abc123"
      api_arn = "arn:aws:appsync:us-east-1:111122223333:apis/abc123"
      dns = {
        HTTP     = "abc.appsync-api.us-east-1.amazonaws.com"
        REALTIME = "abc.appsync-realtime-api.us-east-1.amazonaws.com"
      }
    }
  }
}

mock_provider "aws" {
  alias = "random_id"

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

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/appsync/apis/abc123" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_appsync_domain_name" {
    defaults = { appsync_domain_name = "d111111abcdef8.cloudfront.net", hosted_zone_id = "Z2FDTNDATAQYW2" }
  }

  mock_resource "aws_appsync_api" {
    defaults = {
      api_arn = "arn:aws:appsync:us-east-1:111122223333:apis/abc123"
      dns = {
        HTTP     = "abc.appsync-api.us-east-1.amazonaws.com"
        REALTIME = "abc.appsync-realtime-api.us-east-1.amazonaws.com"
      }
    }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_appsync_api.this.name == "shop-dev-live" && aws_appsync_api.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-live", ManagedBy = "Terraform" })
    error_message = "The API must have its name and the governance tags."
  }

  assert {
    condition     = [for provider in aws_appsync_api.this.event_config[0].auth_provider : provider.auth_type] == ["AWS_IAM"] && [for mode in aws_appsync_api.this.event_config[0].connection_auth_mode : mode.auth_type] == ["AWS_IAM"] && [for mode in aws_appsync_api.this.event_config[0].default_publish_auth_mode : mode.auth_type] == ["AWS_IAM"] && [for mode in aws_appsync_api.this.event_config[0].default_subscribe_auth_mode : mode.auth_type] == ["AWS_IAM"] && length(aws_appsync_api.this.event_config[0].log_config) == 0
    error_message = "Only signed AWS requests, and no logs."
  }

  assert {
    condition     = aws_appsync_channel_namespace.this["default"].name == "default" && aws_appsync_channel_namespace.this["default"].api_id == "abc123" && aws_appsync_channel_namespace.this["default"].code_handlers == null && length(aws_appsync_channel_namespace.this["default"].handler_configs) == 0 && length(aws_appsync_channel_namespace.this["default"].publish_auth_mode) == 0 && length(aws_appsync_channel_namespace.this["default"].subscribe_auth_mode) == 0 && aws_appsync_channel_namespace.this["default"].tags["Name"] == "shop-dev-live-default"
    error_message = "A channel without settings follows the API."
  }

  assert {
    condition     = length(aws_appsync_datasource.this) + length(aws_appsync_domain_name.this) + length(aws_wafv2_web_acl_association.this) + length(aws_lambda_permission.authorizer) + length(aws_cloudwatch_event_rule.alert) + length(module.log_group) + length(module.log_role) + length(module.source_role) + length(output.alarm_arns) + length(output.data_source_role_arns) == 0
    error_message = "Everything else is off."
  }

  assert {
    condition     = output.id == "abc123" && output.arn == "arn:aws:appsync:us-east-1:111122223333:apis/abc123" && output.http_host == "abc.appsync-api.us-east-1.amazonaws.com" && output.realtime_host == "abc.appsync-realtime-api.us-east-1.amazonaws.com" && output.domain_target == null && output.domain_zone_id == null
    error_message = "The outputs must name the API."
  }

  assert {
    condition     = [for statement in jsondecode(output.publish_policy_json).Statement : "${statement.Effect} ${statement.Action[0]} ${statement.Resource[0]}"] == ["Allow appsync:EventConnect arn:aws:appsync:us-east-1:111122223333:apis/abc123", "Allow appsync:EventPublish arn:aws:appsync:us-east-1:111122223333:apis/abc123/channelNamespace/*"]
    error_message = "A publisher may only connect and publish."
  }

  assert {
    condition     = [for statement in jsondecode(output.subscribe_policy_json).Statement : "${statement.Effect} ${statement.Action[0]} ${statement.Resource[0]}"] == ["Allow appsync:EventConnect arn:aws:appsync:us-east-1:111122223333:apis/abc123", "Allow appsync:EventSubscribe arn:aws:appsync:us-east-1:111122223333:apis/abc123/channelNamespace/*"]
    error_message = "A subscriber may only connect and subscribe."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                     = null
    authentication           = null
    connect_with             = null
    publish_with             = null
    subscribe_with           = null
    data_sources             = null
    permissions_boundary_arn = null
    web_acl                  = null
    domain                   = null
    encryption               = null
    kms_key_arn              = null
    api_logs                 = null
    alarms                   = null
    alerts                   = null
  }

  assert {
    condition     = aws_appsync_api.this.event_config[0].auth_provider[0].auth_type == "AWS_IAM" && length(aws_appsync_api.this.event_config[0].log_config) == 0 && length(aws_appsync_datasource.this) == 0 && length(output.alarm_arns) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command = apply

  variables {
    kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    authentication = [{ type = "cognito", user_pool_id = "us-east-1_AbCdEf123", client_ids = null, cache_seconds = null, issuer = null, function_arn = null, token_pattern = null, create_permission = null, auth_ttl_ms = null, iat_ttl_ms = null }]
    data_sources   = { fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:score" }, role = null, managed_policy_arns = null, description = null } }
    channels       = { a = { code = null, publish_with = null, subscribe_with = null, on_publish = null, on_subscribe = null }, b = { on_publish = { data_source = "fn", direct = true, wait = null } } }
    api_logs       = { create = true, level = null, retention_in_days = null, role = null, managed_policy_arns = null }
    alarms         = { create = true, sns_topic_arn = null, disabled = null, thresholds = null }
    alerts         = { all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = null, enabled = null } }
  }

  assert {
    condition     = aws_appsync_api.this.event_config[0].auth_provider[0].cognito_config[0].app_id_client_regex == null && aws_appsync_api.this.event_config[0].log_config[0].log_level == "ERROR" && length(output.alarm_arns) == 5 && aws_cloudwatch_event_rule.alert["all"].state == "ENABLED" && aws_appsync_channel_namespace.this["b"].handler_configs[0].on_publish[0].integration[0].lambda_config[0].invoke_type == "REQUEST_RESPONSE"
    error_message = "null fields must use the defaults."
  }
}

run "authentication" {
  command = apply

  variables {
    authentication = [
      { type = "iam" },
      { type = "api_key" },
      { type = "cognito", user_pool_id = "eu-west-1_AbCdEf123", client_ids = ["abc", "def"] },
      { type = "oidc", issuer = "https://login.example.com", client_ids = ["app.one"], auth_ttl_ms = 1000, iat_ttl_ms = 2000 },
      { type = "lambda", function_arn = "arn:aws:lambda:us-east-1:111122223333:function:check:live", cache_seconds = 3600, token_pattern = "^a+$" },
    ]
    connect_with   = ["api_key", "iam"]
    publish_with   = ["iam"]
    subscribe_with = ["cognito"]
    channels       = { chat = { publish_with = ["cognito", "lambda"], subscribe_with = ["oidc"] } }
  }

  assert {
    condition     = [for provider in aws_appsync_api.this.event_config[0].auth_provider : provider.auth_type] == ["AWS_IAM", "API_KEY", "AMAZON_COGNITO_USER_POOLS", "OPENID_CONNECT", "AWS_LAMBDA"] && [for mode in aws_appsync_api.this.event_config[0].connection_auth_mode : mode.auth_type] == ["API_KEY", "AWS_IAM"] && [for mode in aws_appsync_api.this.event_config[0].default_publish_auth_mode : mode.auth_type] == ["AWS_IAM"] && [for mode in aws_appsync_api.this.event_config[0].default_subscribe_auth_mode : mode.auth_type] == ["AMAZON_COGNITO_USER_POOLS"]
    error_message = "Connect, publish and subscribe have their own types."
  }

  assert {
    condition     = aws_appsync_api.this.event_config[0].auth_provider[2].cognito_config[0].user_pool_id == "eu-west-1_AbCdEf123" && aws_appsync_api.this.event_config[0].auth_provider[2].cognito_config[0].aws_region == "eu-west-1" && aws_appsync_api.this.event_config[0].auth_provider[2].cognito_config[0].app_id_client_regex == "^(abc|def)$" && length(aws_appsync_api.this.event_config[0].auth_provider[0].cognito_config) == 0
    error_message = "The user pool is limited to its clients."
  }

  assert {
    condition     = aws_appsync_api.this.event_config[0].auth_provider[3].openid_connect_config[0].issuer == "https://login.example.com" && aws_appsync_api.this.event_config[0].auth_provider[3].openid_connect_config[0].client_id == "^(app\\.one)$" && aws_appsync_api.this.event_config[0].auth_provider[3].openid_connect_config[0].auth_ttl == 1000 && aws_appsync_api.this.event_config[0].auth_provider[3].openid_connect_config[0].iat_ttl == 2000
    error_message = "The issuer gets its settings."
  }

  assert {
    condition     = aws_appsync_api.this.event_config[0].auth_provider[4].lambda_authorizer_config[0].authorizer_uri == "arn:aws:lambda:us-east-1:111122223333:function:check:live" && aws_appsync_api.this.event_config[0].auth_provider[4].lambda_authorizer_config[0].authorizer_result_ttl_in_seconds == 3600 && aws_appsync_api.this.event_config[0].auth_provider[4].lambda_authorizer_config[0].identity_validation_expression == "^a+$"
    error_message = "The authorizer gets its settings."
  }

  assert {
    condition     = [for mode in aws_appsync_channel_namespace.this["chat"].publish_auth_mode : mode.auth_type] == ["AMAZON_COGNITO_USER_POOLS", "AWS_LAMBDA"] && [for mode in aws_appsync_channel_namespace.this["chat"].subscribe_auth_mode : mode.auth_type] == ["OPENID_CONNECT"]
    error_message = "A channel can have its own types."
  }

  assert {
    condition     = aws_lambda_permission.authorizer[0].function_name == "arn:aws:lambda:us-east-1:111122223333:function:check" && aws_lambda_permission.authorizer[0].qualifier == "live" && aws_lambda_permission.authorizer[0].region == "us-east-1" && aws_lambda_permission.authorizer[0].principal == "appsync.amazonaws.com" && aws_lambda_permission.authorizer[0].source_arn == output.arn && aws_lambda_permission.authorizer[0].source_account == "111122223333" && aws_lambda_permission.authorizer[0].statement_id == "shop-dev-live-events-authorizer"
    error_message = "Only this API may call the function."
  }
}

run "channels" {
  command   = apply
  state_key = "channels"

  providers = {
    aws = aws.random_id
  }

  variables {
    data_sources = {
      table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/chat" } }
      fn    = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:score" } }
    }
    channels = {
      chat   = { code = "export const onPublish = {}", on_publish = { data_source = "table" }, on_subscribe = { data_source = "table" } }
      direct = { on_publish = { data_source = "fn", direct = true }, on_subscribe = { data_source = "fn", direct = true, wait = false } }
      code   = { code = "export function onPublish(ctx) { return ctx.events }" }
    }
  }

  assert {
    condition     = aws_appsync_channel_namespace.this["chat"].code_handlers == "export const onPublish = {}" && aws_appsync_channel_namespace.this["chat"].handler_configs[0].on_publish[0].behavior == "CODE" && aws_appsync_channel_namespace.this["chat"].handler_configs[0].on_publish[0].integration[0].data_source_name == "table" && length(aws_appsync_channel_namespace.this["chat"].handler_configs[0].on_publish[0].integration[0].lambda_config) == 0 && aws_appsync_channel_namespace.this["chat"].handler_configs[0].on_subscribe[0].behavior == "CODE" && aws_appsync_channel_namespace.this["chat"].handler_configs[0].on_subscribe[0].integration[0].data_source_name == "table"
    error_message = "Code can use a data source."
  }

  assert {
    condition     = aws_appsync_channel_namespace.this["direct"].handler_configs[0].on_publish[0].behavior == "DIRECT" && aws_appsync_channel_namespace.this["direct"].handler_configs[0].on_publish[0].integration[0].lambda_config[0].invoke_type == "REQUEST_RESPONSE" && aws_appsync_channel_namespace.this["direct"].handler_configs[0].on_subscribe[0].behavior == "DIRECT" && aws_appsync_channel_namespace.this["direct"].handler_configs[0].on_subscribe[0].integration[0].data_source_name == "fn" && aws_appsync_channel_namespace.this["direct"].handler_configs[0].on_subscribe[0].integration[0].lambda_config[0].invoke_type == "EVENT"
    error_message = "A function can get the events directly."
  }

  assert {
    condition     = length(aws_appsync_channel_namespace.this["code"].handler_configs) == 0 && aws_appsync_channel_namespace.this["code"].code_handlers == "export function onPublish(ctx) { return ctx.events }"
    error_message = "Code works without a data source."
  }
}

run "channels_off" {
  command   = apply
  state_key = "channels"

  providers = {
    aws = aws.random_id
  }

  assert {
    condition     = length(aws_appsync_datasource.this) == 0 && length(module.source_role) == 0 && length(aws_appsync_channel_namespace.this) == 1 && output.id == run.channels.id
    error_message = "The data sources go, the API stays."
  }
}

run "data_sources" {
  command = apply

  variables {
    data_sources = {
      orders   = { description = "Orders", dynamodb = { table_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
      read     = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders", read_only = true } }
      fn       = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:stock:live" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"] }
      db       = { aurora = { cluster_arn = "arn:aws:rds:us-east-1:111122223333:cluster:db", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:db-AbCdEf", secret_kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", database = "main", schema = "public" } }
      db_plain = { aurora = { cluster_arn = "arn:aws:rds:us-east-1:111122223333:cluster:db", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:db-AbCdEf" } }
      bus      = { eventbridge = { event_bus_arn = "arn:aws:events:us-east-1:111122223333:event-bus/shop" } }
      search   = { opensearch = { domain_arn = "arn:aws:es:eu-west-1:111122223333:domain/orders", endpoint = "https://search-orders.eu-west-1.es.amazonaws.com" } }
      steps    = { http = { endpoint = "https://states.us-east-1.amazonaws.com", sign = { service = "states", actions = ["states:StartExecution"], resource_arns = ["arn:aws:states:us-east-1:111122223333:stateMachine:returns"] } } }
      far      = { http = { endpoint = "https://states.eu-west-1.amazonaws.com", sign = { service = "states", region = "eu-west-1", actions = ["states:StartExecution"], resource_arns = ["arn:aws:states:eu-west-1:111122223333:stateMachine:returns"] } } }
      web      = { http = { endpoint = "https://api.example.com" } }
      ai       = { bedrock = { model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/example"], guardrail_arns = ["arn:aws:bedrock:us-east-1:111122223333:guardrail/abc"] } }
      own      = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:own" }, role = { arn = "arn:aws:iam::111122223333:role/own" } }
    }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  assert {
    condition     = { for label, source in aws_appsync_datasource.this : label => source.type } == { orders = "AMAZON_DYNAMODB", read = "AMAZON_DYNAMODB", fn = "AWS_LAMBDA", db = "RELATIONAL_DATABASE", db_plain = "RELATIONAL_DATABASE", bus = "AMAZON_EVENTBRIDGE", search = "AMAZON_OPENSEARCH_SERVICE", steps = "HTTP", far = "HTTP", web = "HTTP", ai = "AMAZON_BEDROCK_RUNTIME", own = "AWS_LAMBDA" }
    error_message = "Each block gives its type."
  }

  assert {
    condition     = local.source_statements["orders"][1] == { Sid = "UseKeyOfTable", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222"], Condition = { StringEquals = { "kms:EncryptionContext:aws:dynamodb:tableName" = "orders" } } } && length(local.source_statements["read"]) == 1
    error_message = "A table with your own key needs a right on this key, only for this table."
  }

  assert {
    condition     = aws_appsync_datasource.this["orders"].api_id == "abc123" && aws_appsync_datasource.this["orders"].name == "orders" && aws_appsync_datasource.this["orders"].description == "Orders" && aws_appsync_datasource.this["orders"].dynamodb_config[0].table_name == "orders" && aws_appsync_datasource.this["orders"].dynamodb_config[0].region == "eu-west-1" && aws_appsync_datasource.this["fn"].lambda_config[0].function_arn == "arn:aws:lambda:us-east-1:111122223333:function:stock:live"
    error_message = "Tables and functions must reach AWS."
  }

  assert {
    condition     = aws_appsync_datasource.this["db"].relational_database_config[0].source_type == "RDS_HTTP_ENDPOINT" && aws_appsync_datasource.this["db"].relational_database_config[0].http_endpoint_config[0].db_cluster_identifier == "arn:aws:rds:us-east-1:111122223333:cluster:db" && aws_appsync_datasource.this["db"].relational_database_config[0].http_endpoint_config[0].aws_secret_store_arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:db-AbCdEf" && aws_appsync_datasource.this["db"].relational_database_config[0].http_endpoint_config[0].database_name == "main" && aws_appsync_datasource.this["db"].relational_database_config[0].http_endpoint_config[0].schema == "public" && aws_appsync_datasource.this["db"].relational_database_config[0].http_endpoint_config[0].region == "us-east-1"
    error_message = "The database must reach AWS."
  }

  assert {
    condition     = aws_appsync_datasource.this["bus"].event_bridge_config[0].event_bus_arn == "arn:aws:events:us-east-1:111122223333:event-bus/shop" && aws_appsync_datasource.this["search"].opensearchservice_config[0].endpoint == "https://search-orders.eu-west-1.es.amazonaws.com" && aws_appsync_datasource.this["search"].opensearchservice_config[0].region == "eu-west-1"
    error_message = "The bus and the domain must reach AWS."
  }

  assert {
    condition     = aws_appsync_datasource.this["steps"].http_config[0].endpoint == "https://states.us-east-1.amazonaws.com" && aws_appsync_datasource.this["steps"].http_config[0].authorization_config[0].authorization_type == "AWS_IAM" && aws_appsync_datasource.this["steps"].http_config[0].authorization_config[0].aws_iam_config[0].signing_region == "us-east-1" && aws_appsync_datasource.this["steps"].http_config[0].authorization_config[0].aws_iam_config[0].signing_service_name == "states" && aws_appsync_datasource.this["far"].http_config[0].authorization_config[0].aws_iam_config[0].signing_region == "eu-west-1" && length(aws_appsync_datasource.this["web"].http_config[0].authorization_config) == 0
    error_message = "Calls to AWS are signed for the right Region, others are not."
  }

  assert {
    condition     = aws_appsync_datasource.this["web"].service_role_arn == null && aws_appsync_datasource.this["own"].service_role_arn == "arn:aws:iam::111122223333:role/own" && aws_appsync_datasource.this["fn"].service_role_arn == "arn:aws:iam::111122223333:role/mocked" && toset(keys(module.source_role)) == toset(["orders", "read", "fn", "db", "db_plain", "bus", "search", "steps", "far", "ai"])
    error_message = "A role exists only where AWS needs one and the caller has none."
  }

  assert {
    condition     = toset(keys(output.data_source_role_arns)) == toset(["orders", "read", "fn", "db", "db_plain", "bus", "search", "steps", "far", "ai", "own"]) && output.data_source_role_arns["own"] == "arn:aws:iam::111122223333:role/own"
    error_message = "The output has every role."
  }

  assert {
    condition     = jsondecode(local.source_policies["orders"]).Statement[0].Resource == ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders", "arn:aws:dynamodb:eu-west-1:111122223333:table/orders/index/*"] && contains(jsondecode(local.source_policies["orders"]).Statement[0].Action, "dynamodb:PutItem") && jsondecode(local.source_policies["read"]).Statement[0].Action == ["dynamodb:BatchGetItem", "dynamodb:GetItem", "dynamodb:Query", "dynamodb:Scan"]
    error_message = "A table is limited to its ARN, and read_only allows no changes."
  }

  assert {
    condition     = jsondecode(local.source_policies["fn"]).Statement == [{ Sid = "CallFunction", Effect = "Allow", Action = ["lambda:InvokeFunction"], Resource = ["arn:aws:lambda:us-east-1:111122223333:function:stock:live"] }] && jsondecode(local.source_policies["bus"]).Statement == [{ Sid = "SendEvents", Effect = "Allow", Action = ["events:PutEvents"], Resource = ["arn:aws:events:us-east-1:111122223333:event-bus/shop"] }] && jsondecode(local.source_policies["search"]).Statement[0].Resource == ["arn:aws:es:eu-west-1:111122223333:domain/orders/*"] && length(jsondecode(local.source_policies["search"]).Statement[0].Action) == 5
    error_message = "Functions, buses and domains are limited to their ARN."
  }

  assert {
    condition     = [for statement in jsondecode(local.source_policies["db"]).Statement : "${statement.Action[0]} ${statement.Resource[0]}"] == ["rds-data:ExecuteStatement arn:aws:rds:us-east-1:111122223333:cluster:db", "secretsmanager:GetSecretValue arn:aws:secretsmanager:us-east-1:111122223333:secret:db-AbCdEf", "kms:Decrypt arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] && length(jsondecode(local.source_policies["db_plain"]).Statement) == 2
    error_message = "A database needs its secret, and the key only when it is named."
  }

  assert {
    condition     = jsondecode(local.source_policies["steps"]).Statement[0].Action == ["states:StartExecution"] && jsondecode(local.source_policies["steps"]).Statement[0].Resource == ["arn:aws:states:us-east-1:111122223333:stateMachine:returns"] && [for statement in jsondecode(local.source_policies["ai"]).Statement : "${statement.Action[0]} ${statement.Resource[0]}"] == ["bedrock:InvokeModel arn:aws:bedrock:us-east-1::foundation-model/example", "bedrock:ApplyGuardrail arn:aws:bedrock:us-east-1:111122223333:guardrail/abc"]
    error_message = "Signed calls and models are limited to their ARNs."
  }

  assert {
    condition     = module.source_role["orders"].name == "shop-dev-live-events-source-orders-us-east-1"
    error_message = "The role name must follow the standard."
  }
}

run "extras" {
  command   = apply
  state_key = "extras"

  providers = {
    aws = aws.random_id
  }

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    domain      = { name = "live.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/abc" }
    web_acl     = { arn = "arn:aws:wafv2:us-east-1:111122223333:regional/webacl/shop/abc" }
    api_logs    = { create = true, level = "ALL", retention_in_days = 7, managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"] }
    alarms      = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", disabled = ["latency"], thresholds = { client_errors = 100, server_errors = 9 } }
    alerts = {
      all    = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["deleted", "channels_changed"] }
      paused = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", enabled = false }
    }
  }

  assert {
    condition     = aws_appsync_domain_name.this[0].domain_name == "live.example.com" && aws_appsync_domain_name.this[0].certificate_arn == "arn:aws:acm:us-east-1:111122223333:certificate/abc" && aws_appsync_domain_name_api_association.this[0].api_id == output.id && aws_appsync_domain_name_api_association.this[0].domain_name == "live.example.com" && output.domain_target == "d111111abcdef8.cloudfront.net" && output.domain_zone_id == "Z2FDTNDATAQYW2"
    error_message = "The domain points to the API."
  }

  assert {
    condition     = aws_wafv2_web_acl_association.this[0].web_acl_arn == "arn:aws:wafv2:us-east-1:111122223333:regional/webacl/shop/abc" && aws_wafv2_web_acl_association.this[0].resource_arn == output.arn
    error_message = "The web ACL protects the API."
  }

  assert {
    condition     = aws_appsync_api.this.event_config[0].log_config[0].cloudwatch_logs_role_arn == "arn:aws:iam::111122223333:role/mocked" && aws_appsync_api.this.event_config[0].log_config[0].log_level == "ALL" && module.log_group[0].name == "/aws/appsync/apis/${output.id}" && module.log_group[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && module.log_role[0].name == "shop-dev-live-events-logs-us-east-1"
    error_message = "The logs have your key and a role."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["server_errors", "client_errors", "failed_events", "connection_errors", "dropped_messages"]) && local.alarms["server_errors"].threshold == 9 && local.alarms["client_errors"].threshold == 100 && local.alarms["failed_events"].metric_queries.total.expression == "SELECT SUM(\"FailedEvents\") FROM \"AWS/AppSync\" WHERE EventAPIId = '${output.id}'"
    error_message = "The alarms use the thresholds and skip the disabled one."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern).detail.eventName == ["CreateChannelNamespace", "CreateDataSource", "DeleteApi", "DeleteChannelNamespace", "DeleteDataSource", "UpdateChannelNamespace", "UpdateDataSource"] && jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern).detail.requestParameters.apiId == [output.id]
    error_message = "An alert names only this API."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["all"].name == "shop-dev-live-events-all" && aws_cloudwatch_event_rule.alert["paused"].state == "DISABLED" && aws_cloudwatch_event_target.alert["all"].arn == "arn:aws:sns:us-east-1:111122223333:alerts"
    error_message = "Alerts go to the topic and can be paused."
  }
}

run "extras_off" {
  command   = apply
  state_key = "extras"

  providers = {
    aws = aws.random_id
  }

  assert {
    condition     = length(aws_appsync_domain_name.this) + length(aws_appsync_domain_name_api_association.this) + length(aws_wafv2_web_acl_association.this) + length(module.log_group) + length(module.log_role) + length(aws_cloudwatch_event_rule.alert) + length(output.alarm_arns) == 0 && length(aws_appsync_api.this.event_config[0].log_config) == 0 && output.id == run.extras.id
    error_message = "Everything extra goes, the API stays."
  }
}

run "logs_with_aws_key" {
  command = apply

  variables {
    encryption = "aws_key"
    api_logs   = { create = true, level = "NONE", retention_in_days = 0, role = { arn = "arn:aws:iam::111122223333:role/logs" } }
  }

  assert {
    condition     = aws_appsync_api.this.event_config[0].log_config[0].cloudwatch_logs_role_arn == "arn:aws:iam::111122223333:role/logs" && length(module.log_role) == 0 && length(module.log_group) == 1
    error_message = "Your own role is used, and the module makes none."
  }
}

run "longest_name" {
  command = apply

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  assert {
    condition     = length(aws_appsync_api.this.name) == 50
    error_message = "50 characters are allowed."
  }
}

run "authorizer_in_another_region" {
  command = apply

  variables {
    authentication = [{ type = "lambda", function_arn = "arn:aws:lambda:eu-west-1:111122223333:function:check" }]
  }

  assert {
    condition     = aws_lambda_permission.authorizer[0].region == "eu-west-1" && aws_appsync_api.this.event_config[0].auth_provider[0].lambda_authorizer_config[0].authorizer_result_ttl_in_seconds == 0
    error_message = "The permission is made in the Region of the function, and its answer is not kept."
  }
}

run "own_permission" {
  command = apply

  variables {
    authentication = [{ type = "lambda", function_arn = "arn:aws:lambda:us-east-1:111122223333:function:check", create_permission = false }]
  }

  assert {
    condition     = length(aws_lambda_permission.authorizer) == 0
    error_message = "The caller gives the permission."
  }
}

run "wrong_application" {
  command = plan

  variables {
    application = "my shop"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "wrong_name_length" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "wrong_tags_count" {
  command = plan

  variables {
    tags = { for number in range(47) : "key${number}" => "value" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_key" {
  command = plan

  variables {
    tags = { "a b" = "c" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_value" {
  command = plan

  variables {
    tags = { a = "c;d" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_aws" {
  command = plan

  variables {
    tags = { "AWS:a" = "b" }
  }

  expect_failures = [var.tags]
}

run "wrong_auth_empty" {
  command = plan

  variables {
    authentication = []
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_type" {
  command = plan

  variables {
    authentication = [{ type = "AWS_IAM" }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_pool_missing" {
  command = plan

  variables {
    authentication = [{ type = "cognito" }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_issuer_missing" {
  command = plan

  variables {
    authentication = [{ type = "oidc" }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_function_missing" {
  command = plan

  variables {
    authentication = [{ type = "lambda" }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_pool_extra" {
  command = plan

  variables {
    authentication = [{ type = "iam", user_pool_id = "us-east-1_AbCdEf123" }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_client_ids" {
  command = plan

  variables {
    authentication = [{ type = "iam", client_ids = ["a"] }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_client_id" {
  command = plan

  variables {
    authentication = [{ type = "cognito", user_pool_id = "us-east-1_AbCdEf123", client_ids = ["a|b"] }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_pool" {
  command = plan

  variables {
    authentication = [{ type = "cognito", user_pool_id = "pool" }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_issuer" {
  command = plan

  variables {
    authentication = [{ type = "oidc", issuer = "http://a.example.com" }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_ttl" {
  command = plan

  variables {
    authentication = [{ type = "oidc", issuer = "https://a.example.com", iat_ttl_ms = 0 }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_ttl_type" {
  command = plan

  variables {
    authentication = [{ type = "iam", auth_ttl_ms = 5 }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_function" {
  command = plan

  variables {
    authentication = [{ type = "lambda", function_arn = "check" }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_cache" {
  command = plan

  variables {
    authentication = [{ type = "lambda", function_arn = "arn:aws:lambda:us-east-1:111122223333:function:check", cache_seconds = 3601 }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_pattern" {
  command = plan

  variables {
    authentication = [{ type = "lambda", function_arn = "arn:aws:lambda:us-east-1:111122223333:function:check", token_pattern = "(" }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_twice" {
  command = plan

  variables {
    authentication = [{ type = "iam" }, { type = "iam" }]
  }

  expect_failures = [var.authentication]
}

run "wrong_source_label" {
  command = plan

  variables {
    data_sources = { "a-b" = { http = { endpoint = "https://a.example.com" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_null" {
  command = plan

  variables {
    data_sources = { a = null }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_none" {
  command = plan

  variables {
    data_sources = { a = {} }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_two" {
  command = plan

  variables {
    data_sources = { a = { http = { endpoint = "https://a.example.com" }, lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_table" {
  command = plan

  variables {
    data_sources = { a = { dynamodb = { table_arn = "orders" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_table_account" {
  command = plan

  variables {
    data_sources = { a = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:444455556666:table/orders" } } }
  }

  expect_failures = [aws_appsync_datasource.this["a"]]
}

run "wrong_source_function" {
  command = plan

  variables {
    data_sources = { a = { lambda = { function_arn = "stock" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_cluster" {
  command = plan

  variables {
    data_sources = { a = { aurora = { cluster_arn = "db", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:db" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_secret" {
  command = plan

  variables {
    data_sources = { a = { aurora = { cluster_arn = "arn:aws:rds:us-east-1:111122223333:cluster:db", secret_arn = "db" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_secret_key" {
  command = plan

  variables {
    data_sources = { a = { aurora = { cluster_arn = "arn:aws:rds:us-east-1:111122223333:cluster:db", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:db", secret_kms_key_arn = "key" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_bus" {
  command = plan

  variables {
    data_sources = { a = { eventbridge = { event_bus_arn = "default" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_domain" {
  command = plan

  variables {
    data_sources = { a = { opensearch = { domain_arn = "orders", endpoint = "https://a.example.com" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_domain_endpoint" {
  command = plan

  variables {
    data_sources = { a = { opensearch = { domain_arn = "arn:aws:es:us-east-1:111122223333:domain/orders", endpoint = "a.example.com" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_http" {
  command = plan

  variables {
    data_sources = { a = { http = { endpoint = "http://a.example.com" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_http_path" {
  command = plan

  variables {
    data_sources = { a = { http = { endpoint = "https://a.example.com/v1" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_sign_action" {
  command = plan

  variables {
    data_sources = { a = { http = { endpoint = "https://a.example.com", sign = { service = "states", actions = ["states:*"], resource_arns = ["arn:aws:states:us-east-1:111122223333:stateMachine:a"] } } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_sign_arn" {
  command = plan

  variables {
    data_sources = { a = { http = { endpoint = "https://a.example.com", sign = { service = "states", actions = ["states:StartExecution"], resource_arns = ["*"] } } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_sign_empty" {
  command = plan

  variables {
    data_sources = { a = { http = { endpoint = "https://a.example.com", sign = { service = "states", actions = [], resource_arns = ["arn:aws:states:us-east-1:111122223333:stateMachine:a"] } } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_sign_region" {
  command = plan

  variables {
    data_sources = { a = { http = { endpoint = "https://a.example.com", sign = { region = "Virginia", service = "states", actions = ["states:StartExecution"], resource_arns = ["arn:aws:states:us-east-1:111122223333:stateMachine:a"] } } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_model" {
  command = plan

  variables {
    data_sources = { a = { bedrock = { model_arns = ["example"] } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_model_empty" {
  command = plan

  variables {
    data_sources = { a = { bedrock = { model_arns = [] } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_guardrail" {
  command = plan

  variables {
    data_sources = { a = { bedrock = { model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/a"], guardrail_arns = ["a"] } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_role" {
  command = plan

  variables {
    data_sources = { a = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, role = { arn = "admin" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_role_and_policies" {
  command = plan

  variables {
    data_sources = { a = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" }, role = { arn = "arn:aws:iam::111122223333:role/a" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/a"] } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_role_for_http" {
  command = plan

  variables {
    data_sources = { a = { http = { endpoint = "https://a.example.com" }, role = { arn = "arn:aws:iam::111122223333:role/a" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_name_dot" {
  command = plan

  variables {
    name = "a.b"
  }

  expect_failures = [var.name]
}

run "wrong_connect" {
  command = plan

  variables {
    connect_with = ["cognito"]
  }

  expect_failures = [var.connect_with]
}

run "wrong_connect_empty" {
  command = plan

  variables {
    connect_with = []
  }

  expect_failures = [var.connect_with]
}

run "wrong_publish" {
  command = plan

  variables {
    publish_with = ["cognito"]
  }

  expect_failures = [var.publish_with]
}

run "wrong_subscribe" {
  command = plan

  variables {
    subscribe_with = ["cognito"]
  }

  expect_failures = [var.subscribe_with]
}

run "wrong_channels_empty" {
  command = plan

  variables {
    channels = {}
  }

  expect_failures = [var.channels]
}

run "wrong_channel_name" {
  command = plan

  variables {
    channels = { "a_b" = {} }
  }

  expect_failures = [var.channels]
}

run "wrong_channel_null" {
  command = plan

  variables {
    channels = { a = null }
  }

  expect_failures = [var.channels]
}

run "wrong_channel_code" {
  command = plan

  variables {
    channels = { a = { code = "" } }
  }

  expect_failures = [var.channels]
}

run "wrong_channel_auth" {
  command = plan

  variables {
    channels = { a = { publish_with = ["oidc"] } }
  }

  expect_failures = [var.channels]
}

run "wrong_channel_auth_empty" {
  command = plan

  variables {
    channels = { a = { subscribe_with = [] } }
  }

  expect_failures = [var.channels]
}

run "wrong_channel_source" {
  command = plan

  variables {
    channels = { a = { code = "x", on_publish = { data_source = "other" } } }
  }

  expect_failures = [var.channels]
}

run "wrong_channel_no_code" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    channels     = { a = { on_publish = { data_source = "table" } } }
  }

  expect_failures = [var.channels]
}

run "wrong_channel_direct" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    channels     = { a = { on_publish = { data_source = "table", direct = true } } }
  }

  expect_failures = [var.channels]
}

run "wrong_channel_wait" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    channels     = { a = { code = "x", on_subscribe = { data_source = "fn", wait = false } } }
  }

  expect_failures = [var.channels]
}

run "wrong_boundary" {
  command = plan

  variables {
    permissions_boundary_arn = "boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "wrong_web_acl" {
  command = plan

  variables {
    web_acl = { arn = "arn:aws:wafv2:us-east-1:111122223333:global/webacl/a/b" }
  }

  expect_failures = [var.web_acl]
}

run "wrong_domain_name" {
  command = plan

  variables {
    domain = { name = "https://a.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/a" }
  }

  expect_failures = [var.domain]
}

run "wrong_domain_certificate" {
  command = plan

  variables {
    domain = { name = "a.example.com", certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/a" }
  }

  expect_failures = [var.domain]
}

run "wrong_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "wrong_key_missing" {
  command = plan

  variables {
    api_logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_extra" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/shop"
    api_logs    = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_log_level" {
  command = plan

  variables {
    api_logs = { level = "WARN" }
  }

  expect_failures = [var.api_logs]
}

run "wrong_log_days" {
  command = plan

  variables {
    api_logs = { retention_in_days = 2 }
  }

  expect_failures = [var.api_logs]
}

run "wrong_log_role" {
  command = plan

  variables {
    api_logs = { role = { arn = "admin" } }
  }

  expect_failures = [var.api_logs]
}

run "wrong_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "topic" }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_key" {
  command = plan

  variables {
    alarms = { disabled = ["cpu"] }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { latency = 0 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alert_label" {
  command = plan

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:a" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_topic" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:a.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_event" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:a", events = ["created"] } }
  }

  expect_failures = [var.alerts]
}

run "wrong_auth_permission" {
  command = plan

  variables {
    authentication = [{ type = "iam", create_permission = false }]
  }

  expect_failures = [var.authentication]
}
