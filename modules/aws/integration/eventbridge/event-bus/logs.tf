module "log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.subscriber_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-event-bus-subscribers"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/event-bus/${local.rendered_name}/subscribers"
  retention_in_days = var.subscriber_logs.retention_in_days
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
  count  = length(local.logged_subscribers) > 0 ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "${var.name}-event-bus"
  tags        = var.tags

  log_sources      = { for label in local.logged_subscribers : label => { resource_arn = aws_cloudcontrolapi_resource.subscriber[label].id, log_type = "${var.subscriber_logs.level}_LOGS" } }
  log_destinations = { logs = { arn = module.log_group[0].arn } }
  log_deliveries   = { for label in local.logged_subscribers : label => { source = label, destination = "logs" } }
}
