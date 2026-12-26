variables {
  application = "shop"
  environment = "dev"
  name        = "orders"
  schema      = "type Order { id: ID! } type Query { getOrder(id: ID!): Order listOrders: [Order] } type Mutation { placeOrder(id: ID!): Order }"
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

  mock_resource "aws_appsync_graphql_api" {
    defaults = {
      id  = "abc123"
      arn = "arn:aws:appsync:us-east-1:111122223333:apis/abc123"
      uris = {
        GRAPHQL  = "https://abc.appsync-api.us-east-1.amazonaws.com/graphql"
        REALTIME = "wss://abc.appsync-realtime-api.us-east-1.amazonaws.com/graphql"
      }
    }
  }

  mock_resource "aws_appsync_function" {
    defaults = { function_id = "fn1" }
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

  mock_resource "aws_appsync_graphql_api" {
    defaults = {
      arn = "arn:aws:appsync:us-east-1:111122223333:apis/abc123"
      uris = {
        GRAPHQL  = "https://abc.appsync-api.us-east-1.amazonaws.com/graphql"
        REALTIME = "wss://abc.appsync-realtime-api.us-east-1.amazonaws.com/graphql"
      }
    }
  }

  mock_resource "aws_appsync_function" {
    defaults = { function_id = "fn1" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_appsync_graphql_api.this.name == "shop-dev-orders" && aws_appsync_graphql_api.this.api_type == "GRAPHQL" && aws_appsync_graphql_api.this.schema == var.schema && aws_appsync_graphql_api.this.merged_api_execution_role_arn == null
    error_message = "A normal API with the schema of the caller."
  }

  assert {
    condition     = aws_appsync_graphql_api.this.authentication_type == "AWS_IAM" && length(aws_appsync_graphql_api.this.additional_authentication_provider) == 0 && aws_appsync_graphql_api.this.visibility == "PRIVATE" && aws_appsync_graphql_api.this.introspection_config == "DISABLED"
    error_message = "Only signed AWS requests, only from the VPC, and nobody reads the schema."
  }

  assert {
    condition     = aws_appsync_graphql_api.this.query_depth_limit == 0 && aws_appsync_graphql_api.this.resolver_count_limit == 0 && !aws_appsync_graphql_api.this.xray_enabled && length(aws_appsync_graphql_api.this.enhanced_metrics_config) == 0 && length(aws_appsync_graphql_api.this.log_config) == 0
    error_message = "No limits, traces, extra metrics or logs."
  }

  assert {
    condition     = aws_appsync_graphql_api.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-orders", ManagedBy = "Terraform" })
    error_message = "The governance tags must be there."
  }

  assert {
    condition     = length(aws_appsync_datasource.this) + length(aws_appsync_function.this) + length(aws_appsync_resolver.this) + length(aws_appsync_api_cache.this) + length(aws_appsync_domain_name.this) + length(aws_wafv2_web_acl_association.this) + length(aws_appsync_source_api_association.this) + length(aws_lambda_permission.authorizer) + length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "Everything else is off."
  }

  assert {
    condition     = length(module.log_group) + length(module.log_role) + length(module.merge_role) + length(module.source_role) + length(output.alarm_arns) + length(output.data_source_role_arns) == 0
    error_message = "No log group, role or alarm."
  }

  assert {
    condition     = output.id == "abc123" && output.arn == "arn:aws:appsync:us-east-1:111122223333:apis/abc123" && output.ready_arn == output.arn && output.url == "https://abc.appsync-api.us-east-1.amazonaws.com/graphql" && output.realtime_url == "wss://abc.appsync-realtime-api.us-east-1.amazonaws.com/graphql" && output.domain_target == null && output.domain_zone_id == null
    error_message = "The outputs must name the API."
  }

  assert {
    condition     = jsondecode(output.invoke_policy_json).Statement == [{ Sid = "CallApi", Effect = "Allow", Action = ["appsync:GraphQL"], Resource = ["arn:aws:appsync:us-east-1:111122223333:apis/abc123", "arn:aws:appsync:us-east-1:111122223333:apis/abc123/*"] }]
    error_message = "Callers get rights only for this API."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                     = null
    authentication           = null
    public_access            = null
    introspection            = null
    query_depth_limit        = null
    resolver_count_limit     = null
    data_sources             = null
    functions                = null
    resolvers                = null
    cache                    = null
    merged_api               = null
    xray_tracing             = null
    enhanced_metrics         = null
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
    condition     = aws_appsync_graphql_api.this.authentication_type == "AWS_IAM" && aws_appsync_graphql_api.this.visibility == "PRIVATE" && length(aws_appsync_graphql_api.this.log_config) == 0 && length(aws_appsync_datasource.this) == 0 && length(output.alarm_arns) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command = apply

  variables {
    kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    authentication = [{ type = "cognito", user_pool_id = "us-east-1_AbCdEf123", allow_by_default = null, client_ids = null, cache_seconds = null, issuer = null, function_arn = null, token_pattern = null, create_permission = null, auth_ttl_ms = null, iat_ttl_ms = null }]
    data_sources   = { fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:stock" }, none = null, role = null, managed_policy_arns = null, description = null } }
    resolvers      = { "Query.getOrder" = { data_source = "fn", functions = null, code = null, max_batch_size = null, cache = null } }
    cache          = { type = null, behavior = null, ttl_seconds = null }
    api_logs       = { create = true, level = null, full_messages = null, retention_in_days = null, role = null, managed_policy_arns = null }
    alarms         = { create = true, sns_topic_arn = null, disabled = null, thresholds = null }
    alerts         = { all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = null, enabled = null } }
  }

  assert {
    condition     = aws_appsync_graphql_api.this.user_pool_config[0].default_action == "ALLOW" && aws_appsync_graphql_api.this.user_pool_config[0].app_id_client_regex == null && aws_appsync_graphql_api.this.log_config[0].field_log_level == "ERROR" && aws_appsync_graphql_api.this.log_config[0].exclude_verbose_content && aws_appsync_api_cache.this[0].type == "SMALL" && length(output.alarm_arns) == 4 && aws_cloudwatch_event_rule.alert["all"].state == "ENABLED"
    error_message = "null fields must use the defaults."
  }

  assert {
    condition     = aws_appsync_resolver.this["Query.getOrder"].code == null && length(aws_appsync_resolver.this["Query.getOrder"].runtime) == 0 && aws_appsync_resolver.this["Query.getOrder"].kind == "UNIT"
    error_message = "A Lambda function works without code."
  }
}

run "cognito_first" {
  command = apply

  variables {
    authentication = [
      { type = "cognito", user_pool_id = "eu-west-1_AbCdEf123", client_ids = ["abc", "def"], allow_by_default = false },
      { type = "cognito", user_pool_id = "us-east-1_ZyXwVu987", client_ids = ["ghi"] },
      { type = "iam" },
      { type = "api_key" },
      { type = "oidc", issuer = "https://login.example.com", client_ids = ["app.one"], auth_ttl_ms = 1000, iat_ttl_ms = 2000 },
      { type = "oidc", issuer = "https://other.example.com" },
      { type = "lambda", function_arn = "arn:aws:lambda:us-east-1:111122223333:function:check:live", cache_seconds = 3600, token_pattern = "^a+$" },
    ]
  }

  assert {
    condition     = aws_appsync_graphql_api.this.authentication_type == "AMAZON_COGNITO_USER_POOLS" && aws_appsync_graphql_api.this.user_pool_config[0].user_pool_id == "eu-west-1_AbCdEf123" && aws_appsync_graphql_api.this.user_pool_config[0].aws_region == "eu-west-1" && aws_appsync_graphql_api.this.user_pool_config[0].default_action == "DENY" && aws_appsync_graphql_api.this.user_pool_config[0].app_id_client_regex == "^(abc|def)$"
    error_message = "The first entry is the default, limited to its clients."
  }

  assert {
    condition     = [for provider in aws_appsync_graphql_api.this.additional_authentication_provider : provider.authentication_type] == ["AMAZON_COGNITO_USER_POOLS", "AWS_IAM", "API_KEY", "OPENID_CONNECT", "OPENID_CONNECT", "AWS_LAMBDA"]
    error_message = "The others keep their order."
  }

  assert {
    condition     = aws_appsync_graphql_api.this.additional_authentication_provider[0].user_pool_config[0].app_id_client_regex == "^(ghi)$" && aws_appsync_graphql_api.this.additional_authentication_provider[0].user_pool_config[0].aws_region == "us-east-1" && aws_appsync_graphql_api.this.additional_authentication_provider[3].openid_connect_config[0].client_id == "^(app\\.one)$" && aws_appsync_graphql_api.this.additional_authentication_provider[3].openid_connect_config[0].issuer == "https://login.example.com" && aws_appsync_graphql_api.this.additional_authentication_provider[3].openid_connect_config[0].auth_ttl == 1000 && aws_appsync_graphql_api.this.additional_authentication_provider[3].openid_connect_config[0].iat_ttl == 2000 && aws_appsync_graphql_api.this.additional_authentication_provider[4].openid_connect_config[0].client_id == null
    error_message = "Each provider gets its own settings."
  }

  assert {
    condition     = aws_appsync_graphql_api.this.additional_authentication_provider[5].lambda_authorizer_config[0].authorizer_uri == "arn:aws:lambda:us-east-1:111122223333:function:check:live" && aws_appsync_graphql_api.this.additional_authentication_provider[5].lambda_authorizer_config[0].authorizer_result_ttl_in_seconds == 3600 && aws_appsync_graphql_api.this.additional_authentication_provider[5].lambda_authorizer_config[0].identity_validation_expression == "^a+$"
    error_message = "The authorizer gets its settings."
  }

  assert {
    condition     = aws_lambda_permission.authorizer[0].function_name == "arn:aws:lambda:us-east-1:111122223333:function:check" && aws_lambda_permission.authorizer[0].qualifier == "live" && aws_lambda_permission.authorizer[0].region == "us-east-1" && aws_lambda_permission.authorizer[0].principal == "appsync.amazonaws.com" && aws_lambda_permission.authorizer[0].source_arn == "arn:aws:appsync:us-east-1:111122223333:apis/abc123" && aws_lambda_permission.authorizer[0].source_account == "111122223333" && aws_lambda_permission.authorizer[0].action == "lambda:InvokeFunction" && aws_lambda_permission.authorizer[0].statement_id == "shop-dev-orders-graphql-authorizer"
    error_message = "Only this API may call the function."
  }
}

run "oidc_first" {
  command = apply

  variables {
    authentication = [{ type = "oidc", issuer = "https://login.example.com", client_ids = ["app"], auth_ttl_ms = 5, iat_ttl_ms = 6 }]
  }

  assert {
    condition     = aws_appsync_graphql_api.this.authentication_type == "OPENID_CONNECT" && aws_appsync_graphql_api.this.openid_connect_config[0].issuer == "https://login.example.com" && aws_appsync_graphql_api.this.openid_connect_config[0].client_id == "^(app)$" && aws_appsync_graphql_api.this.openid_connect_config[0].auth_ttl == 5 && aws_appsync_graphql_api.this.openid_connect_config[0].iat_ttl == 6 && length(aws_appsync_graphql_api.this.user_pool_config) == 0
    error_message = "OIDC can be the default."
  }
}

run "lambda_first" {
  command = apply

  variables {
    authentication = [{ type = "lambda", function_arn = "arn:aws:lambda:us-east-1:111122223333:function:check", token_pattern = "^b$" }]
  }

  assert {
    condition     = aws_appsync_graphql_api.this.authentication_type == "AWS_LAMBDA" && aws_appsync_graphql_api.this.lambda_authorizer_config[0].authorizer_uri == "arn:aws:lambda:us-east-1:111122223333:function:check" && aws_appsync_graphql_api.this.lambda_authorizer_config[0].authorizer_result_ttl_in_seconds == 0 && aws_appsync_graphql_api.this.lambda_authorizer_config[0].identity_validation_expression == "^b$" && aws_lambda_permission.authorizer[0].qualifier == null
    error_message = "A function can be the default."
  }
}

run "settings" {
  command = apply

  variables {
    public_access        = true
    introspection        = true
    query_depth_limit    = 75
    resolver_count_limit = 10000
    xray_tracing         = true
    enhanced_metrics     = ["resolvers"]
    tags                 = { Team = "shop", Name = "wrong" }
  }

  assert {
    condition     = aws_appsync_graphql_api.this.visibility == "GLOBAL" && aws_appsync_graphql_api.this.introspection_config == "ENABLED" && aws_appsync_graphql_api.this.query_depth_limit == 75 && aws_appsync_graphql_api.this.resolver_count_limit == 10000 && aws_appsync_graphql_api.this.xray_enabled && aws_appsync_graphql_api.this.tags["Team"] == "shop" && aws_appsync_graphql_api.this.tags["Name"] == "shop-dev-orders"
    error_message = "Each setting must reach the API."
  }

  assert {
    condition     = aws_appsync_graphql_api.this.enhanced_metrics_config[0].resolver_level_metrics_behavior == "FULL_REQUEST_RESOLVER_METRICS" && aws_appsync_graphql_api.this.enhanced_metrics_config[0].data_source_level_metrics_behavior == "PER_DATA_SOURCE_METRICS" && aws_appsync_graphql_api.this.enhanced_metrics_config[0].operation_level_metrics_config == "DISABLED"
    error_message = "Only the chosen metrics are on."
  }
}

run "other_metrics" {
  command = apply

  variables {
    enhanced_metrics = ["data_sources", "operations"]
  }

  assert {
    condition     = aws_appsync_graphql_api.this.enhanced_metrics_config[0].resolver_level_metrics_behavior == "PER_RESOLVER_METRICS" && aws_appsync_graphql_api.this.enhanced_metrics_config[0].data_source_level_metrics_behavior == "FULL_REQUEST_DATA_SOURCE_METRICS" && aws_appsync_graphql_api.this.enhanced_metrics_config[0].operation_level_metrics_config == "ENABLED"
    error_message = "Only the chosen metrics are on."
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
      code     = { none = true }
    }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  assert {
    condition     = { for label, source in aws_appsync_datasource.this : label => source.type } == { orders = "AMAZON_DYNAMODB", read = "AMAZON_DYNAMODB", fn = "AWS_LAMBDA", db = "RELATIONAL_DATABASE", db_plain = "RELATIONAL_DATABASE", bus = "AMAZON_EVENTBRIDGE", search = "AMAZON_OPENSEARCH_SERVICE", steps = "HTTP", far = "HTTP", web = "HTTP", ai = "AMAZON_BEDROCK_RUNTIME", own = "AWS_LAMBDA", code = "NONE" }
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
    condition     = aws_appsync_datasource.this["code"].service_role_arn == null && aws_appsync_datasource.this["web"].service_role_arn == null && aws_appsync_datasource.this["own"].service_role_arn == "arn:aws:iam::111122223333:role/own" && aws_appsync_datasource.this["fn"].service_role_arn == "arn:aws:iam::111122223333:role/mocked" && toset(keys(module.source_role)) == toset(["orders", "read", "fn", "db", "db_plain", "bus", "search", "steps", "far", "ai"])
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
    condition     = module.source_role["orders"].name == "shop-dev-orders-graphql-source-orders-us-east-1"
    error_message = "The role name must follow the standard."
  }
}

run "source_role" {
  command   = apply
  state_key = "sources"

  providers = {
    aws = aws.random_id
  }

  variables {
    data_sources = { fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:stock" } } }
  }

  assert {
    condition     = aws_appsync_datasource.this["fn"].type == "AWS_LAMBDA"
    error_message = "One data source."
  }
}

run "sources_off" {
  command   = apply
  state_key = "sources"

  providers = {
    aws = aws.random_id
  }

  assert {
    condition     = length(aws_appsync_datasource.this) == 0 && length(module.source_role) == 0 && output.id == run.source_role.id
    error_message = "The data source and its role go, the API stays."
  }
}

run "resolvers" {
  command   = apply
  state_key = "resolvers"

  providers = {
    aws = aws.random_id
  }

  variables {
    data_sources = {
      table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }
      fn    = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:stock" } }
    }

    functions = {
      check = { data_source = "fn", max_batch_size = 2000 }
      save  = { data_source = "table", description = "Saves", code = "export function request() {}" }
    }

    resolvers = {
      "Query.getOrder"      = { data_source = "table", code = "export function request() {}", cache = { ttl_seconds = 3600, keys = ["$context.arguments.id", "$context.identity"] } }
      "Query.listOrders"    = { data_source = "fn", max_batch_size = 1 }
      "Mutation.placeOrder" = { functions = ["check", "save"] }
    }

    cache = { type = "LARGE", ttl_seconds = 3600 }
  }

  assert {
    condition     = aws_appsync_function.this["check"].code == null && length(aws_appsync_function.this["check"].runtime) == 0 && aws_appsync_function.this["check"].max_batch_size == 2000 && aws_appsync_function.this["check"].data_source == "fn" && aws_appsync_function.this["check"].name == "check"
    error_message = "A Lambda step needs no code."
  }

  assert {
    condition     = aws_appsync_function.this["save"].code == "export function request() {}" && aws_appsync_function.this["save"].description == "Saves" && aws_appsync_function.this["save"].runtime[0].name == "APPSYNC_JS" && aws_appsync_function.this["save"].runtime[0].runtime_version == "1.0.0"
    error_message = "Other steps run JavaScript."
  }

  assert {
    condition     = aws_appsync_resolver.this["Query.getOrder"].type == "Query" && aws_appsync_resolver.this["Query.getOrder"].field == "getOrder" && aws_appsync_resolver.this["Query.getOrder"].kind == "UNIT" && aws_appsync_resolver.this["Query.getOrder"].data_source == "table" && aws_appsync_resolver.this["Query.getOrder"].code == "export function request() {}" && aws_appsync_resolver.this["Query.getOrder"].runtime[0].name == "APPSYNC_JS" && aws_appsync_resolver.this["Query.getOrder"].runtime[0].runtime_version == "1.0.0"
    error_message = "One data source is a unit resolver."
  }

  assert {
    condition     = aws_appsync_resolver.this["Query.getOrder"].caching_config[0].ttl == 3600 && tolist(aws_appsync_resolver.this["Query.getOrder"].caching_config[0].caching_keys) == tolist(["$context.arguments.id", "$context.identity"]) && length(aws_appsync_resolver.this["Query.listOrders"].caching_config) == 0 && aws_appsync_resolver.this["Query.listOrders"].max_batch_size == 1
    error_message = "Only the chosen resolver is cached."
  }

  assert {
    condition     = aws_appsync_resolver.this["Mutation.placeOrder"].kind == "PIPELINE" && aws_appsync_resolver.this["Mutation.placeOrder"].data_source == null && aws_appsync_resolver.this["Mutation.placeOrder"].pipeline_config[0].functions == tolist(["fn1", "fn1"]) && strcontains(aws_appsync_resolver.this["Mutation.placeOrder"].code, "return ctx.prev.result;") && length(aws_appsync_resolver.this["Query.getOrder"].pipeline_config) == 0
    error_message = "Several functions are a pipeline that returns the last result."
  }

  assert {
    condition     = aws_appsync_api_cache.this[0].type == "LARGE" && aws_appsync_api_cache.this[0].ttl == 3600 && aws_appsync_api_cache.this[0].api_caching_behavior == "PER_RESOLVER_CACHING" && aws_appsync_api_cache.this[0].at_rest_encryption_enabled && aws_appsync_api_cache.this[0].transit_encryption_enabled && aws_appsync_api_cache.this[0].api_id == output.id
    error_message = "The cache is encrypted."
  }
}

run "cache_choices" {
  command = apply

  variables {
    data_sources = { fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    cache        = {}

    resolvers = {
      "Query.getOrder"   = { data_source = "fn", cache = { ttl_seconds = 60 } }
      "Query.listOrders" = { data_source = "fn", cache = { ttl_seconds = 60, keys = ["$context.arguments.id"], without_full_identity = true } }
    }
  }

  assert {
    condition     = try(length(aws_appsync_resolver.this["Query.getOrder"].caching_config[0].caching_keys), 0) == 0 && tolist(aws_appsync_resolver.this["Query.listOrders"].caching_config[0].caching_keys) == tolist(["$context.arguments.id"])
    error_message = "Without keys AWS uses its own, and keys without the identity need the choice of the caller."
  }
}

run "own_pipeline_code" {
  command = apply

  variables {
    data_sources = {
      table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }
      fn    = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:stock" } }
    }

    functions = {
      check = { data_source = "fn", max_batch_size = 2000 }
      save  = { data_source = "table", description = "Saves", code = "export function request() {}" }
    }

    resolvers = { "Mutation.placeOrder" = { functions = ["check"], code = "export function request() {}" } }
    cache     = { behavior = "FULL_REQUEST_CACHING", ttl_seconds = 1 }
  }

  assert {
    condition     = aws_appsync_resolver.this["Mutation.placeOrder"].code == "export function request() {}" && aws_appsync_api_cache.this[0].api_caching_behavior == "FULL_REQUEST_CACHING"
    error_message = "Your own code replaces the default."
  }
}

run "resolvers_off" {
  command   = apply
  state_key = "resolvers"

  providers = {
    aws = aws.random_id
  }

  assert {
    condition     = length(aws_appsync_resolver.this) == 0 && length(aws_appsync_function.this) == 0 && length(aws_appsync_api_cache.this) == 0 && output.id == run.resolvers.id
    error_message = "The resolvers and the cache go, the API stays."
  }
}

run "extras" {
  command   = apply
  state_key = "extras"

  providers = {
    aws = aws.random_id
  }

  variables {
    public_access = true
    kms_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    domain        = { name = "*.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/abc" }
    web_acl       = { arn = "arn:aws:wafv2:us-east-1:111122223333:regional/webacl/shop/abc" }
    api_logs      = { create = true, level = "ALL", full_messages = true, retention_in_days = 7, managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"] }
    alarms        = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", disabled = ["latency"], thresholds = { client_errors = 100, server_errors = 9 } }
    alerts = {
      all    = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["deleted", "keys_changed"] }
      paused = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", enabled = false }
    }
  }

  assert {
    condition     = aws_appsync_domain_name.this[0].domain_name == "*.example.com" && aws_appsync_domain_name.this[0].certificate_arn == "arn:aws:acm:us-east-1:111122223333:certificate/abc" && aws_appsync_domain_name.this[0].description == "Domain of the AppSync API shop-dev-orders." && aws_appsync_domain_name_api_association.this[0].api_id == output.id && aws_appsync_domain_name_api_association.this[0].domain_name == "*.example.com" && output.domain_target == "d111111abcdef8.cloudfront.net" && output.domain_zone_id == "Z2FDTNDATAQYW2"
    error_message = "The domain points to the API."
  }

  assert {
    condition     = aws_wafv2_web_acl_association.this[0].web_acl_arn == "arn:aws:wafv2:us-east-1:111122223333:regional/webacl/shop/abc" && aws_wafv2_web_acl_association.this[0].resource_arn == output.arn
    error_message = "The web ACL protects the API."
  }

  assert {
    condition     = aws_appsync_graphql_api.this.log_config[0].cloudwatch_logs_role_arn == "arn:aws:iam::111122223333:role/mocked" && aws_appsync_graphql_api.this.log_config[0].field_log_level == "ALL" && !aws_appsync_graphql_api.this.log_config[0].exclude_verbose_content && module.log_group[0].name == "/aws/appsync/apis/${output.id}" && module.log_group[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && module.log_role[0].name == "shop-dev-orders-graphql-logs-us-east-1"
    error_message = "The logs have your key and a role."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["server_errors", "client_errors", "connection_errors", "dropped_messages"]) && local.alarms["server_errors"].threshold == 9 && local.alarms["client_errors"].threshold == 100 && local.alarms["client_errors"].metric_name == "4XXError" && local.alarms["server_errors"].dimensions == { GraphQLAPIId = output.id } && local.alarms["server_errors"].namespace == "AWS/AppSync"
    error_message = "The alarms use the thresholds and skip the disabled one."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern) == { source = ["aws.appsync"], "detail-type" = ["AWS API Call via CloudTrail"], detail = { eventSource = ["appsync.amazonaws.com"], eventName = ["CreateApiKey", "DeleteApiKey", "DeleteGraphqlApi", "UpdateApiKey"], requestParameters = { apiId = [output.id] } } }
    error_message = "An alert names only this API."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["all"].name == "shop-dev-orders-graphql-all" && aws_cloudwatch_event_rule.alert["all"].event_bus_name == "default" && aws_cloudwatch_event_rule.alert["all"].tags["Name"] == "shop-dev-orders-graphql-all" && aws_cloudwatch_event_rule.alert["paused"].state == "DISABLED" && length(jsondecode(aws_cloudwatch_event_rule.alert["paused"].event_pattern).detail.eventName) == 10 && aws_cloudwatch_event_target.alert["all"].arn == "arn:aws:sns:us-east-1:111122223333:alerts"
    error_message = "Alerts go to the topic and can be paused."
  }
}

run "extras_off" {
  command   = apply
  state_key = "extras"

  providers = {
    aws = aws.random_id
  }

  variables {
    public_access = true
  }

  assert {
    condition     = length(aws_appsync_domain_name.this) + length(aws_appsync_domain_name_api_association.this) + length(aws_wafv2_web_acl_association.this) + length(module.log_group) + length(module.log_role) + length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) + length(output.alarm_arns) == 0 && length(aws_appsync_graphql_api.this.log_config) == 0 && output.id == run.extras.id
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
    condition     = aws_appsync_graphql_api.this.log_config[0].cloudwatch_logs_role_arn == "arn:aws:iam::111122223333:role/logs" && length(module.log_role) == 0 && length(module.log_group) == 1
    error_message = "Your own role is used, and the module makes none."
  }
}

run "merged" {
  command = apply

  variables {
    schema = null
    merged_api = {
      managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"]
      sources = {
        orders = { api_arn = "arn:aws:appsync:us-east-1:111122223333:apis/orders1", description = "Orders" }
        other  = { api_arn = "arn:aws:appsync:us-east-1:444455556666:apis/other1", auto_merge = false }
      }
    }
  }

  assert {
    condition     = aws_appsync_graphql_api.this.api_type == "MERGED" && aws_appsync_graphql_api.this.schema == null && aws_appsync_graphql_api.this.merged_api_execution_role_arn == "arn:aws:iam::111122223333:role/mocked" && module.merge_role[0].name == "shop-dev-orders-graphql-merge-us-east-1"
    error_message = "A merged API has a role and no schema."
  }

  assert {
    condition     = aws_appsync_source_api_association.this["orders"].merged_api_id == "abc123" && aws_appsync_source_api_association.this["orders"].source_api_arn == "arn:aws:appsync:us-east-1:111122223333:apis/orders1" && aws_appsync_source_api_association.this["orders"].description == "Orders" && aws_appsync_source_api_association.this["orders"].source_api_association_config[0].merge_type == "AUTO_MERGE" && aws_appsync_source_api_association.this["other"].source_api_association_config[0].merge_type == "MANUAL_MERGE" && aws_appsync_source_api_association.this["other"].source_api_arn == "arn:aws:appsync:us-east-1:444455556666:apis/other1"
    error_message = "Each source is joined, also from another account."
  }
}

run "merged_own_role" {
  command = apply

  variables {
    schema     = null
    merged_api = { role = { arn = "arn:aws:iam::111122223333:role/merge" }, sources = { orders = { api_arn = "arn:aws:appsync:us-east-1:111122223333:apis/orders1" } } }
  }

  assert {
    condition     = aws_appsync_graphql_api.this.merged_api_execution_role_arn == "arn:aws:iam::111122223333:role/merge" && length(module.merge_role) == 0
    error_message = "Your own role is used."
  }
}

run "longest_name" {
  command = apply

  variables {
    application = "shop"
    environment = "prod"
    name        = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  assert {
    condition     = length(aws_appsync_graphql_api.this.name) == 128
    error_message = "128 characters are allowed."
  }
}

run "authorizer_in_another_region" {
  command = apply

  variables {
    authentication = [{ type = "lambda", function_arn = "arn:aws:lambda:eu-west-1:111122223333:function:check" }]
  }

  assert {
    condition     = aws_lambda_permission.authorizer[0].region == "eu-west-1" && aws_appsync_graphql_api.this.lambda_authorizer_config[0].authorizer_result_ttl_in_seconds == 0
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
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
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

run "wrong_schema_missing" {
  command = plan

  variables {
    schema = null
  }

  expect_failures = [var.schema]
}

run "wrong_schema_empty" {
  command = plan

  variables {
    schema = " "
  }

  expect_failures = [var.schema]
}

run "wrong_schema_with_merged" {
  command = plan

  variables {
    merged_api = { sources = { a = { api_arn = "arn:aws:appsync:us-east-1:111122223333:apis/a1" } } }
  }

  expect_failures = [var.schema]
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

run "wrong_auth_pool_twice" {
  command = plan

  variables {
    authentication = [{ type = "cognito", user_pool_id = "us-east-1_AbCdEf123" }, { type = "cognito", user_pool_id = "us-east-1_AbCdEf123", client_ids = ["a"] }]
  }

  expect_failures = [var.authentication]
}

run "wrong_auth_allow" {
  command = plan

  variables {
    authentication = [{ type = "iam" }, { type = "cognito", user_pool_id = "us-east-1_AbCdEf123", allow_by_default = false }]
  }

  expect_failures = [var.authentication]
}

run "wrong_depth" {
  command = plan

  variables {
    query_depth_limit = 76
  }

  expect_failures = [var.query_depth_limit]
}

run "wrong_depth_part" {
  command = plan

  variables {
    query_depth_limit = 1.5
  }

  expect_failures = [var.query_depth_limit]
}

run "wrong_count" {
  command = plan

  variables {
    resolver_count_limit = 10001
  }

  expect_failures = [var.resolver_count_limit]
}

run "wrong_source_label" {
  command = plan

  variables {
    data_sources = { "a-b" = { none = true } }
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
    data_sources = { a = { none = true, lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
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

run "wrong_source_role_for_none" {
  command = plan

  variables {
    data_sources = { a = { none = true, role = { arn = "arn:aws:iam::111122223333:role/a" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_source_merged" {
  command = plan

  variables {
    schema       = null
    data_sources = { a = { none = true } }
    merged_api   = { sources = { a = { api_arn = "arn:aws:appsync:us-east-1:111122223333:apis/a1" } } }
  }

  expect_failures = [var.data_sources]
}

run "wrong_function_name" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    functions    = { "a-b" = { data_source = "fn" } }
  }

  expect_failures = [var.functions]
}

run "wrong_function_null" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    functions    = { a = null }
  }

  expect_failures = [var.functions]
}

run "wrong_function_source" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    functions    = { a = { data_source = "other", code = "x" } }
  }

  expect_failures = [var.functions]
}

run "wrong_function_code" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    functions    = { a = { data_source = "table" } }
  }

  expect_failures = [var.functions]
}

run "wrong_function_code_empty" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    functions    = { a = { data_source = "table", code = "" } }
  }

  expect_failures = [var.functions]
}

run "wrong_function_batch" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    functions    = { a = { data_source = "fn", max_batch_size = 2001 } }
  }

  expect_failures = [var.functions]
}

run "wrong_function_batch_source" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    functions    = { a = { data_source = "table", code = "x", max_batch_size = 5 } }
  }

  expect_failures = [var.functions]
}

run "wrong_resolver_key" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    resolvers    = { getOrder = { data_source = "fn" } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_null" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    resolvers    = { "Query.getOrder" = null }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_type" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    resolvers    = { "Other.getOrder" = { data_source = "fn" } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_field" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    resolvers    = { "Query.missing" = { data_source = "fn" } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_empty" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    resolvers    = { "Query.getOrder" = {} }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_source" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    resolvers    = { "Query.getOrder" = { data_source = "other", code = "x" } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_both" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    functions    = { a = { data_source = "fn" } }
    resolvers    = { "Query.getOrder" = { data_source = "fn", functions = ["a"] } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_function" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    resolvers    = { "Query.getOrder" = { functions = ["other"] } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_eleven" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    functions    = { a = { data_source = "fn" } }
    resolvers    = { "Query.getOrder" = { functions = [for number in range(11) : "a"] } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_code" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    resolvers    = { "Query.getOrder" = { data_source = "table" } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_batch" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    resolvers    = { "Query.getOrder" = { data_source = "fn", max_batch_size = 0 } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_batch_pipeline" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    functions    = { a = { data_source = "fn" } }
    resolvers    = { "Query.getOrder" = { functions = ["a"], max_batch_size = 5 } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_cache_off" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    resolvers    = { "Query.getOrder" = { data_source = "fn", cache = { ttl_seconds = 5 } } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_cache_ttl" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    cache        = {}
    resolvers    = { "Query.getOrder" = { data_source = "fn", cache = { ttl_seconds = 3601 } } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_cache_key" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    cache        = {}
    resolvers    = { "Query.getOrder" = { data_source = "fn", cache = { ttl_seconds = 5, keys = ["id"] } } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_cache_behavior" {
  command = plan

  variables {
    data_sources = { table = { dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" } }, fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    cache        = { behavior = "FULL_REQUEST_CACHING" }
    resolvers    = { "Query.getOrder" = { data_source = "fn", cache = { ttl_seconds = 5 } } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_cache_type" {
  command = plan

  variables {
    cache = { type = "T2_SMALL" }
  }

  expect_failures = [var.cache]
}

run "wrong_cache_behavior" {
  command = plan

  variables {
    cache = { behavior = "NONE" }
  }

  expect_failures = [var.cache]
}

run "wrong_cache_ttl" {
  command = plan

  variables {
    cache = { ttl_seconds = 0 }
  }

  expect_failures = [var.cache]
}

run "wrong_merged_empty" {
  command = plan

  variables {
    schema     = null
    merged_api = { sources = {} }
  }

  expect_failures = [var.merged_api]
}

run "wrong_merged_label" {
  command = plan

  variables {
    schema     = null
    merged_api = { sources = { A = { api_arn = "arn:aws:appsync:us-east-1:111122223333:apis/a1" } } }
  }

  expect_failures = [var.merged_api]
}

run "wrong_merged_arn" {
  command = plan

  variables {
    schema     = null
    merged_api = { sources = { a = { api_arn = "a1" } } }
  }

  expect_failures = [var.merged_api]
}

run "wrong_merged_role" {
  command = plan

  variables {
    schema     = null
    merged_api = { role = { arn = "admin" }, sources = { a = { api_arn = "arn:aws:appsync:us-east-1:111122223333:apis/a1" } } }
  }

  expect_failures = [var.merged_api]
}

run "wrong_merged_region" {
  command = plan

  variables {
    schema     = null
    merged_api = { sources = { a = { api_arn = "arn:aws:appsync:eu-west-1:111122223333:apis/a1" } } }
  }

  expect_failures = [aws_appsync_source_api_association.this["a"]]
}

run "wrong_metrics" {
  command = plan

  variables {
    enhanced_metrics = ["all"]
  }

  expect_failures = [var.enhanced_metrics]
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

run "wrong_domain_private" {
  command = plan

  variables {
    domain = { name = "a.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/a" }
  }

  expect_failures = [var.domain]
}

run "wrong_domain_name" {
  command = plan

  variables {
    public_access = true
    domain        = { name = "https://a.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/a" }
  }

  expect_failures = [var.domain]
}

run "wrong_domain_certificate" {
  command = plan

  variables {
    public_access = true
    domain        = { name = "a.example.com", certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/a" }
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

run "wrong_resolver_cache_without_identity" {
  command = plan

  variables {
    data_sources = { fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    cache        = {}
    resolvers    = { "Query.getOrder" = { data_source = "fn", cache = { ttl_seconds = 5, keys = ["$context.arguments.id"] } } }
  }

  expect_failures = [var.resolvers]
}

run "wrong_resolver_cache_with_part_of_identity" {
  command = plan

  variables {
    data_sources = { fn = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:a" } } }
    cache        = {}
    resolvers    = { "Query.getOrder" = { data_source = "fn", cache = { ttl_seconds = 5, keys = ["$context.arguments.id", "$context.identity.sub"] } } }
  }

  expect_failures = [var.resolvers]
}
