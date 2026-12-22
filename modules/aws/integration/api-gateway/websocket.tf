resource "aws_apigatewayv2_model" "this" {
  for_each = var.websocket_models

  api_id       = aws_apigatewayv2_api.this.id
  name         = each.key
  content_type = each.value.content_type
  schema       = each.value.schema
  description  = each.value.description
}

resource "aws_apigatewayv2_route_response" "this" {
  for_each = local.route_responses

  api_id                     = aws_apigatewayv2_api.this.id
  route_id                   = aws_apigatewayv2_route.this[each.value.route].id
  route_response_key         = each.value.route_response_key
  model_selection_expression = each.value.model_selection_expression
  response_models = length(each.value.response_models) > 0 ? {
    for content_type, model in each.value.response_models : content_type => aws_apigatewayv2_model.this[model].name
  } : null
}

resource "aws_apigatewayv2_integration_response" "this" {
  for_each = local.integration_responses

  api_id                        = aws_apigatewayv2_api.this.id
  integration_id                = aws_apigatewayv2_integration.this[each.value.integration].id
  integration_response_key      = each.value.integration_response_key
  content_handling_strategy     = each.value.content_handling_strategy
  response_templates            = length(each.value.response_templates) > 0 ? each.value.response_templates : null
  template_selection_expression = each.value.template_selection_expression
}
