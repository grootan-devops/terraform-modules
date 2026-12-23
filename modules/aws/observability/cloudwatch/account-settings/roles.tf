module "role" {
  source   = "../../../security/iam/role"
  for_each = local.roles

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-account-settings-${each.key}-${data.aws_region.current.region}"
  description              = "Lets CloudWatch Logs run the ${each.key} setting of this account."
  tags                     = var.tags
  trusted_services         = ["logs.amazonaws.com"]
  managed_policy_arns      = each.value.managed_policy_arns
  permissions_boundary_arn = each.value.permissions_boundary_arn

  trust_conditions = {
    "logs.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = [each.value.source_arn]
    }
  }

  inline_policies = {
    access = { statements = each.value.statements }
  }
}
