resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "data_role" {
  source = "../../security/iam/role"
  count  = var.data_access == null ? 0 : 1

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-redshift-data-${terraform_data.region.output}"
  description              = "Lets SQL in the Redshift warehouse ${local.warehouse_name} use the data that is named in data_access."
  tags                     = var.tags
  trusted_services         = ["redshift-serverless.amazonaws.com", "redshift.amazonaws.com"]
  managed_policy_arns      = var.data_access.managed_policy_arns
  permissions_boundary_arn = var.data_access.permissions_boundary_arn

  trust_conditions = {
    "redshift-serverless.amazonaws.com" = { source_accounts = [local.account_id] }
    "redshift.amazonaws.com"            = { source_accounts = [local.account_id] }
  }

  inline_policies = length(local.data_statements) == 0 ? {} : { use-data = { statements = local.data_statements } }
}
