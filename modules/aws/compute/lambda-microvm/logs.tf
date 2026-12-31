module "log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-lambda-microvm"
  tags              = var.tags
  log_group_name    = local.log_group_name
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.logs.retention_in_days
}
