module "log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-agentcore-gateway-requests"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/agentcore-gateway/${local.gateway_name}/requests"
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
  count  = var.logs.create || var.traces ? 1 : 0

  application = var.application
  environment = var.environment
  name        = local.export_name
  tags        = var.tags

  log_sources      = { for label, type in local.log_types : label => { resource_arn = aws_bedrockagentcore_gateway.this.gateway_arn, log_type = type } }
  log_destinations = { for label in keys(local.log_types) : label => { arn = label == "agw-log" ? module.log_group[0].arn : null, xray = label == "agw-trace" } }
  log_deliveries   = { for label in keys(local.log_types) : label => { source = label, destination = label } }
}
