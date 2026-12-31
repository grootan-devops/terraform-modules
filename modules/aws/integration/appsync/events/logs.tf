module "log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.api_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-events"
  tags              = var.tags
  log_group_name    = "/aws/appsync/apis/${aws_appsync_api.this.api_id}"
  retention_in_days = var.api_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
}
