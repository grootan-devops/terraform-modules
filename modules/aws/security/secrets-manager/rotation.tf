# rotation_enabled is left unset: it is only for secrets whose rotation AWS manages. Delete calls
# CancelRotateSecret. With rotate_immediately = false, Secrets Manager runs the function's
# testSecret step at apply, so the function and its permission must exist first.
resource "aws_secretsmanager_secret_rotation" "this" {
  for_each = var.rotation.create ? toset(["this"]) : toset([])

  secret_id           = aws_secretsmanager_secret.this.id
  rotation_lambda_arn = var.rotation.lambda_arn
  rotate_immediately  = var.rotation.rotate_immediately

  rotation_rules {
    automatically_after_days = var.rotation.automatically_after_days
    schedule_expression      = var.rotation.schedule_expression
    duration                 = var.rotation.duration
  }

  depends_on = [aws_secretsmanager_secret_version.this]
}
