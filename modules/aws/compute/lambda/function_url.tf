resource "aws_lambda_function_url" "this" {
  count = var.function_url.create ? 1 : 0

  function_name      = aws_lambda_function.this.function_name
  qualifier          = one(aws_lambda_alias.this[*].name)
  authorization_type = var.function_url.authorization_type
  invoke_mode        = var.function_url.invoke_mode

  dynamic "cors" {
    for_each = var.function_url.cors == null ? [] : [var.function_url.cors]

    content {
      allow_credentials = cors.value.allow_credentials
      allow_headers     = cors.value.allow_headers
      allow_methods     = cors.value.allow_methods
      allow_origins     = cors.value.allow_origins
      expose_headers    = cors.value.expose_headers
      max_age           = cors.value.max_age
    }
  }
}
