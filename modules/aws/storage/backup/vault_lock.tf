resource "aws_backup_vault_lock_configuration" "this" {
  # Keyed like the vault; a variable validation allows the lock only with vault.create = true.
  for_each = var.vault_lock.create ? aws_backup_vault.this : {}

  backup_vault_name = each.value.name

  # A grace period makes the lock a compliance lock; without one it is a governance lock.
  changeable_for_days = var.vault_lock.mode == "compliance" ? var.vault_lock.grace_period_days : null
  min_retention_days  = var.vault_lock.min_retention_days
  max_retention_days  = var.vault_lock.max_retention_days
}
