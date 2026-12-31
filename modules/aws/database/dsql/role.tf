resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "role" {
  source = "../../security/iam/role"
  count  = length(var.streams) > 0 && var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-dsql-streams-${terraform_data.region.output}"
  description              = "Lets the DSQL cluster ${local.rendered_name} write its changes to Kinesis."
  tags                     = var.tags
  trusted_services         = ["dsql.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  trust_conditions = {
    "dsql.amazonaws.com" = {
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = ["${aws_dsql_cluster.this.arn}/stream/*"]
    }
  }

  inline_policies = {
    write-changes = { json = jsonencode({ Version = "2012-10-17", Statement = local.role_statements }) }
  }
}
