resource "aws_appsync_graphql_api" "this" {
  name                 = local.rendered_name
  api_type             = "GRAPHQL"
  authentication_type  = local.default_auth.type
  schema               = local.schema
  visibility           = var.api.visibility
  introspection_config = var.api.introspection_enabled ? "ENABLED" : "DISABLED"
  query_depth_limit    = var.api.query_depth_limit
  resolver_count_limit = var.api.resolver_count_limit
  xray_enabled         = var.api.xray_enabled
  tags                 = local.tags

  log_config {
    cloudwatch_logs_role_arn = module.logging_role.arn
    field_log_level          = var.logging.field_log_level
    exclude_verbose_content  = var.logging.exclude_verbose_content
  }

  dynamic "user_pool_config" {
    for_each = local.default_auth.cognito == null ? [] : [local.default_auth.cognito]

    content {
      user_pool_id        = user_pool_config.value.user_pool_id
      aws_region          = split("_", user_pool_config.value.user_pool_id)[0]
      app_id_client_regex = user_pool_config.value.app_id_client_regex
      default_action      = coalesce(user_pool_config.value.default_action, "ALLOW")
    }
  }

  dynamic "openid_connect_config" {
    for_each = local.default_auth.oidc == null ? [] : [local.default_auth.oidc]

    content {
      issuer    = openid_connect_config.value.issuer
      client_id = openid_connect_config.value.client_id
      auth_ttl  = openid_connect_config.value.auth_ttl
      iat_ttl   = openid_connect_config.value.iat_ttl
    }
  }

  dynamic "lambda_authorizer_config" {
    for_each = local.default_auth.lambda == null ? [] : [local.default_auth.lambda]

    content {
      authorizer_uri                   = lambda_authorizer_config.value.function_arn
      authorizer_result_ttl_in_seconds = lambda_authorizer_config.value.result_ttl_in_seconds
      identity_validation_expression   = lambda_authorizer_config.value.identity_validation_expression
    }
  }

  dynamic "additional_authentication_provider" {
    for_each = local.additional_auth

    content {
      authentication_type = additional_authentication_provider.value.type

      dynamic "user_pool_config" {
        for_each = additional_authentication_provider.value.cognito == null ? [] : [additional_authentication_provider.value.cognito]

        content {
          user_pool_id        = user_pool_config.value.user_pool_id
          aws_region          = split("_", user_pool_config.value.user_pool_id)[0]
          app_id_client_regex = user_pool_config.value.app_id_client_regex
        }
      }

      dynamic "openid_connect_config" {
        for_each = additional_authentication_provider.value.oidc == null ? [] : [additional_authentication_provider.value.oidc]

        content {
          issuer    = openid_connect_config.value.issuer
          client_id = openid_connect_config.value.client_id
          auth_ttl  = openid_connect_config.value.auth_ttl
          iat_ttl   = openid_connect_config.value.iat_ttl
        }
      }

      dynamic "lambda_authorizer_config" {
        for_each = additional_authentication_provider.value.lambda == null ? [] : [additional_authentication_provider.value.lambda]

        content {
          authorizer_uri                   = lambda_authorizer_config.value.function_arn
          authorizer_result_ttl_in_seconds = lambda_authorizer_config.value.result_ttl_in_seconds
          identity_validation_expression   = lambda_authorizer_config.value.identity_validation_expression
        }
      }
    }
  }
}
