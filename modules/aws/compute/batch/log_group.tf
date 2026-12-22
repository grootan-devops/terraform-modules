resource "aws_cloudwatch_log_group" "this" {
  for_each = { this = local.log_group_name }

  name              = each.value
  retention_in_days = var.logs.retention_in_days
  kms_key_id        = var.kms_key_arn
  log_group_class   = "STANDARD"

  tags = merge(local.tags, { Name = each.value })
}
