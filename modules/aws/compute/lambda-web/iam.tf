resource "terraform_data" "region" {
  input = local.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "execution_role" {
  source = "../../security/iam/role"
  count  = local.own_execution_role ? 0 : 1

  application              = var.application
  environment              = var.environment
  tags                     = var.tags
  permissions_boundary_arn = var.permissions_boundary_arn
  name                     = "${var.name}-lambda-web-execution-${terraform_data.region.output}"
  description              = "Code of the web function ${local.rendered_name}."
  trusted_services         = ["lambda.amazonaws.com"]
  managed_policy_arns      = (var.execution_role == null ? [] : var.execution_role.managed_policy_arns)

  inline_policies = merge(
    { for name, policy in(var.execution_role == null ? {} : var.execution_role.inline_policies) : name => { json = policy } },
    {
      for name in ["write-logs"] : name => {
        statements = local.execution_statements
      } if var.logs.create
    },
  )
}

module "connector_role" {
  source = "../../security/iam/role"
  count  = local.own_connector ? 1 : 0

  application              = var.application
  environment              = var.environment
  tags                     = var.tags
  permissions_boundary_arn = var.permissions_boundary_arn
  name                     = "${var.name}-lambda-web-connector-${terraform_data.region.output}"
  description              = "Network connector of the web function ${local.rendered_name}."
  trusted_services         = ["lambda.amazonaws.com"]
  managed_policy_arns      = var.network.operator_policy_arns

  inline_policies = {
    manage-network-cards = {
      statements = local.connector_statements
    }
  }
}
