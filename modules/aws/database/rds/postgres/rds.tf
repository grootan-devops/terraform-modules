resource "aws_db_instance" "this" {
  identifier               = local.identifier
  engine                   = "postgres"
  engine_version           = var.database.engine_version
  engine_lifecycle_support = local.engine_lifecycle_support
  instance_class           = var.database.instance_class
  license_model            = "postgresql-license"

  allocated_storage     = var.storage.allocated
  max_allocated_storage = var.storage.max_allocated
  storage_type          = var.storage.type
  iops                  = var.storage.iops
  storage_throughput    = var.storage.throughput
  dedicated_log_volume  = var.storage.dedicated_log_volume
  storage_encrypted     = true
  kms_key_id            = data.aws_kms_key.this.arn

  username                            = var.database.master_username
  manage_master_user_password         = true
  master_user_secret_kms_key_id       = data.aws_kms_key.this.arn
  db_name                             = var.database.db_name
  iam_database_authentication_enabled = var.database.iam_authentication

  port                   = var.network.port
  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [for group in data.aws_security_group.this : group.id]
  publicly_accessible    = false
  multi_az               = var.ha.multi_az
  availability_zone      = var.ha.availability_zone
  parameter_group_name   = aws_db_parameter_group.this.name

  backup_retention_period  = var.backup.retention_in_days
  backup_window            = var.backup.window
  copy_tags_to_snapshot    = true
  delete_automated_backups = var.protection.delete_automated_backups

  maintenance_window          = var.maintenance.window
  auto_minor_version_upgrade  = var.maintenance.auto_minor_version_upgrade
  allow_major_version_upgrade = var.maintenance.allow_major_version_upgrade
  apply_immediately           = var.maintenance.apply_immediately

  deletion_protection       = var.protection.deletion_protection
  skip_final_snapshot       = var.protection.skip_final_snapshot
  final_snapshot_identifier = local.final_snapshot_identifier

  enabled_cloudwatch_logs_exports       = var.logging.exports
  monitoring_interval                   = var.monitoring.enhanced_interval
  monitoring_role_arn                   = one([for role in module.monitoring_role : role.arn])
  performance_insights_enabled          = var.monitoring.performance_insights_enabled
  performance_insights_kms_key_id       = var.monitoring.performance_insights_enabled ? data.aws_kms_key.this.arn : null
  performance_insights_retention_period = var.monitoring.performance_insights_enabled ? var.monitoring.performance_insights_retention_in_days : null
  database_insights_mode                = var.monitoring.database_insights_mode

  tags = local.tags

  # RDS creates any missing export log group itself, unencrypted and with no retention. The module
  # log groups must exist first; on destroy the instance goes before them.
  depends_on = [module.log_group]

  lifecycle {
    precondition {
      condition     = var.ha.availability_zone == null || contains([for subnet in data.aws_subnet.this : subnet.availability_zone], var.ha.availability_zone)
      error_message = "ha.availability_zone ${coalesce(var.ha.availability_zone, "null")} is not an AZ of network.subnet_ids (${join(", ", sort(distinct([for subnet in data.aws_subnet.this : subnet.availability_zone])))}). Allowed: one of those AZs."
    }
  }
}

check "engine_version_pin" {
  assert {
    condition     = !(can(regex("\\.", var.database.engine_version)) && var.maintenance.auto_minor_version_upgrade)
    error_message = "database.engine_version ${var.database.engine_version} pins a minor version while maintenance.auto_minor_version_upgrade is true. After RDS upgrades the minor version, the next plan tries to go back to ${var.database.engine_version} and fails. Set engine_version to the major version only (${split(".", var.database.engine_version)[0]})."
  }
}
