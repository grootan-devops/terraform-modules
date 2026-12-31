resource "aws_apigatewayv2_api" "this" {
  name                         = local.rendered_name
  description                  = var.description
  protocol_type                = var.protocol
  route_selection_expression   = local.route_selection_expression
  ip_address_type              = var.ip_address_type
  disable_execute_api_endpoint = local.default_endpoint_disabled
  tags                         = local.tags

  dynamic "cors_configuration" {
    for_each = var.cors == null ? [] : [var.cors]

    content {
      allow_origins     = cors_configuration.value.allow_origins
      allow_methods     = cors_configuration.value.allow_methods
      allow_headers     = cors_configuration.value.allow_headers
      expose_headers    = cors_configuration.value.expose_headers
      allow_credentials = cors_configuration.value.allow_credentials
      max_age           = cors_configuration.value.max_age_seconds
    }
  }

  depends_on = [data.aws_kms_key.this]
}

#trivy:ignore:AWS-0001
resource "aws_apigatewayv2_stage" "this" {
  api_id      = aws_apigatewayv2_api.this.id
  name        = local.stage_name
  description = var.description
  auto_deploy = true
  tags        = local.tags

  default_route_settings {
    throttling_rate_limit    = local.throttling.rate
    throttling_burst_limit   = local.throttling.burst
    detailed_metrics_enabled = var.detailed_metrics
    logging_level            = local.execution_log_level
    data_trace_enabled       = local.execution_log_messages
  }

  dynamic "route_settings" {
    for_each = { for key, route in var.routes : key => route.throttling if route.throttling != null }

    content {
      route_key                = route_settings.key
      throttling_rate_limit    = route_settings.value.rate
      throttling_burst_limit   = route_settings.value.burst
      detailed_metrics_enabled = var.detailed_metrics
      logging_level            = local.execution_log_level
      data_trace_enabled       = local.execution_log_messages
    }
  }

  dynamic "access_log_settings" {
    for_each = module.access_log_group

    content {
      destination_arn = access_log_settings.value.arn
      format          = coalesce(var.access_logs.format, local.access_log_format)
    }
  }

  depends_on = [
    aws_apigatewayv2_route.this,
    aws_apigatewayv2_integration_response.this,
    aws_apigatewayv2_route_response.this,
    module.execution_log_group,
  ]
}
