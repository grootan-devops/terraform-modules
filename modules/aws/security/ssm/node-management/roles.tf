module "window_role" {
  source = "../../iam/role"
  count  = local.create_window_role ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-node-management-maintenance-window-${terraform_data.region.output}"
  description              = "Lets the maintenance windows of ${local.rendered_name} run their tasks."
  tags                     = var.tags
  trusted_services         = ["ssm.amazonaws.com"]
  managed_policy_arns      = var.roles.maintenance_window.managed_policy_arns
  permissions_boundary_arn = var.roles.maintenance_window.permissions_boundary_arn
  inline_policies          = { run-tasks = { statements = local.window_statements } }
}

module "automation_role" {
  source = "../../iam/role"
  count  = local.create_automation_role ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-node-management-automation-${terraform_data.region.output}"
  description              = "What the runbooks of ${local.rendered_name} may do."
  tags                     = var.tags
  trusted_services         = ["ssm.amazonaws.com"]
  managed_policy_arns      = var.roles.automation.managed_policy_arns
  permissions_boundary_arn = var.roles.automation.permissions_boundary_arn
  inline_policies          = length(var.roles.automation.statements) == 0 ? {} : { run-steps = { statements = var.roles.automation.statements } }

  trust_conditions = {
    "ssm.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:ssm:*:${local.account_id}:automation-execution/*"]
    }
  }
}
