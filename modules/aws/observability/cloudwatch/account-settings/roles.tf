module "role" {
  source   = "../../../security/iam/role"
  for_each = local.roles

  application      = var.application
  environment      = var.environment
  name             = "${var.name}-${each.key}"
  description      = "Lets CloudWatch Logs run the ${each.key} setting of this account."
  tags             = var.tags
  trusted_services = ["logs.amazonaws.com"]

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
