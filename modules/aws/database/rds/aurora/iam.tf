module "monitoring_role" {
  source = "../../../security/iam/role"
  count  = var.monitoring.enhanced.enabled ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "${var.name}-monitoring"
  tags        = var.tags
  description = "Enhanced Monitoring for Aurora cluster ${local.cluster_identifier}"

  trusted_services = ["monitoring.rds.amazonaws.com"]
  trust_conditions = {
    "monitoring.rds.amazonaws.com" = {
      source_accounts = [data.aws_caller_identity.current.account_id]
    }
  }

  managed_policy_arns = {
    enhanced_monitoring = "arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
  }

  permissions_boundary_arn = var.permissions_boundary_arn
}
