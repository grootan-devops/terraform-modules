module "workflow" {
  source = "../../integration/step-functions"

  application              = var.application
  environment              = var.environment
  name                     = var.name
  tags                     = var.tags
  definition               = local.definition
  encryption               = var.encryption
  kms_key_arn              = var.kms_key_arn
  access                   = local.access
  policy_statements        = local.policy_statements
  managed_policy_arns      = concat(var.managed_policy_arns, [for label in local.used_workgroups : aws_iam_policy.athena[label].arn if local.own_role])
  permissions_boundary_arn = local.own_role ? var.permissions_boundary_arn : null
  role                     = var.role
  execution_logs           = var.execution_logs
  tracing_enabled          = var.tracing_enabled
  alarms                   = var.alarms
  alerts                   = var.alerts
}
