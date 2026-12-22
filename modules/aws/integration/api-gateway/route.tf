resource "aws_apigatewayv2_route" "this" {
  for_each = var.routes

  api_id               = aws_apigatewayv2_api.this.id
  route_key            = each.value.route_key
  target               = "integrations/${aws_apigatewayv2_integration.this[each.value.integration].id}"
  operation_name       = each.value.operation_name
  authorization_type   = each.value.authorization.type
  authorizer_id        = each.value.authorization.authorizer == null ? null : aws_apigatewayv2_authorizer.this[each.value.authorization.authorizer].id
  authorization_scopes = length(each.value.authorization.scopes) > 0 ? each.value.authorization.scopes : null

  model_selection_expression          = try(each.value.websocket.model_selection_expression, null)
  route_response_selection_expression = try(each.value.websocket.route_response_selection_expression, null)
  request_models = try(length(each.value.websocket.request_models) > 0, false) ? {
    for content_type, model in each.value.websocket.request_models : content_type => aws_apigatewayv2_model.this[model].name
  } : null

  dynamic "request_parameter" {
    for_each = try(each.value.websocket.request_parameters, {})

    content {
      request_parameter_key = request_parameter.key
      required              = request_parameter.value
    }
  }
}
