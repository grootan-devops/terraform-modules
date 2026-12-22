module "log_group" {
  source   = "../../../observability/cloudwatch/log-group"
  for_each = local.log_types

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-${each.value}"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/elasticache/${local.rendered_name}/${each.value}"
  kms_key_arn       = data.aws_kms_key.this.arn
  retention_in_days = var.logging.retention_in_days
  producers         = local.log_producers
}
