module "query_log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.query_logs.create ? 1 : 0

  providers = { aws = aws.us_east_1 }

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-query-logs"
  tags              = var.tags
  log_group_name    = "/aws/route53/${local.rendered_name}/query-logs"
  retention_in_days = var.query_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : null

  producers = {
    route53 = {
      service         = "route53.amazonaws.com"
      source_accounts = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_route53_query_log" "this" {
  count = var.query_logs.create ? 1 : 0

  zone_id                  = local.zone_id
  cloudwatch_log_group_arn = module.query_log_group[0].arn

  depends_on = [module.query_log_group]
}
