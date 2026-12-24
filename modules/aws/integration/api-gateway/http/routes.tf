resource "aws_apigatewayv2_integration" "this" {
  for_each = var.routes

  api_id                        = aws_apigatewayv2_api.this.id
  description                   = each.key
  integration_type              = local.integrations[each.key].type
  integration_subtype           = local.integrations[each.key].subtype
  integration_uri               = local.integrations[each.key].uri
  integration_method            = local.integrations[each.key].method
  credentials_arn               = each.value.aws_service == null ? null : local.service_role_arn
  connection_type               = each.value.private == null ? "INTERNET" : "VPC_LINK"
  connection_id                 = each.value.private == null ? null : local.vpc_link_ids[each.value.private.vpc_link]
  payload_format_version        = local.is_http && each.value.lambda != null ? "2.0" : "1.0"
  timeout_milliseconds          = floor(coalesce(each.value.timeout_seconds, local.max_timeout_seconds) * 1000 + 0.5)
  request_parameters            = local.integrations[each.key].request_parameters
  request_templates             = local.integrations[each.key].template == null ? null : { "$default" = local.integrations[each.key].template }
  template_selection_expression = local.integrations[each.key].template == null ? null : "\\$default"

  dynamic "response_parameters" {
    for_each = each.value.response_parameters

    content {
      status_code = response_parameters.key
      mappings    = response_parameters.value
    }
  }

  dynamic "tls_config" {
    for_each = each.value.private == null ? [] : each.value.private.plain_http ? [] : [each.value.private.tls_server_name]

    content {
      server_name_to_verify = tls_config.value
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_apigatewayv2_route" "this" {
  for_each = var.routes

  api_id                              = aws_apigatewayv2_api.this.id
  route_key                           = each.key
  target                              = "integrations/${aws_apigatewayv2_integration.this[each.key].id}"
  authorization_type                  = local.authorization_types[each.key]
  authorizer_id                       = contains(["CUSTOM", "JWT"], local.authorization_types[each.key]) ? aws_apigatewayv2_authorizer.this[each.value.authorizer].id : null
  authorization_scopes                = each.value.scopes
  model_selection_expression          = each.value.message_schema == null ? null : "\\$default"
  request_models                      = each.value.message_schema == null ? null : { "$default" = aws_apigatewayv2_model.this[each.key].name }
  route_response_selection_expression = each.value.reply ? "$default" : null
}

resource "aws_apigatewayv2_authorizer" "this" {
  for_each = var.authorizers

  api_id                            = aws_apigatewayv2_api.this.id
  name                              = each.key
  authorizer_type                   = each.value.jwt == null ? "REQUEST" : "JWT"
  authorizer_uri                    = each.value.lambda == null ? null : local.authorizer_uris[each.key]
  authorizer_payload_format_version = local.is_http && each.value.lambda != null ? "2.0" : null
  authorizer_result_ttl_in_seconds  = local.is_http && each.value.lambda != null ? coalesce(each.value.lambda.cache_seconds, 0) : null
  enable_simple_responses           = local.is_http && each.value.lambda != null ? coalesce(each.value.lambda.simple_response, true) : null
  identity_sources                  = local.identity_sources[each.key]

  dynamic "jwt_configuration" {
    for_each = each.value.jwt == null ? [] : [each.value.jwt]

    content {
      issuer   = jwt_configuration.value.issuer
      audience = jwt_configuration.value.audiences
    }
  }
}

resource "aws_lambda_permission" "this" {
  for_each = local.lambda_permissions

  region        = split(":", each.value.function_arn)[3]
  statement_id  = "ApiGateway-${aws_apigatewayv2_api.this.id}-${substr(md5(each.key), 0, 12)}"
  action        = "lambda:InvokeFunction"
  principal     = "apigateway.amazonaws.com"
  function_name = join(":", slice(split(":", each.value.function_arn), 0, 7))
  qualifier     = try(split(":", each.value.function_arn)[7], null)
  source_arn    = each.value.source_arn
}
