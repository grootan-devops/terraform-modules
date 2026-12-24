resource "aws_apigatewayv2_route_response" "this" {
  for_each = { for key, route in var.routes : key => route if route.reply }

  api_id             = aws_apigatewayv2_api.this.id
  route_id           = aws_apigatewayv2_route.this[each.key].id
  route_response_key = "$default"
}

resource "aws_apigatewayv2_integration_response" "this" {
  for_each = { for key, route in var.routes : key => route if !local.is_http && (route.mock || route.aws_service != null) }

  api_id                        = aws_apigatewayv2_api.this.id
  integration_id                = aws_apigatewayv2_integration.this[each.key].id
  integration_response_key      = "$default"
  response_templates            = each.value.response_template == null ? null : { "$default" = each.value.response_template }
  template_selection_expression = each.value.response_template == null ? null : "\\$default"
}

resource "aws_apigatewayv2_model" "this" {
  for_each = { for key, route in var.routes : key => route if route.message_schema != null }

  api_id       = aws_apigatewayv2_api.this.id
  name         = "message${substr(md5(each.key), 0, 12)}"
  content_type = "application/json"
  schema       = each.value.message_schema
}
