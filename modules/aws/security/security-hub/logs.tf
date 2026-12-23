module "log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.finding_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-findings"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/security-hub/${local.rendered_name}/findings"
  retention_in_days = var.finding_logs.retention_in_days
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
  source = "../../observability/cloudwatch/export"
  count  = var.finding_logs.create ? 1 : 0

  application = var.application
  environment = var.environment
  name        = var.name
  tags        = var.tags

  log_sources      = { findings = { resource_arn = "arn:${data.aws_partition.current.partition}:securityhub:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:hubv2/*", log_type = "SECURITY_FINDING_LOGS" } }
  log_destinations = { findings = { arn = module.log_group[0].arn } }
  log_deliveries   = { findings = { source = "findings", destination = "findings" } }

  depends_on = [aws_cloudcontrolapi_resource.hub]
}
