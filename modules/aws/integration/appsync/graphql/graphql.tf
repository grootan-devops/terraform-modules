resource "aws_appsync_graphql_api" "this" {
  name                          = local.rendered_name
  api_type                      = var.merged_api == null ? "GRAPHQL" : "MERGED"
  schema                        = var.schema
  merged_api_execution_role_arn = local.merge_role_arn
  authentication_type           = local.authentication[0].type
  visibility                    = var.public_access ? "GLOBAL" : "PRIVATE"
  introspection_config          = var.introspection ? "ENABLED" : "DISABLED"
  query_depth_limit             = var.query_depth_limit
  resolver_count_limit          = var.resolver_count_limit
  xray_enabled                  = var.xray_tracing
  tags                          = local.tags

  dynamic "user_pool_config" {
    for_each = local.authentication[0].type == "AMAZON_COGNITO_USER_POOLS" ? [local.authentication[0]] : []

    content {
      user_pool_id        = user_pool_config.value.user_pool_id
      aws_region          = split("_", user_pool_config.value.user_pool_id)[0]
      app_id_client_regex = user_pool_config.value.client_pattern
      default_action      = user_pool_config.value.allow_by_default ? "ALLOW" : "DENY"
    }
  }

  dynamic "openid_connect_config" {
    for_each = local.authentication[0].type == "OPENID_CONNECT" ? [local.authentication[0]] : []

    content {
      issuer    = openid_connect_config.value.issuer
      client_id = openid_connect_config.value.client_pattern
      auth_ttl  = openid_connect_config.value.auth_ttl_ms
      iat_ttl   = openid_connect_config.value.iat_ttl_ms
    }
  }

  dynamic "lambda_authorizer_config" {
    for_each = local.authentication[0].type == "AWS_LAMBDA" ? [local.authentication[0]] : []

    content {
      authorizer_uri                   = lambda_authorizer_config.value.function_arn
      authorizer_result_ttl_in_seconds = lambda_authorizer_config.value.cache_seconds
      identity_validation_expression   = lambda_authorizer_config.value.token_pattern
    }
  }

  dynamic "additional_authentication_provider" {
    for_each = slice(local.authentication, 1, length(local.authentication))
    iterator = provider

    content {
      authentication_type = provider.value.type

      dynamic "user_pool_config" {
        for_each = provider.value.type == "AMAZON_COGNITO_USER_POOLS" ? [provider.value] : []

        content {
          user_pool_id        = user_pool_config.value.user_pool_id
          aws_region          = split("_", user_pool_config.value.user_pool_id)[0]
          app_id_client_regex = user_pool_config.value.client_pattern
        }
      }

      dynamic "openid_connect_config" {
        for_each = provider.value.type == "OPENID_CONNECT" ? [provider.value] : []

        content {
          issuer    = openid_connect_config.value.issuer
          client_id = openid_connect_config.value.client_pattern
          auth_ttl  = openid_connect_config.value.auth_ttl_ms
          iat_ttl   = openid_connect_config.value.iat_ttl_ms
        }
      }

      dynamic "lambda_authorizer_config" {
        for_each = provider.value.type == "AWS_LAMBDA" ? [provider.value] : []

        content {
          authorizer_uri                   = lambda_authorizer_config.value.function_arn
          authorizer_result_ttl_in_seconds = lambda_authorizer_config.value.cache_seconds
          identity_validation_expression   = lambda_authorizer_config.value.token_pattern
        }
      }
    }
  }

  dynamic "enhanced_metrics_config" {
    for_each = length(var.enhanced_metrics) == 0 ? [] : [var.enhanced_metrics]

    content {
      operation_level_metrics_config     = contains(enhanced_metrics_config.value, "operations") ? "ENABLED" : "DISABLED"
      resolver_level_metrics_behavior    = contains(enhanced_metrics_config.value, "resolvers") ? "FULL_REQUEST_RESOLVER_METRICS" : "PER_RESOLVER_METRICS"
      data_source_level_metrics_behavior = contains(enhanced_metrics_config.value, "data_sources") ? "FULL_REQUEST_DATA_SOURCE_METRICS" : "PER_DATA_SOURCE_METRICS"
    }
  }

  dynamic "log_config" {
    for_each = var.api_logs.create ? [var.api_logs] : []

    content {
      cloudwatch_logs_role_arn = local.log_role_arn
      field_log_level          = log_config.value.level
      exclude_verbose_content  = !log_config.value.full_messages
    }
  }
}
