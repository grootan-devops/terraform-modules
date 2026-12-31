resource "aws_appsync_api" "this" {
  name = local.rendered_name
  tags = local.tags

  event_config {
    dynamic "auth_provider" {
      for_each = local.authentication

      content {
        auth_type = auth_provider.value.type

        dynamic "cognito_config" {
          for_each = auth_provider.value.type == "AMAZON_COGNITO_USER_POOLS" ? [auth_provider.value] : []

          content {
            user_pool_id        = cognito_config.value.user_pool_id
            aws_region          = split("_", cognito_config.value.user_pool_id)[0]
            app_id_client_regex = cognito_config.value.client_pattern
          }
        }

        dynamic "openid_connect_config" {
          for_each = auth_provider.value.type == "OPENID_CONNECT" ? [auth_provider.value] : []

          content {
            issuer    = openid_connect_config.value.issuer
            client_id = openid_connect_config.value.client_pattern
            auth_ttl  = openid_connect_config.value.auth_ttl_ms
            iat_ttl   = openid_connect_config.value.iat_ttl_ms
          }
        }

        dynamic "lambda_authorizer_config" {
          for_each = auth_provider.value.type == "AWS_LAMBDA" ? [auth_provider.value] : []

          content {
            authorizer_uri                   = lambda_authorizer_config.value.function_arn
            authorizer_result_ttl_in_seconds = lambda_authorizer_config.value.cache_seconds
            identity_validation_expression   = lambda_authorizer_config.value.token_pattern
          }
        }
      }
    }

    dynamic "connection_auth_mode" {
      for_each = local.connect_types

      content {
        auth_type = connection_auth_mode.value
      }
    }

    dynamic "default_publish_auth_mode" {
      for_each = local.publish_types

      content {
        auth_type = default_publish_auth_mode.value
      }
    }

    dynamic "default_subscribe_auth_mode" {
      for_each = local.subscribe_types

      content {
        auth_type = default_subscribe_auth_mode.value
      }
    }

    dynamic "log_config" {
      for_each = var.api_logs.create ? [var.api_logs.level] : []

      content {
        cloudwatch_logs_role_arn = local.log_role_arn
        log_level                = log_config.value
      }
    }
  }
}

resource "aws_appsync_channel_namespace" "this" {
  for_each = var.channels

  api_id        = aws_appsync_api.this.api_id
  name          = each.key
  code_handlers = each.value.code
  tags          = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "publish_auth_mode" {
    for_each = each.value.publish_with == null ? [] : each.value.publish_with

    content {
      auth_type = local.auth_types[publish_auth_mode.value]
    }
  }

  dynamic "subscribe_auth_mode" {
    for_each = each.value.subscribe_with == null ? [] : each.value.subscribe_with

    content {
      auth_type = local.auth_types[subscribe_auth_mode.value]
    }
  }

  dynamic "handler_configs" {
    for_each = each.value.on_publish == null && each.value.on_subscribe == null ? [] : [each.value]

    content {
      dynamic "on_publish" {
        for_each = handler_configs.value.on_publish == null ? [] : [handler_configs.value.on_publish]

        content {
          behavior = on_publish.value.direct ? "DIRECT" : "CODE"

          integration {
            data_source_name = aws_appsync_datasource.this[on_publish.value.data_source].name

            dynamic "lambda_config" {
              for_each = on_publish.value.direct ? [on_publish.value.wait] : []

              content {
                invoke_type = lambda_config.value ? "REQUEST_RESPONSE" : "EVENT"
              }
            }
          }
        }
      }

      dynamic "on_subscribe" {
        for_each = handler_configs.value.on_subscribe == null ? [] : [handler_configs.value.on_subscribe]

        content {
          behavior = on_subscribe.value.direct ? "DIRECT" : "CODE"

          integration {
            data_source_name = aws_appsync_datasource.this[on_subscribe.value.data_source].name

            dynamic "lambda_config" {
              for_each = on_subscribe.value.direct ? [on_subscribe.value.wait] : []

              content {
                invoke_type = lambda_config.value ? "REQUEST_RESPONSE" : "EVENT"
              }
            }
          }
        }
      }
    }
  }
}
