resource "aws_secretsmanager_secret" "this" {
  name                           = local.secret_name
  description                    = var.description
  kms_key_id                     = var.kms_key_arn
  recovery_window_in_days        = var.recovery_window_in_days
  force_overwrite_replica_secret = var.overwrite_replicas
  tags                           = local.tags

  dynamic "replica" {
    for_each = var.replicas

    content {
      region     = replica.key
      kms_key_id = replica.value.kms_key_arn
    }
  }

  lifecycle {
    precondition {
      condition     = !contains(keys(var.replicas), data.aws_region.current.region)
      error_message = "replicas must not have ${data.aws_region.current.region}: the secret itself is already there."
    }
  }

  depends_on = [data.aws_kms_key.this]
}
