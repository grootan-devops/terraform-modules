# One daily rule and one selection of this cluster by ARN. AWS Backup takes a composite recovery
# point (cluster state plus CSI persistent volumes); the cluster-state child is encrypted with the
# vault key (kms_key_arn).
module "backup" {
  source = "../../../storage/backup"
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
