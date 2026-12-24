module "log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.api_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-graphql"
  tags              = var.tags
  log_group_name    = "/aws/appsync/apis/${aws_appsync_graphql_api.this.id}"
  retention_in_days = var.api_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
}
