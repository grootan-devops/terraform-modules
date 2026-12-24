module "log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.pipe_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-pipe"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/pipes/${local.rendered_name}/pipe"
  retention_in_days = var.pipe_logs.retention_in_days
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
