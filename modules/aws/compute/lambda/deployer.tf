module "deployer_role" {
  source = "../../security/iam/role"
  count  = var.deployer == null ? 0 : 1

  application              = var.application
  environment              = var.environment
  tags                     = var.tags
  permissions_boundary_arn = var.permissions_boundary_arn
  name                     = "${var.name}-lambda-deployer-${terraform_data.region.output}"
  description              = "Releases code of the function ${local.name}."
  trusted_principals       = { for label, arn in var.deployer.principal_arns : label => { arns = [arn] } }
  managed_policy_arns      = var.deployer.managed_policy_arns
  inline_policies          = { release = { json = jsonencode({ Version = "2012-10-17", Statement = local.deployer_statements }) } }
}
