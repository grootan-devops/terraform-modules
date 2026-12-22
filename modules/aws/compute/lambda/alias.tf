resource "aws_lambda_alias" "this" {
  count = var.alias.create ? 1 : 0

  name             = var.alias.name
  description      = var.alias.description
  function_name    = aws_lambda_function.this.function_name
  function_version = aws_lambda_function.this.version

  dynamic "routing_config" {
    for_each = length(var.alias.additional_version_weights) == 0 ? [] : [var.alias.additional_version_weights]

    content {
      additional_version_weights = routing_config.value
    }
  }
}
