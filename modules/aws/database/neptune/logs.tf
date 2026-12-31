module "log_group" {
  source   = "../../observability/cloudwatch/log-group"
  for_each = local.log_types

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-neptune-${each.key}"
  tags              = var.tags
  log_group_name    = "/aws/neptune/${local.cluster_name}/${each.key}"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.logs.retention_days
}
