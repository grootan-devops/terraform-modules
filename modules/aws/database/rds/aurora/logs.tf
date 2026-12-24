module "log_group" {
  source   = "../../../observability/cloudwatch/log-group"
  for_each = local.log_groups

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-aurora-${each.key}"
  tags              = var.tags
  log_group_name    = each.value
  retention_in_days = var.logs.retention_days
  encryption        = var.encryption
  kms_key_arn       = local.key_arn
}
