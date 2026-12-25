resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "role" {
  source = "../../security/iam/role"
  count  = var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-knowledge-base-access-${terraform_data.region.output}"
  description              = "Lets the knowledge base ${local.rendered_name} read its sources and use its store and models."
  tags                     = var.tags
  trusted_services         = ["bedrock.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  trust_conditions = {
    "bedrock.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:bedrock:${local.region}:${local.account_id}:knowledge-base/*"]
    }
  }

  inline_policies = {
    use-sources-and-store = { json = jsonencode({ Version = "2012-10-17", Statement = local.role_statements }) }
  }
}
