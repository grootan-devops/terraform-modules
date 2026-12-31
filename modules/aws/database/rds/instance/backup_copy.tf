resource "aws_db_instance_automated_backups_replication" "this" {
  count = var.backup_copy == null ? 0 : 1

  region                 = var.backup_copy.region
  source_db_instance_arn = aws_db_instance.this.arn
  kms_key_id             = var.backup_copy.kms_key_arn
  retention_period       = var.backup_copy.retention_days

  depends_on = [aws_db_instance.replica, data.aws_kms_key.this]

  lifecycle {
    precondition {
      condition     = var.backup_copy.region != data.aws_region.current.region
      error_message = "backup_copy.region must be another Region than ${data.aws_region.current.region}, where the database is."
    }
  }
}
