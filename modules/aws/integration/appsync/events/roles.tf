module "source_role" {
  source   = "../../../security/iam/role"
  for_each = local.sources_with_role

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-events-source-${each.key}-${data.aws_region.current.region}"
  description              = "Lets the AppSync Event API ${local.rendered_name} use its data source ${each.key}."
  tags                     = var.tags
  trusted_services         = ["appsync.amazonaws.com"]
  trust_conditions         = { "appsync.amazonaws.com" = { source_arns = [aws_appsync_api.this.api_arn] } }
  inline_policies          = { use-source = { json = local.source_policies[each.key] } }
  managed_policy_arns      = each.value.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn
}

module "log_role" {
  source = "../../../security/iam/role"
  count  = var.api_logs.create && var.api_logs.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-events-logs-${data.aws_region.current.region}"
  description              = "Lets the AppSync Event API ${local.rendered_name} write its logs."
  tags                     = var.tags
  trusted_services         = ["appsync.amazonaws.com"]
  trust_conditions         = { "appsync.amazonaws.com" = { source_accounts = [data.aws_caller_identity.current.account_id] } }
  managed_policy_arns      = var.api_logs.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = {
    write-logs = {
      statements = {
        WriteLogs = {
          actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
          resources = ["${module.log_group[0].arn}:*"]
        }
      }
    }
  }
}
