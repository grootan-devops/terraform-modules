module "delivery_log_groups" {
  source   = "../../observability/cloudwatch/log-group"
  for_each = local.log_group_names

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-sns-${each.key}"
  tags              = var.tags
  log_group_name    = each.value
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.delivery_logs.retention_in_days
}
