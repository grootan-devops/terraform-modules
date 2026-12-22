module "log_group" {
  source = "../../observability/cloudwatch/log-group"

  application       = var.application
  environment       = var.environment
  name              = var.name
  tags              = var.tags
  log_group_name    = local.log_group_name
  kms_key_arn       = local.kms_key_arn
  retention_in_days = var.logging.retention_in_days
  log_group_class   = var.logging.log_group_class

  protection = {
    deletion_protection_enabled = var.logging.deletion_protection_enabled
  }
}
