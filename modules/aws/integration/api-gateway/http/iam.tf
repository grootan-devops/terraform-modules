module "service_role" {
  source = "../../../security/iam/role"
  count  = local.has_service_routes && var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-http-services-${data.aws_region.current.region}"
  description              = "Lets the API ${local.rendered_name} call the AWS services of its routes."
  tags                     = var.tags
  trusted_services         = ["apigateway.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = {
    call-services = { json = local.service_policy_json }
  }
}
