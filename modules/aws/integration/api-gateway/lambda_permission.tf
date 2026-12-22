# Lambda integrations: any stage, route and method of this API may invoke the function.
resource "aws_lambda_permission" "integration" {
  # Keyed by which integrations set lambda, never by the invoke ARN, so an ARN unknown at plan still plans.
  for_each = { for key, integration in var.integrations : key => local.lambda_functions["integration-${key}"] if integration.lambda != null }

  statement_id  = "AllowApiGateway-${aws_apigatewayv2_api.this.id}-integration-${each.key}"
  action        = "lambda:InvokeFunction"
  principal     = "apigateway.amazonaws.com"
  function_name = join(":", slice(split(":", each.value), 0, 7))
  qualifier     = length(split(":", each.value)) > 7 ? split(":", each.value)[7] : null
  source_arn    = "${aws_apigatewayv2_api.this.execution_arn}/*"
}

# Lambda authorizers: only this authorizer may invoke the function. Without it clients get 500.
resource "aws_lambda_permission" "authorizer" {
  for_each = { for key, authorizer in var.authorizers : key => local.lambda_functions["authorizer-${key}"] if authorizer.lambda != null }

  statement_id  = "AllowApiGateway-${aws_apigatewayv2_api.this.id}-authorizer-${each.key}"
  action        = "lambda:InvokeFunction"
  principal     = "apigateway.amazonaws.com"
  function_name = join(":", slice(split(":", each.value), 0, 7))
  qualifier     = length(split(":", each.value)) > 7 ? split(":", each.value)[7] : null
  source_arn    = "${aws_apigatewayv2_api.this.execution_arn}/authorizers/${aws_apigatewayv2_authorizer.this[each.key].id}"
}
