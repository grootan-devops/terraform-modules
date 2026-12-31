module "job_logs" {
  source   = "../../observability/cloudwatch/log-group"
  for_each = local.log_groups

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-${replace(each.key, "/", "-")}"
  tags              = var.tags
  log_group_name    = each.value
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.log_retention_in_days
}
