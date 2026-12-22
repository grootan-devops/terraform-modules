module "flow_log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.logging.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-flow-logs"
  tags              = var.tags
  log_group_name    = local.flow_log_group_name
  kms_key_arn       = data.aws_kms_key.this.arn
  retention_in_days = var.logging.retention_in_days
  log_group_class   = "STANDARD"
}
