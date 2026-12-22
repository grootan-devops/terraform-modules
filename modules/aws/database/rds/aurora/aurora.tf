resource "aws_rds_cluster" "this" {
  cluster_identifier = local.cluster_identifier
  engine             = var.database.engine
  engine_mode        = "provisioned"
  engine_version     = var.database.engine_version
  database_name      = var.database.database_name
  port               = var.database.port

  # existing joins the caller's global cluster at create; create builds the global cluster from this
  # cluster (aws_rds_global_cluster.source_db_cluster_identifier), so the argument stays null here.
  global_cluster_identifier = var.global.cluster == "existing" ? var.global.identifier : null

  master_username               = var.master_user.username
  manage_master_user_password   = var.master_user.manage_password ? true : null
  master_user_secret_kms_key_id = var.master_user.manage_password ? data.aws_kms_key.this.arn : null
  master_password_wo            = var.master_password_wo
  master_password_wo_version    = var.master_user.password_wo_version

  # Referencing the checked key orders the inline key check before the cluster.
  storage_encrypted = true
  kms_key_id        = data.aws_kms_key.this.arn
  storage_type      = var.capacity.storage_type

  dynamic "serverlessv2_scaling_configuration" {
    for_each = local.is_serverless ? [var.capacity.serverless] : []

    content {
      min_capacity             = serverlessv2_scaling_configuration.value.min_acu
      max_capacity             = serverlessv2_scaling_configuration.value.max_acu
      seconds_until_auto_pause = serverlessv2_scaling_configuration.value.seconds_until_auto_pause
    }
  }

  db_subnet_group_name = aws_db_subnet_group.this.name
  # Read through the checked lookups so the security group checks run before the cluster.
  vpc_security_group_ids          = [for group in values(data.aws_security_group.this) : group.id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.this.name

  backup_retention_period   = var.backup.retention_days
  preferred_backup_window   = var.backup.preferred_window
  copy_tags_to_snapshot     = var.backup.copy_tags_to_snapshot
  skip_final_snapshot       = var.backup.skip_final_snapshot
  final_snapshot_identifier = var.backup.skip_final_snapshot ? null : "${local.cluster_identifier}-final"
  delete_automated_backups  = !var.backup.retain_automated_backups
  deletion_protection       = var.protection.deletion_protection

  preferred_maintenance_window = var.maintenance.preferred_window
  auto_minor_version_upgrade   = var.maintenance.auto_minor_version_upgrade
  allow_major_version_upgrade  = var.maintenance.allow_major_version_upgrade
  apply_immediately            = var.maintenance.apply_immediately

  # The export list is the key set of the log group module, so each group exists before the cluster
  # exports to it; AWS would otherwise create it unencrypted with no expiry.
  enabled_cloudwatch_logs_exports     = keys(module.log_group)
  iam_database_authentication_enabled = var.access.iam_auth_enabled

  # Monitoring and insights sit on the cluster so instances added by Auto Scaling inherit them.
  monitoring_interval                   = local.monitoring_interval
  monitoring_role_arn                   = local.monitoring_role_arn
  performance_insights_enabled          = var.monitoring.insights.enabled
  performance_insights_kms_key_id       = var.monitoring.insights.enabled ? data.aws_kms_key.this.arn : null
  performance_insights_retention_period = var.monitoring.insights.enabled ? var.monitoring.insights.retention_days : null
  database_insights_mode                = var.monitoring.insights.mode

  tags = local.tags

  lifecycle {
    # global.cluster = create attaches this cluster to the global cluster it creates, and AWS then
    # reports the identifier; joining or leaving later must not replace the cluster. After a global
    # switchover AWS sets replication_source_identifier on this cluster; clearing it would promote
    # the cluster out of the global database (provider docs), so it is ignored too.
    ignore_changes = [global_cluster_identifier, replication_source_identifier]

    # V9 (password part): master_password_wo is ephemeral, so the check lives here.
    precondition {
      condition     = var.master_user.manage_password ? var.master_password_wo == null : var.master_password_wo != null
      error_message = "master_user.manage_password is ${var.master_user.manage_password} and master_password_wo is ${var.master_user.manage_password ? "set" : "null"}. Allowed: manage_password = true with master_password_wo null (RDS manages the password), or manage_password = false with master_password_wo set."
    }
  }
}

resource "aws_rds_cluster_instance" "this" {
  for_each = local.instances

  identifier           = each.value.identifier
  cluster_identifier   = aws_rds_cluster.this.id
  engine               = aws_rds_cluster.this.engine
  engine_version       = aws_rds_cluster.this.engine_version
  instance_class       = var.capacity.instance_class
  promotion_tier       = each.value.promotion_tier
  availability_zone    = each.value.availability_zone
  db_subnet_group_name = aws_rds_cluster.this.db_subnet_group_name
  publicly_accessible  = false

  auto_minor_version_upgrade   = var.maintenance.auto_minor_version_upgrade
  apply_immediately            = var.maintenance.apply_immediately
  preferred_maintenance_window = var.maintenance.preferred_window
  copy_tags_to_snapshot        = var.backup.copy_tags_to_snapshot

  # The provider defaults the instance interval to 0 and reads back the cluster value, so the
  # instance repeats the cluster setting to avoid a perpetual diff.
  monitoring_interval = local.monitoring_interval
  monitoring_role_arn = local.monitoring_role_arn

  tags = merge(local.tags, { Name = each.value.identifier })

  lifecycle {
    # availability_zone is ForceNew and the round-robin index moves when network.subnets gains or
    # loses an AZ. The AZ is chosen once, at create; later subnet changes never replace an instance.
    ignore_changes = [availability_zone]
  }
}
