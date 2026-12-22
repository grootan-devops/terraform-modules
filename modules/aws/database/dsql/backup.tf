# One daily rule and one selection of this cluster by ARN. AWS Backup fully manages Aurora DSQL, so
# recovery points are encrypted with the vault key (kms_key_arn), independent of the cluster key.
module "backup" {
  source = "../../storage/backup"
  count  = var.backup.create ? 1 : 0

  application = var.application
  environment = var.environment
  name        = var.name
  tags        = var.tags
  kms_key_arn = var.kms_key_arn

  permissions_boundary_arn = var.permissions_boundary_arn

  vault      = local.backup_vault
  plan       = { rules = local.backup_rules }
  selections = local.backup_selections
}
