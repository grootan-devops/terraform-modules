mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
      arn        = "arn:aws:iam::123456789012:role/terraform"
      user_id    = "AROAEXAMPLEUSERID"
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
      arn            = "arn:aws:kms:us-east-1:123456789012:key/1234abcd-12ab-4cde-8f01-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "123456789012"
    }
  }

  mock_resource "aws_appsync_graphql_api" {
    defaults = {
      id  = "abcdefghijklmnopqrstuvwxyz"
      arn = "arn:aws:appsync:us-east-1:123456789012:apis/abcdefghijklmnopqrstuvwxyz"
      uris = {
        GRAPHQL  = "https://abcdefghijklmnopqrstuvwxyz.appsync-api.us-east-1.amazonaws.com/graphql"
        REALTIME = "wss://abcdefghijklmnopqrstuvwxyz.appsync-realtime-api.us-east-1.amazonaws.com/graphql"
      }
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn       = "arn:aws:iam::123456789012:role/mock-role"
      unique_id = "AROAEXAMPLEROLEID"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:123456789012:log-group:/aws/appsync/apis/abcdefghijklmnopqrstuvwxyz"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:123456789012:alarm:mock"
    }
  }

  mock_resource "aws_appsync_datasource" {
    defaults = {
      arn = "arn:aws:appsync:us-east-1:123456789012:apis/abcdefghijklmnopqrstuvwxyz/datasources/mock"
    }
  }

  mock_resource "aws_appsync_function" {
    defaults = {
      function_id = "mockfunctionid"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:123456789012:key/1234abcd-12ab-4cde-8f01-1234567890ab"
  schema = {
    definition = "type Query { ping: String }"
  }
}

# ---------------------------------------------------------------------------
# Baseline (B1 to B9)
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_appsync_graphql_api.this.name == "shop-dev-orders" && output.name == "shop-dev-orders"
    error_message = "The API name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_appsync_graphql_api.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-orders", ManagedBy = "Terraform" })
    error_message = "The API must carry exactly the four governance tags by default."
  }

  assert {
    condition     = aws_appsync_graphql_api.this.authentication_type == "AWS_IAM" && length(aws_appsync_graphql_api.this.additional_authentication_provider) == 0
    error_message = "The default authentication is AWS_IAM with no additional providers."
  }

  assert {
    condition     = aws_appsync_graphql_api.this.visibility == "PRIVATE" && aws_appsync_graphql_api.this.introspection_config == "DISABLED" && aws_appsync_graphql_api.this.xray_enabled
    error_message = "Defaults are PRIVATE visibility, introspection DISABLED and X-Ray on."
  }

  assert {
    condition     = aws_appsync_graphql_api.this.log_config[0].field_log_level == "ERROR" && aws_appsync_graphql_api.this.log_config[0].exclude_verbose_content && aws_appsync_graphql_api.this.log_config[0].cloudwatch_logs_role_arn == output.role_arn
    error_message = "Logging is always on: ERROR level, verbose content excluded, the module's logging role."
  }

  assert {
    condition     = aws_appsync_graphql_api.this.schema == "type Query { ping: String }"
    error_message = "The schema definition must reach the API unchanged."
  }

  assert {
    condition     = output.log_group_name == "/aws/appsync/apis/abcdefghijklmnopqrstuvwxyz"
    error_message = "The log group must use the AppSync name /aws/appsync/apis/<api id>."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn && module.log_group.kms_key_arn != null
    error_message = "kms_key_arn output must echo the input, and the log group must be encrypted."
  }

  assert {
    condition     = output.uris.GRAPHQL == "https://abcdefghijklmnopqrstuvwxyz.appsync-api.us-east-1.amazonaws.com/graphql" && output.uris.REALTIME != null && output.endpoint == output.uris.GRAPHQL
    error_message = "uris must expose GRAPHQL and REALTIME, and endpoint must equal GRAPHQL."
  }

  assert {
    condition     = output.alarm_arns == {} && output.data_source_role_arns == {} && output.data_source_arns == {} && output.custom_domain == null
    error_message = "Alarms, data sources and the custom domain are off by default."
  }

  assert {
    condition     = length(aws_appsync_api_cache.this) == 0 && length(aws_appsync_domain_name.this) == 0 && length(aws_appsync_resolver.this) == 0
    error_message = "No cache, domain or resolver is created by default."
  }

  assert {
    condition     = jsondecode(local.logging_policy).Statement[0].Action == ["logs:CreateLogStream", "logs:PutLogEvents"] && jsondecode(local.logging_policy).Statement[0].Resource == ["${output.log_group_arn}:*"]
    error_message = "The logging role may only create streams and put events in the API log group."
  }
}

run "caller_tags" {
  command = apply

  variables {
    tags = { CostCentre = "1234", Team = "payments" }
  }

  assert {
    condition     = aws_appsync_graphql_api.this.tags["CostCentre"] == "1234" && aws_appsync_graphql_api.this.tags["Team"] == "payments" && length(aws_appsync_graphql_api.this.tags) == 6
    error_message = "Caller tags must be kept next to the governance tags."
  }
}

run "tag_precedence" {
  command = apply

  variables {
    tags = { Name = "other", ManagedBy = "manual", Application = "x", Environment = "y" }
  }

  assert {
    condition     = aws_appsync_graphql_api.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-orders", ManagedBy = "Terraform" })
    error_message = "Governance tags must win over caller tags."
  }
}

run "environment_label" {
  command = apply

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_appsync_graphql_api.this.visibility == "PRIVATE" && aws_appsync_graphql_api.this.introspection_config == "DISABLED" && aws_appsync_graphql_api.this.log_config[0].field_log_level == "ERROR" && output.alarm_arns == {}
    error_message = "prod must get the same defaults as dev; environment is a label only."
  }
}

run "environment_invalid" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "application_invalid" {
  command = plan

  variables {
    application = "shop app"
  }

  expect_failures = [var.application]
}

run "name_invalid" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "long_name" {
  command = plan

  variables {
    name = "a-very-long-component-name-that-keeps-going-and-going-to-push-the-rendered-name-beyond-the-limit-a-very-long-component-name-that-keeps-going-and-going-to-push-the-rendered-name-beyond"
  }

  expect_failures = [var.name]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for index in range(43) : "Key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_characters" {
  command = plan

  variables {
    tags = { "Bad*Key" = "value" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:Owner" = "value" }
  }

  expect_failures = [var.tags]
}

run "tags_case_variant" {
  command = plan

  variables {
    tags = { name = "value" }
  }

  expect_failures = [var.tags]
}

run "kms_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/shop"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_id_rejected" {
  command = plan

  variables {
    kms_key_arn = "1234abcd-12ab-4cde-8f01-1234567890ab"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_disabled_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:123456789012:key/1234abcd-12ab-4cde-8f01-1234567890ab"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "123456789012"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_aws_managed_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:123456789012:key/1234abcd-12ab-4cde-8f01-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "123456789012"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_wrong_spec" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:123456789012:key/1234abcd-12ab-4cde-8f01-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "123456789012"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_wrong_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:123456789012:key/1234abcd-12ab-4cde-8f01-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "123456789012"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:123456789012:key/1234abcd-12ab-4cde-8f01-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "210987654321"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "alarms_on" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:123456789012:ops"
      thresholds    = { latency = 5000 }
    }
  }

  assert {
    condition     = keys(output.alarm_arns) == ["client_errors", "latency", "server_errors"]
    error_message = "alarms.create = true must create every documented key."
  }

  assert {
    condition     = local.alarms.latency.threshold == 5000 && local.alarms.server_errors.threshold == 1 && local.alarms.latency.dimensions.GraphQLAPIId == output.id
    error_message = "Threshold overrides apply by key and alarms use the API ID dimension."
  }
}

run "alarms_disabled_key" {
  command = apply

  variables {
    alarms = {
      create   = true
      disabled = ["client_errors"]
    }
  }

  assert {
    condition     = keys(output.alarm_arns) == ["latency", "server_errors"]
    error_message = "disabled must skip the named key."
  }
}

run "alarms_unknown_threshold" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { cpu = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["cpu"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_bad_topic" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sqs:us-east-1:123456789012:ops" }
  }

  expect_failures = [var.alarms]
}

run "permissions_boundary_invalid" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::123456789012:role/boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

# ---------------------------------------------------------------------------
# Schema
# ---------------------------------------------------------------------------

run "schema_from_file" {
  command = apply

  variables {
    schema = { file = "tests/fixtures/schema.graphql" }
  }

  assert {
    condition     = strcontains(aws_appsync_graphql_api.this.schema, "getOrder(id: ID!): Order")
    error_message = "schema.file must be read into the API schema."
  }
}

run "schema_both_set" {
  command = plan

  variables {
    schema = { definition = "type Query { ping: String }", file = "tests/fixtures/schema.graphql" }
  }

  expect_failures = [var.schema]
}

run "schema_empty" {
  command = plan

  variables {
    schema = { file = "tests/fixtures/empty.graphql" }
  }

  expect_failures = [var.schema]
}

run "schema_too_large" {
  command = plan

  variables {
    schema = { definition = "type Query { ping: String }${format("%1048577s", "")}" }
  }

  expect_failures = [var.schema]
}

# ---------------------------------------------------------------------------
# Authentication
# ---------------------------------------------------------------------------

run "auth_all_modes" {
  command = apply

  variables {
    authentication = [
      { type = "AMAZON_COGNITO_USER_POOLS", cognito = { user_pool_id = "eu-west-1_AbCdEf123", default_action = "DENY" } },
      { type = "AWS_IAM" },
      { type = "API_KEY" },
      { type = "OPENID_CONNECT", oidc = { issuer = "https://id.example.com", client_id = "web", auth_ttl = 3600000 } },
      { type = "AWS_LAMBDA", lambda = { function_arn = "arn:aws:lambda:us-east-1:123456789012:function:authorizer", result_ttl_in_seconds = 60 } },
      { type = "AMAZON_COGNITO_USER_POOLS", cognito = { user_pool_id = "us-east-1_Second99" } },
    ]
  }

  assert {
    condition     = aws_appsync_graphql_api.this.authentication_type == "AMAZON_COGNITO_USER_POOLS" && aws_appsync_graphql_api.this.user_pool_config[0].default_action == "DENY" && aws_appsync_graphql_api.this.user_pool_config[0].aws_region == "eu-west-1"
    error_message = "The first entry is the default Cognito mode with its Region taken from the pool ID."
  }

  assert {
    condition     = [for provider in aws_appsync_graphql_api.this.additional_authentication_provider : provider.authentication_type] == ["AWS_IAM", "API_KEY", "OPENID_CONNECT", "AWS_LAMBDA", "AMAZON_COGNITO_USER_POOLS"]
    error_message = "Every later entry must become an additional provider, in order."
  }

  assert {
    condition     = aws_appsync_graphql_api.this.additional_authentication_provider[3].lambda_authorizer_config[0].authorizer_result_ttl_in_seconds == 60 && aws_appsync_graphql_api.this.additional_authentication_provider[2].openid_connect_config[0].issuer == "https://id.example.com"
    error_message = "Lambda and OIDC settings must reach the additional providers."
  }
}

run "auth_lambda_default" {
  command = apply

  variables {
    authentication = [{ type = "AWS_LAMBDA", lambda = { function_arn = "arn:aws:lambda:us-east-1:123456789012:function:authorizer:live" } }]
  }

  assert {
    condition     = aws_appsync_graphql_api.this.lambda_authorizer_config[0].authorizer_uri == "arn:aws:lambda:us-east-1:123456789012:function:authorizer:live" && aws_appsync_graphql_api.this.lambda_authorizer_config[0].authorizer_result_ttl_in_seconds == 300
    error_message = "A default Lambda authorizer must use the ARN and the 300-second default TTL."
  }
}

run "auth_empty" {
  command = plan

  variables {
    authentication = []
  }

  expect_failures = [var.authentication]
}

run "auth_type_invalid" {
  command = plan

  variables {
    authentication = [{ type = "NONE" }]
  }

  expect_failures = [var.authentication]
}

run "auth_block_mismatch" {
  command = plan

  variables {
    authentication = [{ type = "AWS_IAM", oidc = { issuer = "https://id.example.com" } }]
  }

  expect_failures = [var.authentication]
}

run "auth_duplicate" {
  command = plan

  variables {
    authentication = [{ type = "AWS_IAM" }, { type = "AWS_IAM" }]
  }

  expect_failures = [var.authentication]
}

run "auth_user_pool_invalid" {
  command = plan

  variables {
    authentication = [{ type = "AMAZON_COGNITO_USER_POOLS", cognito = { user_pool_id = "not-a-pool" } }]
  }

  expect_failures = [var.authentication]
}

run "auth_default_action_on_additional" {
  command = plan

  variables {
    authentication = [
      { type = "AWS_IAM" },
      { type = "AMAZON_COGNITO_USER_POOLS", cognito = { user_pool_id = "us-east-1_AbCdEf123", default_action = "ALLOW" } },
    ]
  }

  expect_failures = [var.authentication]
}

run "auth_lambda_ttl_invalid" {
  command = plan

  variables {
    authentication = [{ type = "AWS_LAMBDA", lambda = { function_arn = "arn:aws:lambda:us-east-1:123456789012:function:authorizer", result_ttl_in_seconds = 3601 } }]
  }

  expect_failures = [var.authentication]
}

run "auth_oidc_http_issuer" {
  command = plan

  variables {
    authentication = [{ type = "OPENID_CONNECT", oidc = { issuer = "http://id.example.com" } }]
  }

  expect_failures = [var.authentication]
}

# ---------------------------------------------------------------------------
# API, logging
# ---------------------------------------------------------------------------

run "api_public_opt_in" {
  command = apply

  variables {
    api     = { visibility = "GLOBAL", introspection_enabled = true, query_depth_limit = 10, resolver_count_limit = 500, xray_enabled = false }
    logging = { field_log_level = "ALL", exclude_verbose_content = false, retention_in_days = 90 }
  }

  assert {
    condition     = aws_appsync_graphql_api.this.visibility == "GLOBAL" && aws_appsync_graphql_api.this.introspection_config == "ENABLED" && aws_appsync_graphql_api.this.query_depth_limit == 10 && aws_appsync_graphql_api.this.resolver_count_limit == 500 && !aws_appsync_graphql_api.this.xray_enabled
    error_message = "api settings must reach the API."
  }

  assert {
    condition     = aws_appsync_graphql_api.this.log_config[0].field_log_level == "ALL" && !aws_appsync_graphql_api.this.log_config[0].exclude_verbose_content
    error_message = "logging settings must reach log_config."
  }
}

run "api_visibility_invalid" {
  command = plan

  variables {
    api = { visibility = "PUBLIC" }
  }

  expect_failures = [var.api]
}

run "api_limits_invalid" {
  command = plan

  variables {
    api = { query_depth_limit = 76 }
  }

  expect_failures = [var.api]
}

run "logging_level_invalid" {
  command = plan

  variables {
    logging = { field_log_level = "WARN" }
  }

  expect_failures = [var.logging]
}

run "logging_retention_invalid" {
  command = plan

  variables {
    logging = { retention_in_days = 2 }
  }

  expect_failures = [var.logging]
}

# ---------------------------------------------------------------------------
# Data sources, roles and policies (B7, B9)
# ---------------------------------------------------------------------------

run "data_sources_all_types" {
  command = apply

  variables {
    permissions_boundary_arn = "arn:aws:iam::123456789012:policy/boundary"
    data_sources = {
      orders_fn = { type = "AWS_LAMBDA", lambda = { function_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders" } }
      orders_table = {
        type = "AMAZON_DYNAMODB"
        dynamodb = {
          table_arn   = "arn:aws:dynamodb:us-east-1:123456789012:table/orders"
          index_names = ["byCustomer"]
          read_only   = true
          delta_sync  = { table_arn = "arn:aws:dynamodb:us-east-1:123456789012:table/orders-delta", delta_sync_table_ttl = 60 }
        }
      }
      search   = { type = "AMAZON_OPENSEARCH_SERVICE", opensearch = { domain_arn = "arn:aws:es:us-east-1:123456789012:domain/orders", endpoint = "https://search-orders.us-east-1.es.amazonaws.com" } }
      payments = { type = "HTTP", http = { endpoint = "https://payments.example.com" } }
      workflow = {
        type = "HTTP"
        http = {
          endpoint    = "https://sync-states.us-east-1.amazonaws.com"
          iam_signing = { signing_region = "us-east-1", signing_service_name = "states", actions = ["states:StartSyncExecution"], resource_arns = ["arn:aws:states:us-east-1:123456789012:stateMachine:orders"] }
        }
      }
      reports = { type = "RELATIONAL_DATABASE", rds = { cluster_arn = "arn:aws:rds:us-east-1:123456789012:cluster:reports", secret_arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:reports-AbCdEf", secret_kms_key_arn = "arn:aws:kms:us-east-1:123456789012:key/1234abcd-12ab-4cde-8f01-1234567890ab", database_name = "reports" } }
      events  = { type = "AMAZON_EVENTBRIDGE", eventbridge = { event_bus_arn = "arn:aws:events:us-east-1:123456789012:event-bus/orders" } }
      local   = { type = "NONE" }
    }
  }

  assert {
    condition     = sort(keys(output.data_source_role_arns)) == tolist(["events", "orders_fn", "orders_table", "reports", "search", "workflow"])
    error_message = "Every data source that calls AWS gets a role; NONE and unsigned HTTP get none."
  }

  assert {
    condition     = aws_appsync_datasource.this["local"].service_role_arn == null && aws_appsync_datasource.this["payments"].service_role_arn == null && aws_appsync_datasource.this["orders_fn"].service_role_arn == output.data_source_role_arns["orders_fn"]
    error_message = "service_role_arn must be the module's role, or null without one."
  }

  assert {
    condition     = aws_appsync_datasource.this["orders_table"].dynamodb_config[0].table_name == "orders" && aws_appsync_datasource.this["orders_table"].dynamodb_config[0].region == "us-east-1" && aws_appsync_datasource.this["orders_table"].dynamodb_config[0].delta_sync_config[0].delta_sync_table_name == "orders-delta"
    error_message = "DynamoDB table name, Region and delta sync table come from the ARNs."
  }

  assert {
    condition     = jsondecode(local.data_source_policies["orders_table"]).Statement[0].Action == ["dynamodb:BatchGetItem", "dynamodb:GetItem", "dynamodb:Query", "dynamodb:Scan"] && jsondecode(local.data_source_policies["orders_table"]).Statement[0].Resource == ["arn:aws:dynamodb:us-east-1:123456789012:table/orders", "arn:aws:dynamodb:us-east-1:123456789012:table/orders/index/byCustomer"]
    error_message = "A read-only DynamoDB data source gets read actions on the table and named indexes only."
  }

  assert {
    condition     = jsondecode(local.data_source_policies["orders_fn"]).Statement[0].Resource == ["arn:aws:lambda:us-east-1:123456789012:function:orders", "arn:aws:lambda:us-east-1:123456789012:function:orders:*"]
    error_message = "An unqualified function ARN covers the function and its versions and aliases."
  }

  assert {
    condition     = length(jsondecode(local.data_source_policies["reports"]).Statement) == 3 && jsondecode(local.data_source_policies["reports"]).Statement[1].Resource == ["arn:aws:secretsmanager:us-east-1:123456789012:secret:reports-AbCdEf"]
    error_message = "The RDS role reads only the named secret and decrypts with the named key."
  }

  assert {
    condition     = aws_appsync_datasource.this["workflow"].http_config[0].authorization_config[0].authorization_type == "AWS_IAM" && aws_appsync_datasource.this["workflow"].http_config[0].authorization_config[0].aws_iam_config[0].signing_service_name == "states"
    error_message = "A signed HTTP data source must use AWS_IAM signing."
  }

  assert {
    condition = alltrue(flatten([
      for policy in values(local.data_source_policies) : [
        for statement in jsondecode(policy).Statement : [
          for action in statement.Action : !strcontains(action, "*")
        ]
      ]
    ]))
    error_message = "No generated action may contain *."
  }

  assert {
    condition = alltrue(flatten([
      for policy in values(local.data_source_policies) : [
        for statement in jsondecode(policy).Statement : [
          for resource in statement.Resource : !strcontains(resource, "*") || endswith(resource, ":function:orders:*") || endswith(resource, ":domain/orders/*")
        ]
      ]
    ]))
    error_message = "Resource wildcards are limited to the README-named cases (Lambda versions, OpenSearch paths)."
  }
}

run "data_source_key_invalid" {
  command = plan

  variables {
    data_sources = { "orders-table" = { type = "NONE" } }
  }

  expect_failures = [var.data_sources]
}

run "data_source_type_invalid" {
  command = plan

  variables {
    data_sources = { legacy = { type = "AMAZON_ELASTICSEARCH" } }
  }

  expect_failures = [var.data_sources]
}

run "data_source_block_mismatch" {
  command = plan

  variables {
    data_sources = { fn = { type = "AWS_LAMBDA" } }
  }

  expect_failures = [var.data_sources]
}

run "data_source_lambda_arn_invalid" {
  command = plan

  variables {
    data_sources = { fn = { type = "AWS_LAMBDA", lambda = { function_arn = "arn:aws:sqs:us-east-1:123456789012:queue" } } }
  }

  expect_failures = [var.data_sources]
}

run "data_source_dynamodb_arn_invalid" {
  command = plan

  variables {
    data_sources = { table = { type = "AMAZON_DYNAMODB", dynamodb = { table_arn = "orders" } } }
  }

  expect_failures = [var.data_sources]
}

run "data_source_opensearch_invalid" {
  command = plan

  variables {
    data_sources = { search = { type = "AMAZON_OPENSEARCH_SERVICE", opensearch = { domain_arn = "arn:aws:es:us-east-1:123456789012:domain/orders", endpoint = "http://search-orders.us-east-1.es.amazonaws.com" } } }
  }

  expect_failures = [var.data_sources]
}

run "data_source_http_wildcard" {
  command = plan

  variables {
    data_sources = { workflow = { type = "HTTP", http = { endpoint = "https://sync-states.us-east-1.amazonaws.com", iam_signing = { signing_region = "us-east-1", signing_service_name = "states", actions = ["states:*"], resource_arns = ["arn:aws:states:us-east-1:123456789012:stateMachine:orders"] } } } }
  }

  expect_failures = [var.data_sources]
}

run "data_source_rds_invalid" {
  command = plan

  variables {
    data_sources = { reports = { type = "RELATIONAL_DATABASE", rds = { cluster_arn = "arn:aws:rds:us-east-1:123456789012:db:reports", secret_arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:reports-AbCdEf" } } }
  }

  expect_failures = [var.data_sources]
}

run "data_source_eventbridge_invalid" {
  command = plan

  variables {
    data_sources = { events = { type = "AMAZON_EVENTBRIDGE", eventbridge = { event_bus_arn = "arn:aws:events:us-east-1:123456789012:rule/orders" } } }
  }

  expect_failures = [var.data_sources]
}

# ---------------------------------------------------------------------------
# Functions and resolvers
# ---------------------------------------------------------------------------

run "resolvers_unit_and_pipeline" {
  command = apply

  variables {
    cache = { create = true }
    data_sources = {
      orders_fn    = { type = "AWS_LAMBDA", lambda = { function_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders" } }
      orders_table = { type = "AMAZON_DYNAMODB", dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:123456789012:table/orders" } }
    }
    functions = {
      loadOrder = { data_source = "orders_table", code = "export function request(ctx) { return {}; } export function response(ctx) { return ctx.result; }" }
      audit     = { data_source = "orders_fn" }
    }
    resolvers = {
      "Query.getOrder" = {
        data_source       = "orders_table"
        request_template  = "{\"version\":\"2018-05-29\",\"operation\":\"GetItem\",\"key\":{\"id\":$util.dynamodb.toDynamoDBJson($ctx.args.id)}}"
        response_template = "$util.toJson($ctx.result)"
        caching           = { ttl = 60, keys = ["$context.arguments.id"] }
      }
      "Query.listOrders" = { data_source = "orders_fn" }
      "Mutation.placeOrder" = {
        kind      = "PIPELINE"
        functions = ["loadOrder", "audit"]
        code      = "export function request(ctx) { return {}; } export function response(ctx) { return ctx.prev.result; }"
      }
    }
  }

  assert {
    condition     = aws_appsync_resolver.this["Query.getOrder"].type == "Query" && aws_appsync_resolver.this["Query.getOrder"].field == "getOrder" && aws_appsync_resolver.this["Query.getOrder"].data_source == "orders_table" && aws_appsync_resolver.this["Query.getOrder"].caching_config[0].ttl == 60
    error_message = "A UNIT resolver maps <Type>.<field> to its data source with templates and caching."
  }

  assert {
    condition     = aws_appsync_resolver.this["Mutation.placeOrder"].kind == "PIPELINE" && aws_appsync_resolver.this["Mutation.placeOrder"].pipeline_config[0].functions == tolist(["mockfunctionid", "mockfunctionid"]) && aws_appsync_resolver.this["Mutation.placeOrder"].runtime[0].name == "APPSYNC_JS"
    error_message = "A PIPELINE resolver lists its function IDs in order and uses APPSYNC_JS for code."
  }

  assert {
    condition     = aws_appsync_function.this["loadOrder"].runtime[0].runtime_version == "1.0.0" && aws_appsync_function.this["audit"].function_version == "2018-05-29" && length(aws_appsync_function.this["audit"].runtime) == 0
    error_message = "JS functions use APPSYNC_JS 1.0.0; VTL or direct Lambda functions use 2018-05-29."
  }

  assert {
    condition     = aws_appsync_api_cache.this["this"].type == "SMALL" && aws_appsync_api_cache.this["this"].api_caching_behavior == "PER_RESOLVER_CACHING" && aws_appsync_api_cache.this["this"].ttl == 300 && aws_appsync_api_cache.this["this"].at_rest_encryption_enabled && aws_appsync_api_cache.this["this"].transit_encryption_enabled
    error_message = "The cache uses its defaults with encryption at rest and in transit."
  }
}

run "function_key_invalid" {
  command = plan

  variables {
    data_sources = { local = { type = "NONE" } }
    functions    = { "load-order" = { data_source = "local", code = "export function request(ctx) {}" } }
  }

  expect_failures = [var.functions]
}

run "function_unknown_data_source" {
  command = plan

  variables {
    functions = { loadOrder = { data_source = "missing", code = "export function request(ctx) {}" } }
  }

  expect_failures = [var.functions]
}

run "function_code_and_template" {
  command = plan

  variables {
    data_sources = { local = { type = "NONE" } }
    functions    = { loadOrder = { data_source = "local", code = "export function request(ctx) {}", request_template = "{}" } }
  }

  expect_failures = [var.functions]
}

run "function_batch_size_invalid" {
  command = plan

  variables {
    data_sources = { fn = { type = "AWS_LAMBDA", lambda = { function_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders" } } }
    functions    = { loadOrder = { data_source = "fn", max_batch_size = 2001 } }
  }

  expect_failures = [var.functions]
}

run "resolver_key_invalid" {
  command = plan

  variables {
    data_sources = { fn = { type = "AWS_LAMBDA", lambda = { function_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders" } } }
    resolvers    = { getOrder = { data_source = "fn" } }
  }

  expect_failures = [var.resolvers]
}

run "resolver_kind_invalid" {
  command = plan

  variables {
    data_sources = { fn = { type = "AWS_LAMBDA", lambda = { function_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders" } } }
    resolvers    = { "Query.getOrder" = { kind = "BATCH", data_source = "fn" } }
  }

  expect_failures = [var.resolvers]
}

run "resolver_unknown_data_source" {
  command = plan

  variables {
    resolvers = { "Query.getOrder" = { data_source = "missing", code = "export function request(ctx) {}" } }
  }

  expect_failures = [var.resolvers]
}

run "resolver_missing_templates" {
  command = plan

  variables {
    data_sources = { table = { type = "AMAZON_DYNAMODB", dynamodb = { table_arn = "arn:aws:dynamodb:us-east-1:123456789012:table/orders" } } }
    resolvers    = { "Query.getOrder" = { data_source = "table" } }
  }

  expect_failures = [var.resolvers]
}

run "resolver_code_too_large" {
  command = plan

  variables {
    data_sources = { local = { type = "NONE" } }
    resolvers    = { "Query.getOrder" = { data_source = "local", code = "//${format("%40000s", "")}" } }
  }

  expect_failures = [var.resolvers]
}

run "resolver_caching_without_cache" {
  command = plan

  variables {
    data_sources = { fn = { type = "AWS_LAMBDA", lambda = { function_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders" } } }
    resolvers    = { "Query.getOrder" = { data_source = "fn", caching = { ttl = 60 } } }
  }

  expect_failures = [var.resolvers]
}

# ---------------------------------------------------------------------------
# Cache and custom domain
# ---------------------------------------------------------------------------

run "cache_type_invalid" {
  command = plan

  variables {
    cache = { create = true, type = "R4_LARGE" }
  }

  expect_failures = [var.cache]
}

run "cache_behavior_invalid" {
  command = plan

  variables {
    cache = { create = true, caching_behavior = "NONE" }
  }

  expect_failures = [var.cache]
}

run "cache_ttl_invalid" {
  command = plan

  variables {
    cache = { create = true, ttl = 0 }
  }

  expect_failures = [var.cache]
}

run "custom_domain_on" {
  command = apply

  variables {
    custom_domain = {
      create          = true
      domain_name     = "api.example.com"
      certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/12345678-1234-1234-1234-123456789012"
    }
  }

  assert {
    condition     = aws_appsync_domain_name.this["this"].domain_name == "api.example.com" && aws_appsync_domain_name_api_association.this["this"].api_id == output.id && output.custom_domain.domain_name == "api.example.com"
    error_message = "The custom domain must be created and associated with the API."
  }
}

run "custom_domain_missing_fields" {
  command = plan

  variables {
    custom_domain = { create = true, domain_name = "api.example.com" }
  }

  expect_failures = [var.custom_domain]
}

run "custom_domain_name_invalid" {
  command = plan

  variables {
    custom_domain = { create = true, domain_name = "not a domain", certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/12345678-1234-1234-1234-123456789012" }
  }

  expect_failures = [var.custom_domain]
}

run "custom_domain_certificate_region" {
  command = plan

  variables {
    custom_domain = { create = true, domain_name = "api.example.com", certificate_arn = "arn:aws:acm:eu-west-1:123456789012:certificate/12345678-1234-1234-1234-123456789012" }
  }

  expect_failures = [var.custom_domain]
}
