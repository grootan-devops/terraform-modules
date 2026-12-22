# One daily rule and one tag-based selection: every volume the launch template creates carries
# Backup = <rendered_name>. EBS recovery points keep the volume encryption (kms_key_arn).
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
