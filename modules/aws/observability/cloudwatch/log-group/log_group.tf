resource "aws_cloudwatch_log_group" "this" {
  name                        = var.log_group_name
  log_group_class             = var.log_group_class
  retention_in_days           = local.retention_effective
  kms_key_id                  = one(data.aws_kms_key.this[*].arn)
  deletion_protection_enabled = var.protection.deletion_protection_enabled
  skip_destroy                = var.protection.skip_destroy
  tags                        = local.tags

  lifecycle {
    ignore_changes = [log_group_class]
  }
}
