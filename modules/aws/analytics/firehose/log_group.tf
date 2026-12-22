module "log_group" {
  source = "../../observability/cloudwatch/log-group"

  application       = var.application
  environment       = var.environment
  name              = var.name
  tags              = var.tags
  log_group_name    = local.log_group_name
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.logging.retention_in_days
  log_streams       = [local.log_stream_destination, local.log_stream_backup]
}
