resource "terraform_data" "region" {
  input = local.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "build_role" {
  source = "../../security/iam/role"
  count  = local.own_build_role ? 0 : 1

  application              = var.application
  environment              = var.environment
  tags                     = var.tags
  permissions_boundary_arn = var.permissions_boundary_arn
  name                     = "${var.name}-lambda-microvm-build-${terraform_data.region.output}"
  description              = "Builds the MicroVM image ${local.rendered_name}."
  trusted_services         = ["lambda.amazonaws.com"]
  managed_policy_arns      = (var.build_role == null ? [] : var.build_role.managed_policy_arns)

  inline_policies = merge(
    { for name, policy in(var.build_role == null ? {} : var.build_role.inline_policies) : name => { json = policy } },
    { build-image = { statements = local.build_statements } },
    {
      for name in ["write-logs"] : name => {
        statements = local.log_statements
      } if var.logs.create
    },
  )
}

module "execution_role" {
  source = "../../security/iam/role"
  count  = local.own_execution_role ? 0 : 1

  application              = var.application
  environment              = var.environment
  tags                     = var.tags
  permissions_boundary_arn = var.permissions_boundary_arn
  name                     = "${var.name}-lambda-microvm-execution-${terraform_data.region.output}"
  description              = "MicroVMs of the image ${local.rendered_name}."
  trusted_services         = ["lambda.amazonaws.com"]
  managed_policy_arns      = (var.execution_role == null ? [] : var.execution_role.managed_policy_arns)

  inline_policies = merge(
    { for name, policy in(var.execution_role == null ? {} : var.execution_role.inline_policies) : name => { json = policy } },
    {
      for name in ["write-logs"] : name => {
        statements = local.log_statements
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
  name                     = "${var.name}-lambda-microvm-connector-${terraform_data.region.output}"
  description              = "Network connector of the MicroVM image ${local.rendered_name}."
  trusted_services         = ["lambda.amazonaws.com"]
  managed_policy_arns      = var.network.operator_policy_arns

  inline_policies = {
    manage-network-cards = {
      statements = local.connector_statements
    }
  }
}
