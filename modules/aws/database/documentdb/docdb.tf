resource "aws_docdb_cluster" "this" {
  cluster_identifier = local.cluster_identifier
  engine             = "docdb"
  # Read through the checked lookup so the engine version checks run before the cluster.
  engine_version              = data.aws_docdb_engine_version.this.version
  allow_major_version_upgrade = false
  port                        = var.network.port

  master_username    = var.master_username
  master_password_wo = var.master_password
  # The provider pairs the version with the write-only password (RequiredWith both ways). A restore
  # sends no password, so it sends no version either.
  master_password_wo_version = var.restore == null ? var.master_password_version : null
  snapshot_identifier        = var.restore == null ? null : var.restore.snapshot_identifier

  # Referencing the checked key orders the inline key check before the cluster.
  storage_encrypted = true
  kms_key_id        = data.aws_kms_key.this.arn

  db_subnet_group_name            = aws_docdb_subnet_group.this.name
  db_cluster_parameter_group_name = aws_docdb_cluster_parameter_group.this.name
  vpc_security_group_ids          = [aws_security_group.this.id]
  enabled_cloudwatch_logs_exports = sort(var.logging.exports)

  backup_retention_period      = var.backup.retention_days
  preferred_backup_window      = var.backup.preferred_window
  preferred_maintenance_window = var.maintenance.preferred_window
  apply_immediately            = var.maintenance.apply_immediately

  deletion_protection       = var.deletion.protection
  skip_final_snapshot       = !var.deletion.final_snapshot
  final_snapshot_identifier = var.deletion.final_snapshot ? "${local.cluster_identifier}-final" : null

  tags = local.tags

  # The log groups exist, encrypted and with retention, before DocumentDB exports to them; otherwise
  # DocumentDB creates them unencrypted and never-expiring.
  depends_on = [module.log_group]

  lifecycle {
    # AWS assigns three Availability Zones and availability_zones is ForceNew; leaving it unset would
    # still plan a replacement when the read-back value differs.
    ignore_changes = [availability_zones]
  }
}
