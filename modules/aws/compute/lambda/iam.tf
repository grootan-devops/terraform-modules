resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "role" {
  source = "../../security/iam/role"

  application              = var.application
  environment              = var.environment
  tags                     = var.tags
  permissions_boundary_arn = var.permissions_boundary_arn
  name                     = "${var.name}-lambda-${terraform_data.region.output}"
  description              = "Function ${local.name}."
  trusted_services         = ["lambda.amazonaws.com"]

  managed_policy_arns = concat(
    var.insights_layer_arn == null ? [] : ["${local.aws_policy}/CloudWatchLambdaInsightsExecutionRolePolicy"],
    var.application_signals_layer_arn == null ? [] : ["${local.aws_policy}/CloudWatchLambdaApplicationSignalsExecutionRolePolicy"],
    var.managed_policy_arns,
  )

  inline_policies = merge(
    { for name, policy in var.inline_policies : name => { json = policy } },
    { lambda = { json = jsonencode({ Version = "2012-10-17", Statement = local.statements }) } },
  )
}
