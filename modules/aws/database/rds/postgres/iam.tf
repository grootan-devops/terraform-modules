module "monitoring_role" {
  source   = "../../../security/iam/role"
  for_each = local.monitoring_role_keys

  application = var.application
  environment = var.environment
  name        = "${var.name}-monitoring"
  tags        = var.tags
  description = "Enhanced Monitoring for RDS instance ${local.identifier}"

  trusted_services = ["monitoring.rds.amazonaws.com"]
  trust_conditions = {
    "monitoring.rds.amazonaws.com" = {
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = [local.db_instance_arn]
    }
  }

  inline_policies = {
    enhanced-monitoring = { json = local.monitoring_policy }
  }

  permissions_boundary_arn = var.permissions_boundary_arn
}
