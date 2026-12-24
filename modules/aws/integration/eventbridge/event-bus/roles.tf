module "delivery_role" {
  source = "../../../security/iam/role"
  count  = length(var.subscribers) > 0 && var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-event-bus-delivery-${data.aws_region.current.region}"
  description              = "Lets the subscribers of ${local.rendered_name} deliver events to their targets."
  tags                     = var.tags
  trusted_services         = ["events.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = {
    deliver-events = { json = jsonencode({ Version = "2012-10-17", Statement = local.delivery_statements }) }
  }
}
