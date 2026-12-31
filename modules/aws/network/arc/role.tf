module "role" {
  source   = "../../security/iam/role"
  for_each = { for key, plan in var.region_switch_plans : key => plan if plan.role == null }

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-arc-${each.key}"
  description              = "Lets the Region switch plan ${local.plan_names[each.key]} run its steps."
  tags                     = var.tags
  trusted_services         = ["arc-region-switch.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = {
    run-plan = { json = jsonencode({ Version = "2012-10-17", Statement = local.role_statements[each.key] }) }
  }
}
