module "log_group" {
  source = "../../observability/cloudwatch/log-group"

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-logs"
  log_group_name    = local.log_group_name
  kms_key_arn       = data.aws_kms_key.this.arn
  retention_in_days = var.logging.retention_in_days
  tags              = var.tags
}
