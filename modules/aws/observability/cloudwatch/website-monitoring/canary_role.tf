module "canary_role" {
  count = length(var.canaries) > 0 && var.canary_role == null ? 1 : 0

  source = "../../../security/iam/role"

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-website-monitoring-canary-${data.aws_region.current.region}"
  description              = "Runs the CloudWatch Synthetics canaries of ${local.rendered_name}."
  trusted_services         = ["lambda.amazonaws.com"]
  managed_policy_arns      = var.canary_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn
  tags                     = var.tags

  inline_policies = {
    canary = { statements = local.role_statements }
  }
}
