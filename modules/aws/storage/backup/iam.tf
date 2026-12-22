module "role" {
  source   = "../../security/iam/role"
  for_each = local.create_role ? toset(["this"]) : toset([])

  application = var.application
  environment = var.environment
  name        = "${var.name}-backup"
  description = "AWS Backup service role for vault ${local.backup_name}."
  tags        = var.tags

  trusted_services         = ["backup.amazonaws.com"]
  managed_policy_arns      = values(local.role_managed_policy_arns)
  inline_policies          = { kms = { json = local.role_kms_policy } }
  permissions_boundary_arn = var.permissions_boundary_arn
}
