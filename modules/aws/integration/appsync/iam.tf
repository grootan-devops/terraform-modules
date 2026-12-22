module "logging_role" {
  source = "../../security/iam/role"

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-logs"
  description              = "AppSync API ${local.rendered_name} writes request and field logs to its CloudWatch Logs group."
  tags                     = var.tags
  trusted_services         = ["appsync.amazonaws.com"]
  trust_conditions         = { "appsync.amazonaws.com" = { source_accounts = [data.aws_caller_identity.current.account_id] } }
  inline_policies          = { logs = { json = local.logging_policy } }
  permissions_boundary_arn = var.permissions_boundary_arn
}

module "data_source_role" {
  source   = "../../security/iam/role"
  for_each = local.data_source_policies

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-ds-${each.key}"
  description              = "AppSync API ${local.rendered_name} data source ${each.key} (${var.data_sources[each.key].type})."
  tags                     = var.tags
  trusted_services         = ["appsync.amazonaws.com"]
  trust_conditions         = { "appsync.amazonaws.com" = { source_accounts = [data.aws_caller_identity.current.account_id] } }
  inline_policies          = { access = { json = each.value } }
  permissions_boundary_arn = var.permissions_boundary_arn
}
