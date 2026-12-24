module "access_log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = local.makes_access_log_group ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-rest-access"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/api-gateway/${local.rendered_name}/rest-access"
  retention_in_days = var.access_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = one(data.aws_kms_key.this[*].arn)
}

module "canary_access_log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = local.makes_access_log_group && var.canary != null ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-rest-access-canary"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/api-gateway/${local.rendered_name}/rest-access/Canary"
  retention_in_days = var.access_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = one(data.aws_kms_key.this[*].arn)
}

module "execution_log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.execution_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-rest-execution"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/api-gateway/${local.rendered_name}/rest-execution"
  retention_in_days = var.execution_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = one(data.aws_kms_key.this[*].arn)

  producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:*"]
    }
  }
}

module "execution_log_delivery" {
  source = "../../../observability/cloudwatch/export"
  count  = var.execution_logs.create ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "${var.name}-rest"
  tags        = var.tags

  log_sources = {
    execution = {
      resource_arn = "arn:${local.partition}:apigateway:${local.region}:${local.account_id}:/restapis/${aws_api_gateway_rest_api.this.id}/stages/${aws_api_gateway_stage.this.stage_name}"
      log_type     = "EXECUTION_LOGS"
    }
  }

  log_destinations = { execution = { arn = module.execution_log_group[0].arn } }
  log_deliveries   = { execution = { source = "execution", destination = "execution" } }

  depends_on = [aws_api_gateway_method_settings.stage]
}
