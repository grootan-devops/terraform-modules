resource "aws_lambda_permission" "rotation" {
  count = var.rotation == null ? 0 : 1

  statement_id   = "${local.rendered_name}-rotation"
  action         = "lambda:InvokeFunction"
  function_name  = join(":", slice(split(":", var.rotation.lambda_arn), 0, 7))
  qualifier      = try(split(":", var.rotation.lambda_arn)[7], null)
  principal      = "secretsmanager.amazonaws.com"
  source_arn     = aws_secretsmanager_secret.this.arn
  source_account = data.aws_caller_identity.current.account_id
}

resource "aws_secretsmanager_secret_rotation" "this" {
  count = var.rotation == null ? 0 : 1

  secret_id           = aws_secretsmanager_secret.this.id
  rotation_lambda_arn = var.rotation.lambda_arn
  rotate_immediately  = var.rotation.rotate_immediately

  rotation_rules {
    automatically_after_days = var.rotation.every_days
    schedule_expression      = var.rotation.schedule
    duration                 = var.rotation.window_hours == null ? null : "${var.rotation.window_hours}h"
  }

  lifecycle {
    precondition {
      condition     = split(":", var.rotation.lambda_arn)[3] == data.aws_region.current.region && split(":", var.rotation.lambda_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "rotation.lambda_arn must be a function in account ${data.aws_caller_identity.current.account_id} and Region ${data.aws_region.current.region}, where the secret is. Got ${var.rotation.lambda_arn}."
    }
  }

  depends_on = [aws_lambda_permission.rotation, aws_secretsmanager_secret_policy.this]
}
