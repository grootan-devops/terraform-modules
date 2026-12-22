resource "aws_secretsmanager_secret" "this" {
  name                    = local.rendered_name
  description             = var.secret.description
  kms_key_id              = data.aws_kms_key.this.arn
  recovery_window_in_days = var.secret.recovery_window_in_days

  tags = local.tags
}
