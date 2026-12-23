module "internet_monitor_log_group" {
  source   = "../log-group"
  for_each = local.internet_log_groups

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-${each.value.monitor}-${lower(each.value.level)}"
  tags              = var.tags
  log_group_name    = "/aws/internet-monitor/${local.rendered_name}-${each.value.monitor}/${each.value.level}"
  retention_in_days = var.internet_monitor_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
}
