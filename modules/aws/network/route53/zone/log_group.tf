module "query_log_group" {
  source   = "../../../observability/cloudwatch/log-group"
  for_each = local.logging_enabled ? toset(["this"]) : toset([])

  providers = {
    aws = aws.us_east_1
  }

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-query-log"
  tags              = var.tags
  log_group_name    = local.query_log_group_name
  kms_key_arn       = data.aws_kms_key.this.arn
  retention_in_days = var.logging.retention_in_days
  log_group_class   = "STANDARD"
}
