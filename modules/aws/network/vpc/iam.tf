module "flow_log_role" {
  source = "../../security/iam/role"
  count  = var.logging.create ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "${var.name}-flow-logs"
  tags        = var.tags
  description = "VPC flow log delivery for ${local.rendered_name}"

  trusted_services = local.flow_log_trusted_services
  trust_conditions = local.flow_log_trust_conditions

  inline_policies = {
    flow-logs-delivery = { json = local.flow_log_policy }
  }

  permissions_boundary_arn = var.permissions_boundary_arn
}
