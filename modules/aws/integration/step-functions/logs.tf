module "log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.execution_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-executions-logs"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/step-functions/${local.rendered_name}/executions"
  retention_in_days = var.execution_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn

  producers = {
    logdelivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = [local.account_id]
      source_arns     = ["${local.arn_prefix.logs}:*"]
    }
  }
}
