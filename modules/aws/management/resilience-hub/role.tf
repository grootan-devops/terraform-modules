module "role" {
  source   = "../../security/iam/role"
  for_each = local.role_statements

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-resilience-hub-${each.key}-${data.aws_region.current.region}"
  description              = "Lets Resilience Hub read the resources of service ${each.key}."
  tags                     = var.tags
  trusted_services         = ["resiliencehub.amazonaws.com"]
  managed_policy_arns      = local.role_policy_arns[each.key]
  permissions_boundary_arn = var.services[each.key].permissions_boundary_arn

  inline_policies = {
    service = { statements = each.value }
  }
}
