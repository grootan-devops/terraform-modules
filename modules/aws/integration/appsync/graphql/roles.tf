module "source_role" {
  source   = "../../../security/iam/role"
  for_each = local.sources_with_role

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-graphql-source-${each.key}-${data.aws_region.current.region}"
  description              = "Lets the AppSync API ${local.rendered_name} use its data source ${each.key}."
  tags                     = var.tags
  trusted_services         = ["appsync.amazonaws.com"]
  trust_conditions         = { "appsync.amazonaws.com" = { source_arns = [aws_appsync_graphql_api.this.arn] } }
  inline_policies          = { use-source = { json = local.source_policies[each.key] } }
  managed_policy_arns      = each.value.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn
}

module "log_role" {
  source = "../../../security/iam/role"
  count  = var.api_logs.create && var.api_logs.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-graphql-logs-${data.aws_region.current.region}"
  description              = "Lets the AppSync API ${local.rendered_name} write its logs."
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

module "merge_role" {
  source = "../../../security/iam/role"
  count  = try(var.merged_api.role, null) == null && var.merged_api != null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-graphql-merge-${data.aws_region.current.region}"
  description              = "Lets the merged AppSync API ${local.rendered_name} use its source APIs."
  tags                     = var.tags
  trusted_services         = ["appsync.amazonaws.com"]
  trust_conditions         = { "appsync.amazonaws.com" = { source_accounts = [data.aws_caller_identity.current.account_id] } }
  managed_policy_arns      = var.merged_api.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = {
    use-source-apis = {
      statements = {
        UseSourceApis = {
          actions   = ["appsync:SourceGraphQL"]
          resources = flatten([for source in values(local.merged_sources) : [source.api_arn, "${source.api_arn}/*"]])
        }

        MergeChanges = {
          actions   = ["appsync:StartSchemaMerge"]
          resources = ["${aws_appsync_graphql_api.this.arn}/sourceApiAssociations/*"]
        }
      }
    }
  }
}
