resource "aws_lambda_permission" "invoker" {
  for_each = var.invokers

  statement_id   = each.key
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.this.function_name
  qualifier      = one(aws_lambda_alias.this[*].name)
  principal      = each.value.principal
  source_arn     = each.value.source_arn
  source_account = each.value.source_account
}

# A function URL needs both lambda:InvokeFunctionUrl and lambda:InvokeFunction (through the URL)
# for each principal.
resource "aws_lambda_permission" "function_url" {
  for_each = local.function_url_permissions

  statement_id             = each.value.statement_id
  action                   = each.value.action
  function_name            = aws_lambda_function.this.function_name
  qualifier                = one(aws_lambda_alias.this[*].name)
  principal                = each.value.principal
  function_url_auth_type   = each.value.function_url_auth_type
  invoked_via_function_url = each.value.invoked_via_function_url

  depends_on = [aws_lambda_function_url.this]
}
