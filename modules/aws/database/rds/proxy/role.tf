resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "role" {
  source = "../../../security/iam/role"
  count  = var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-rds-proxy-login-${terraform_data.region.output}"
  description              = "Lets the RDS proxy ${local.proxy_name} log in to its database."
  tags                     = var.tags
  trusted_services         = ["rds.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = {
    log-in = { json = jsonencode({ Version = "2012-10-17", Statement = local.role_statements }) }
  }
}
