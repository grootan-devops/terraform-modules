resource "terraform_data" "region" {
  count = length(var.scheduled_queries) > 0 ? 1 : 0

  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "query_role" {
  source = "../../../security/iam/role"
  count  = length(var.scheduled_queries) > 0 && var.scheduled_query_roles.query_role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-log-group-query-${terraform_data.region[0].output}"
  description              = "Lets CloudWatch Logs run the scheduled queries of ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["logs.amazonaws.com"]
  managed_policy_arns      = var.scheduled_query_roles.query_policy_arns
  permissions_boundary_arn = var.scheduled_query_roles.permissions_boundary_arn

  inline_policies = {
    search-logs = { json = jsonencode({ Version = "2012-10-17", Statement = local.query_statements }) }
  }
}

module "query_delivery_role" {
  source = "../../../security/iam/role"
  count  = length(local.query_targets) > 0 && var.scheduled_query_roles.delivery_role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-log-group-query-results-${terraform_data.region[0].output}"
  description              = "Lets CloudWatch Logs write the results of the scheduled queries of ${local.rendered_name} to S3."
  tags                     = var.tags
  trusted_services         = ["logs.amazonaws.com"]
  managed_policy_arns      = var.scheduled_query_roles.delivery_policy_arns
  permissions_boundary_arn = var.scheduled_query_roles.permissions_boundary_arn

  inline_policies = {
    write-results = { json = jsonencode({ Version = "2012-10-17", Statement = local.query_delivery_statements }) }
  }
}
