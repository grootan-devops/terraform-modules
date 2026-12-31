module "error_logs" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.error_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-firehose-errors"
  tags              = var.tags
  log_group_name    = local.log_group_name
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.error_logs.retention_in_days
  log_streams       = values(local.log_streams)
}
