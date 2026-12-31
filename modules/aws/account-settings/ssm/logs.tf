module "session_log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.session_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-sessions"
  tags              = var.tags
  log_group_name    = "/aws/ssm/${local.rendered_name}/sessions"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.session_logs.retention_in_days
}

module "automation_log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.automation_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-automation"
  tags              = var.tags
  log_group_name    = "/aws/ssm/${local.rendered_name}/automation"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.automation_logs.retention_in_days
}
