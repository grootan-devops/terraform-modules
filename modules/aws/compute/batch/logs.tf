module "log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = length(local.ecs_jobs) > 0 ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-batch"
  tags              = var.tags
  log_group_name    = local.log_group_name
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.logs.retention_in_days
}
