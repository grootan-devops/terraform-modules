# No producers: Resolver delivers query logs as delivery.logs.amazonaws.com, and CloudWatch Logs
# manages that delivery permission itself when the query log config is created. The module creates no
# log resource policy.
module "query_log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = local.create_log_group ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-query-logs"
  tags              = var.tags
  log_group_name    = local.query_log_group_name
  kms_key_arn       = data.aws_kms_key.this.arn
  retention_in_days = var.logging.retention_in_days
  log_group_class   = "STANDARD"
}
