module "query_log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = local.creates_log_group ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-query-logs"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/route53resolver/${local.rendered_name}/query-logs"
  retention_in_days = var.query_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : null
}

resource "aws_route53_resolver_query_log_config" "this" {
  count = var.query_logs.create ? 1 : 0

  name            = "${local.rendered_name}-query-logs"
  destination_arn = local.creates_log_group ? module.query_log_group[0].arn : var.query_logs.destination.arn
  tags            = merge(local.tags, { Name = "${local.rendered_name}-query-logs" })
}

resource "aws_route53_resolver_query_log_config_association" "this" {
  for_each = local.query_log_vpcs

  resolver_query_log_config_id = each.value.shared ? each.value.config_id : aws_route53_resolver_query_log_config.this[0].id
  resource_id                  = each.value.vpc_id
}
