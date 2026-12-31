module "log_group" {
  source   = "../../observability/cloudwatch/log-group"
  for_each = toset(local.log_types)

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-${each.key}-logs"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/vpn/${local.rendered_name}/${each.key}"
  retention_in_days = var.tunnel_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
}
