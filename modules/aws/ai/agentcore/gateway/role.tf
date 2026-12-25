module "role" {
  source = "../../../security/iam/role"
  count  = var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-agentcore-gateway-targets-${terraform_data.region.output}"
  description              = "Lets the AgentCore gateway ${local.gateway_name} use its targets, logins, policies and key."
  tags                     = var.tags
  trusted_services         = ["bedrock-agentcore.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  trust_conditions = {
    "bedrock-agentcore.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = [local.gateway_arn_pattern]
    }
  }

  inline_policies = {
    use-targets = { json = jsonencode({ Version = "2012-10-17", Statement = local.role_statements }) }
  }
}
