resource "aws_neptune_cluster" "this" {
  cluster_identifier = local.cluster_identifier
  engine             = "neptune"
  engine_version     = var.database.engine_version
  port               = var.database.port

  # Referencing the checked key orders the inline key check before the cluster.
  storage_encrypted = true
  kms_key_arn       = data.aws_kms_key.this.arn
  storage_type      = "standard"

  dynamic "serverless_v2_scaling_configuration" {
    for_each = local.is_serverless ? [local.serverless] : []

    content {
      min_capacity = serverless_v2_scaling_configuration.value.min_capacity
      max_capacity = serverless_v2_scaling_configuration.value.max_capacity
    }
  }

  neptune_subnet_group_name = aws_neptune_subnet_group.this.name
  # Read through the checked lookups so the security group checks run before the cluster.
  vpc_security_group_ids               = [for group in values(data.aws_security_group.this) : group.id]
  neptune_cluster_parameter_group_name = aws_neptune_cluster_parameter_group.this.name

  iam_database_authentication_enabled = var.access.iam_database_authentication
  iam_roles                           = values(var.associated_roles)

  # The export list is read from the log group names (/aws/neptune/<id>/<type>), so each group exists
  # before the cluster exports to it; Neptune would otherwise create it with no expiry.
  enable_cloudwatch_logs_exports = [for log_group in values(module.log_group) : split("/", log_group.name)[4]]

  backup_retention_period   = var.backup.retention_days
  preferred_backup_window   = var.backup.preferred_window
  copy_tags_to_snapshot     = var.backup.copy_tags_to_snapshot
  skip_final_snapshot       = var.backup.skip_final_snapshot
  final_snapshot_identifier = var.backup.skip_final_snapshot ? null : "${local.cluster_identifier}-final"
  deletion_protection       = var.protection.deletion_protection

  preferred_maintenance_window = var.maintenance.preferred_window
  allow_major_version_upgrade  = var.maintenance.allow_major_version_upgrade
  apply_immediately            = var.maintenance.apply_immediately

  tags = local.tags
}
