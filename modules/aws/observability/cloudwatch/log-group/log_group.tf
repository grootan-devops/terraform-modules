resource "aws_cloudwatch_log_group" "this" {
  name              = var.log_group_name
  log_group_class   = var.log_group_class
  retention_in_days = local.retention_effective
  # Referencing the checked key orders the inline key check before the log group.
  kms_key_id                  = data.aws_kms_key.this.arn
  deletion_protection_enabled = var.protection.deletion_protection_enabled
  skip_destroy                = var.protection.skip_destroy
  tags                        = local.tags

  lifecycle {
    # AWS now reads INFREQUENT_ACCESS back as ESSENTIALS and the provider stores the read value on a
    # ForceNew field. The class is set at create only; change it with terraform apply -replace.
    ignore_changes = [log_group_class]
  }
}
