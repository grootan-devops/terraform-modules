module "role" {
  source = "../../security/iam/role"
  count  = var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-step-functions-workflow-${terraform_data.region.output}"
  description              = "Lets the workflow ${local.rendered_name} use what its definition calls."
  tags                     = var.tags
  trusted_services         = ["states.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  trust_conditions = {
    "states.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = [for suffix in ["", ":*", "/*"] : "${local.state_machine_arn}${suffix}"]
    }
  }

  inline_policies = { for name, statements in local.role_policies : name => { statements = statements } if length(statements) > 0 }
}
