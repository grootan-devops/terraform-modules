module "role" {
  source = "../../../security/iam/role"
  count  = length(var.schedules) > 0 && var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-scheduler-targets-${data.aws_region.current.region}"
  description              = "Lets the schedules of the group ${local.rendered_name} reach their targets."
  tags                     = var.tags
  trusted_services         = ["scheduler.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  trust_conditions = {
    "scheduler.amazonaws.com" = {
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = [local.group_arn]
    }
  }

  inline_policies = {
    reach-targets = { statements = local.role_statements }
  }
}
