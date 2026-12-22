module "access_log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.logging.enabled ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-access-logs"
  tags              = var.tags
  log_group_name    = "/aws/apigateway/${local.rendered_name}"
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.logging.retention_in_days
}
