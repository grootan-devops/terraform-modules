resource "aws_cloudwatch_log_group" "exec" {
  for_each = { this = local.exec_log_group_name }

  name              = each.value
  retention_in_days = var.logging.retention_in_days
  kms_key_id        = var.kms_key_arn
  log_group_class   = "STANDARD"

  tags = merge(local.tags, { Name = each.value })
}

resource "aws_cloudwatch_log_group" "service" {
  for_each = local.service_log_group_names

  name              = each.value
  retention_in_days = var.logging.retention_in_days
  kms_key_id        = var.kms_key_arn
  log_group_class   = "STANDARD"

  tags = merge(local.tags, { Name = each.value })
}
