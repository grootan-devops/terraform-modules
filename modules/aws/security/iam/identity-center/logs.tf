module "log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.sync_error_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-sync-errors"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/identity-center/${local.rendered_name}/sync-errors"
  retention_in_days = var.sync_error_logs.retention_in_days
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

module "log_export" {
  source = "../../../observability/cloudwatch/export"
  count  = var.sync_error_logs.create ? 1 : 0

  application = var.application
  environment = var.environment
  name        = var.name
  tags        = var.tags

  log_sources      = { sync-errors = { resource_arn = var.sync_error_logs.sync_profile_arn, log_type = "ERROR_LOGS" } }
  log_destinations = { sync-errors = { arn = module.log_group[0].arn } }
  log_deliveries   = { sync-errors = { source = "sync-errors", destination = "sync-errors" } }
}
