module "access_log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.access_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-http-access-logs"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/api-gateway/${local.rendered_name}/http-access"
  retention_in_days = var.access_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
}

module "execution_log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.execution_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-http-execution-logs"
  tags              = var.tags
  log_group_name    = "/aws/apigateway/${aws_apigatewayv2_api.this.id}/${local.stage_name}"
  retention_in_days = var.execution_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
}
