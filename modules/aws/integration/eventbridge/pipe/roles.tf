module "pipe_role" {
  source = "../../../security/iam/role"
  count  = var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-pipe-run-${data.aws_region.current.region}"
  description              = "Lets the pipe ${local.rendered_name} read its source and call its enrichment and target."
  tags                     = var.tags
  trusted_services         = ["pipes.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  trust_conditions = {
    "pipes.amazonaws.com" = {
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = ["arn:${data.aws_partition.current.partition}:pipes:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:pipe/${local.rendered_name}"]
    }
  }

  inline_policies = {
    run-pipe = { json = jsonencode({ Version = "2012-10-17", Statement = local.role_statements }) }
  }
}
