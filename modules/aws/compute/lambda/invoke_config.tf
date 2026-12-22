resource "aws_lambda_function_event_invoke_config" "this" {
  for_each = local.invoke_configs

  function_name                = aws_lambda_function.this.function_name
  qualifier                    = each.key == "alias" ? one(aws_lambda_alias.this[*].name) : null
  maximum_event_age_in_seconds = var.async_invoke.maximum_event_age_in_seconds
  maximum_retry_attempts       = var.async_invoke.maximum_retry_attempts

  dynamic "destination_config" {
    for_each = var.failure_destination == null && var.async_invoke.on_success_arn == null ? [] : [true]

    content {
      dynamic "on_failure" {
        for_each = var.failure_destination == null ? [] : [var.failure_destination.arn]

        content {
          destination = on_failure.value
        }
      }

      dynamic "on_success" {
        for_each = var.async_invoke.on_success_arn == null ? [] : [var.async_invoke.on_success_arn]

        content {
          destination = on_success.value
        }
      }
    }
  }

  # Lambda checks the execution role's destination permissions when the config is written.
  depends_on = [module.role]
}
