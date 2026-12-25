module "log_group" {
  source   = "../../observability/cloudwatch/log-group"
  for_each = { for label, item in var.services : label => item if item.logs.create }

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-${each.key}"
  tags              = merge(var.tags, each.value.tags)
  log_group_name    = local.service[each.key].log_group_name
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = each.value.logs.retention_in_days
}
