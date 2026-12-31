module "role" {
  source = "../../../security/iam/role"
  count  = local.monitoring_on && var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-rds-monitoring-${aws_db_subnet_group.this.region}"
  description              = "Lets RDS write the operating system values of ${local.instance_name} to CloudWatch Logs."
  tags                     = var.tags
  trusted_services         = ["monitoring.rds.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  trust_conditions = {
    "monitoring.rds.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = local.monitoring_sources
    }
  }

  inline_policies = {
    write-os-metrics = { json = jsonencode({ Version = "2012-10-17", Statement = local.monitoring_statements }) }
  }
}
