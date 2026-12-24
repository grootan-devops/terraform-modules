module "role" {
  source = "../../security/iam/role"
  count  = var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-api-gateway-logs-${data.aws_region.current.region}"
  description              = "Lets API Gateway write the logs of all REST and WebSocket APIs of this Region to CloudWatch."
  tags                     = var.tags
  trusted_services         = ["apigateway.amazonaws.com"]
  managed_policy_arns      = local.policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn
}
