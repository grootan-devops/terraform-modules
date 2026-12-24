module "log_group" {
  source   = "../../../observability/cloudwatch/log-group"
  for_each = local.log_types

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-elasticache-${each.key}-log"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/elasticache/${local.rendered_name}/${each.key}"
  retention_in_days = var.logs.retention_days
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn

  producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = ["arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*"]
    }
  }
}
