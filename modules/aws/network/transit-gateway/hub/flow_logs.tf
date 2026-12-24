module "log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.flow_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-flow-logs"
  tags              = var.tags
  log_group_name    = local.log_group_name
  retention_in_days = var.flow_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
}

module "flow_logs_role" {
  source = "../../../security/iam/role"
  count  = var.flow_logs.create && var.flow_logs.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-transit-gateway-flow-logs-${terraform_data.region.output}"
  description              = "Lets VPC Flow Logs write the flow logs of the transit gateway ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["vpc-flow-logs.amazonaws.com"]
  managed_policy_arns      = var.flow_logs.managed_policy_arns
  permissions_boundary_arn = var.flow_logs.permissions_boundary_arn

  trust_conditions = {
    "vpc-flow-logs.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = [local.flow_log_arn]
    }
  }

  inline_policies = {
    write-flow-logs = { statements = local.flow_logs_statements }
  }
}

resource "aws_flow_log" "this" {
  count = var.flow_logs.create ? 1 : 0

  transit_gateway_id       = aws_ec2_transit_gateway.this.id
  log_destination_type     = "cloud-watch-logs"
  log_destination          = module.log_group[0].arn
  iam_role_arn             = var.flow_logs.role == null ? module.flow_logs_role[0].arn : var.flow_logs.role.arn
  max_aggregation_interval = 60
  tags                     = merge(local.tags, { Name = "${local.rendered_name}-flow-logs" })

  depends_on = [module.flow_logs_role]
}
