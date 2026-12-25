locals {
  sent_logs = !var.logs.create ? [] : var.logs.types == null ? local.log_types : sort(var.logs.types)

  log_sources = {
    application = { resource_arn = local.runtime_arn, log_type = "APPLICATION_LOGS" }
    usage       = { resource_arn = local.runtime_arn, log_type = "USAGE_LOGS" }
    memory      = { resource_arn = local.memory_arn, log_type = "APPLICATION_LOGS" }
  }
}

module "log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-agent"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/bedrock-agentcore/${local.rendered_name}/agent"
  retention_in_days = var.logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn

  producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:*"]
    }
  }
}

module "log_export" {
  source = "../../../observability/cloudwatch/export"
  count  = var.logs.create ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "${var.name}-agent"
  tags        = var.tags

  log_sources      = { for type in local.sent_logs : type => local.log_sources[type] }
  log_destinations = { logs = { arn = module.log_group[0].arn } }
  log_deliveries   = { for type in local.sent_logs : type => { source = type, destination = "logs" } }
}
