resource "aws_cloudwatch_log_group" "this" {
  name              = local.log_group_name
  retention_in_days = var.logging.retention_in_days
  kms_key_id        = data.aws_kms_key.this.arn

  tags = local.tags
}
