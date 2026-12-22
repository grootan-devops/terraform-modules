# Always present so Terraform owns the state; destroying it sets DISABLED.
resource "aws_efs_backup_policy" "this" {
  file_system_id = aws_efs_file_system.this.id

  backup_policy {
    status = var.backup.enabled ? "ENABLED" : "DISABLED"
  }
}
