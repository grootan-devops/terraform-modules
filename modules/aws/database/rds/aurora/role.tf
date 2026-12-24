module "role" {
  source = "../../../security/iam/role"
  count  = local.monitoring_on && var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-aurora-monitoring-${aws_db_subnet_group.this.region}"
  description              = "Lets RDS write Enhanced Monitoring data of the Aurora cluster ${local.cluster_name}."
  tags                     = var.tags
  trusted_services         = ["monitoring.rds.amazonaws.com"]
  trust_conditions         = { "monitoring.rds.amazonaws.com" = { source_accounts = [data.aws_caller_identity.current.account_id] } }
  managed_policy_arns      = concat(["arn:${split(":", aws_db_subnet_group.this.arn)[1]}:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"], var.managed_policy_arns)
  permissions_boundary_arn = var.permissions_boundary_arn
}
