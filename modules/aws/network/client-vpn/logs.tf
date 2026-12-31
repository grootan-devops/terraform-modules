module "log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.connection_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-connections"
  tags              = var.tags
  log_group_name    = "/aws/client-vpn/${local.rendered_name}/connections"
  retention_in_days = var.connection_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
}
