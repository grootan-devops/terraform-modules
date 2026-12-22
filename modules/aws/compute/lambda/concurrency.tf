resource "aws_lambda_provisioned_concurrency_config" "this" {
  count = var.provisioned_concurrency.executions == null ? 0 : 1

  function_name                     = aws_lambda_function.this.function_name
  qualifier                         = one(aws_lambda_alias.this[*].name)
  provisioned_concurrent_executions = var.provisioned_concurrency.executions
}
