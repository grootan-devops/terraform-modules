resource "aws_apigatewayv2_deployment" "this" {
  count = local.manual_deployment ? 1 : 0

  api_id      = aws_apigatewayv2_api.this.id
  description = var.deployment.description
  triggers    = merge(var.deployment.triggers, { module_configuration = local.deployment_hash })

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [
    aws_apigatewayv2_authorizer.this,
    aws_apigatewayv2_integration.this,
    aws_apigatewayv2_integration_response.this,
    aws_apigatewayv2_model.this,
    aws_apigatewayv2_route.this,
    aws_apigatewayv2_route_response.this,
  ]
}
