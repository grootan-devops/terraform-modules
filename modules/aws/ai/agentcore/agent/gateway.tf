module "gateway" {
  source = "../gateway"
  count  = var.gateway == null ? 0 : 1

  application              = var.application
  environment              = var.environment
  name                     = var.name
  tags                     = var.tags
  gateway_name             = var.gateway.gateway_name
  description              = "Tools of the agent ${local.rendered_name}"
  targets                  = var.gateway.targets
  api_keys                 = var.gateway.api_keys
  oauth_clients            = var.gateway.oauth_clients
  mcp                      = var.gateway.mcp
  policies                 = var.gateway.policies
  policy_mode              = var.gateway.policy_mode
  policy_checks            = var.gateway.policy_checks
  rate_limits              = var.gateway.rate_limits
  interceptors             = var.gateway.interceptors
  error_details            = var.gateway.error_details
  encryption               = var.encryption
  kms_key_arn              = var.kms_key_arn
  role                     = var.gateway.role
  managed_policy_arns      = var.gateway.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn
  logs                     = var.gateway.logs
  traces                   = var.gateway.traces
  alarms                   = var.gateway.alarms
}
