resource "aws_apigatewayv2_stage" "this" {
  for_each = local.stages

  api_id      = aws_apigatewayv2_api.this.id
  name        = each.value.name
  description = each.value.description
  auto_deploy = each.value.auto_deploy
  # Only manual stages carry a deployment ID; auto-deploy stages would drift if one were set.
  deployment_id         = each.value.auto_deploy ? null : aws_apigatewayv2_deployment.this[0].id
  stage_variables       = length(each.value.variables) > 0 ? each.value.variables : null
  client_certificate_id = try(each.value.websocket.client_certificate_id, null)

  default_route_settings {
    detailed_metrics_enabled = each.value.detailed_metrics_enabled
    throttling_rate_limit    = each.value.throttling.rate_limit
    throttling_burst_limit   = each.value.throttling.burst_limit
    logging_level            = try(each.value.websocket.logging_level, null)
    data_trace_enabled       = try(each.value.websocket.data_trace_enabled, null)
  }

  dynamic "route_settings" {
    for_each = each.value.route_settings

    content {
      route_key                = route_settings.value.route_key
      detailed_metrics_enabled = route_settings.value.detailed_metrics_enabled
      throttling_rate_limit    = route_settings.value.throttling_rate_limit
      throttling_burst_limit   = route_settings.value.throttling_burst_limit
      logging_level            = route_settings.value.logging_level
      data_trace_enabled       = route_settings.value.data_trace_enabled
    }
  }

  dynamic "access_log_settings" {
    for_each = var.logging.enabled ? [module.access_log_group[0].arn] : []

    content {
      destination_arn = access_log_settings.value
      format          = local.access_log_format
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  # route_settings name route keys that must exist first.
  depends_on = [aws_apigatewayv2_route.this]
}
