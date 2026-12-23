module "lake_formation_role" {
  source = "../../security/iam/role"
  count  = local.lake_formation_role ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-s3-account-settings-lake-formation-${data.aws_region.current.region}"
  description              = "Lets Lake Formation give query engines access to the S3 table buckets."
  tags                     = var.tags
  trusted_services         = ["lakeformation.amazonaws.com"]
  trust_conditions         = local.lake_formation_trust
  managed_policy_arns      = var.s3_tables_catalog.lake_formation.managed_policy_arns
  permissions_boundary_arn = var.s3_tables_catalog.lake_formation.permissions_boundary_arn

  inline_policies = {
    use-table-buckets = { statements = local.lake_formation_statements }
  }
}

resource "aws_lakeformation_resource" "s3_tables" {
  count = local.lake_formation ? 1 : 0

  arn                    = local.s3_tables_arn
  role_arn               = local.lake_formation_role ? module.lake_formation_role[0].arn : var.s3_tables_catalog.lake_formation.role.arn
  with_federation        = true
  with_privileged_access = true

  depends_on = [module.lake_formation_role]
}
