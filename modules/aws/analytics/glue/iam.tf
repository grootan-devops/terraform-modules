module "job_roles" {
  source   = "../../security/iam/role"
  for_each = local.own_job_roles

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-glue-${each.key}-${terraform_data.region.output}"
  description              = "Lets the Glue job ${local.rendered_name}-${each.key} use its data."
  tags                     = var.tags
  trusted_services         = ["glue.amazonaws.com"]
  managed_policy_arns      = each.value.managed_policy_arns
  permissions_boundary_arn = each.value.permissions_boundary_arn
  inline_policies          = { run-job = { statements = local.job_statements[each.key] } }
}

module "crawler_roles" {
  source   = "../../security/iam/role"
  for_each = local.own_crawler_roles

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-glue-crawler-${each.key}-${terraform_data.region.output}"
  description              = "Lets the Glue crawler ${local.rendered_name}-${each.key} read its sources."
  tags                     = var.tags
  trusted_services         = ["glue.amazonaws.com"]
  managed_policy_arns      = each.value.managed_policy_arns
  permissions_boundary_arn = each.value.permissions_boundary_arn
  inline_policies          = { run-crawler = { statements = local.crawler_statements[each.key] } }
}

module "optimizer_role" {
  source = "../../security/iam/role"
  count  = length(local.optimized_tables) > 0 ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-glue-optimizer-${terraform_data.region.output}"
  description              = "Lets Glue clean up the Iceberg tables of ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["glue.amazonaws.com"]
  managed_policy_arns      = var.optimizer_role.managed_policy_arns
  permissions_boundary_arn = var.optimizer_role.permissions_boundary_arn
  inline_policies          = { optimize-tables = { statements = local.optimizer_statements } }
}
