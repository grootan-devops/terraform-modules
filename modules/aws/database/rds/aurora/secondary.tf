resource "aws_db_subnet_group" "secondary" {
  provider = aws.secondary
  for_each = local.secondaries

  region      = each.key
  name        = local.secondary_identifiers[each.key]
  description = "Subnets of Aurora secondary cluster ${local.secondary_identifiers[each.key]}"
  subnet_ids  = values(each.value.network.subnets)
  tags        = merge(local.tags, { Name = local.secondary_identifiers[each.key] })

  lifecycle {
    precondition {
      condition     = length(distinct([for key, subnet in data.aws_subnet.secondary : subnet.vpc_id if local.secondary_subnets[key].region == each.key])) == 1
      error_message = "global.secondaries[${each.key}].network.subnets span VPCs ${jsonencode(distinct([for key, subnet in data.aws_subnet.secondary : subnet.vpc_id if local.secondary_subnets[key].region == each.key]))}. Allowed: subnets of one VPC."
    }
    precondition {
      condition     = length(local.secondary_availability_zones[each.key]) >= 2
      error_message = "global.secondaries[${each.key}].network.subnets cover Availability Zones ${jsonencode(local.secondary_availability_zones[each.key])}. Allowed: subnets in at least two Availability Zones (DBSubnetGroupDoesNotCoverEnoughAZs)."
    }
  }
}

# Parameter groups are Regional: each secondary gets the primary's family, TLS enforcement and
# parameters, so a switchover keeps the same settings.
resource "aws_rds_cluster_parameter_group" "secondary" {
  provider = aws.secondary
  for_each = local.secondaries

  region      = each.key
  name        = "${local.secondary_identifiers[each.key]}-${local.parameter_group_suffix}"
  family      = data.aws_rds_engine_version.this.parameter_group_family
  description = "Cluster parameters of Aurora secondary cluster ${local.secondary_identifiers[each.key]}, managed by Terraform"
  tags        = merge(local.tags, { Name = local.secondary_identifiers[each.key] })

  dynamic "parameter" {
    for_each = local.parameters

    content {
      name         = parameter.key
      value        = parameter.value.value
      apply_method = parameter.value.apply_method
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

# The log-group module has no Region input, so the secondary log groups are created here with the
# same settings: the secondary's key, logging.retention_in_days and STANDARD class.
resource "aws_cloudwatch_log_group" "secondary" {
  provider = aws.secondary
  for_each = local.secondary_log_groups

  region            = each.value.region
  name              = each.value.name
  kms_key_id        = data.aws_kms_key.secondary[each.value.region].arn
  retention_in_days = var.logging.retention_in_days
  log_group_class   = "STANDARD"
  tags              = merge(local.tags, { Name = "${local.secondary_identifiers[each.value.region]}-${each.value.type}" })
}

resource "aws_rds_cluster" "secondary" {
  provider = aws.secondary
  for_each = local.secondaries

  region                    = each.key
  cluster_identifier        = local.secondary_identifiers[each.key]
  engine                    = var.database.engine
  engine_mode               = "provisioned"
  engine_version            = data.aws_rds_engine_version.secondary[each.key].version_actual
  port                      = var.database.port
  global_cluster_identifier = local.global_cluster_id
  # AWS: for an encrypted secondary, the source Region is the primary's Region.
  source_region = data.aws_region.current.region

  # No master user, password or database name: a secondary takes them from the primary.
  storage_encrypted = true
  kms_key_id        = data.aws_kms_key.secondary[each.key].arn
  storage_type      = var.capacity.storage_type

  dynamic "serverlessv2_scaling_configuration" {
    for_each = local.is_serverless ? [var.capacity.serverless] : []

    content {
      min_capacity             = serverlessv2_scaling_configuration.value.min_acu
      max_capacity             = serverlessv2_scaling_configuration.value.max_acu
      seconds_until_auto_pause = serverlessv2_scaling_configuration.value.seconds_until_auto_pause
    }
  }

  db_subnet_group_name            = aws_db_subnet_group.secondary[each.key].name
  vpc_security_group_ids          = [for key, group in data.aws_security_group.secondary : group.id if local.secondary_security_groups[key].region == each.key]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.secondary[each.key].name

  backup_retention_period   = var.backup.retention_days
  preferred_backup_window   = var.backup.preferred_window
  copy_tags_to_snapshot     = var.backup.copy_tags_to_snapshot
  skip_final_snapshot       = var.backup.skip_final_snapshot
  final_snapshot_identifier = var.backup.skip_final_snapshot ? null : "${local.secondary_identifiers[each.key]}-final"
  delete_automated_backups  = !var.backup.retain_automated_backups
  deletion_protection       = local.secondary_deletion_protection[each.key]

  preferred_maintenance_window = var.maintenance.preferred_window
  auto_minor_version_upgrade   = var.maintenance.auto_minor_version_upgrade
  allow_major_version_upgrade  = var.maintenance.allow_major_version_upgrade
  apply_immediately            = var.maintenance.apply_immediately

  # Built from the log group resources, so each group exists before the cluster exports to it.
  enabled_cloudwatch_logs_exports     = [for key, group in aws_cloudwatch_log_group.secondary : local.secondary_log_groups[key].type if local.secondary_log_groups[key].region == each.key]
  iam_database_authentication_enabled = var.access.iam_auth_enabled

  # The Enhanced Monitoring role is global (IAM), so the primary's role serves every Region.
  monitoring_interval                   = local.monitoring_interval
  monitoring_role_arn                   = local.monitoring_role_arn
  performance_insights_enabled          = var.monitoring.insights.enabled
  performance_insights_kms_key_id       = var.monitoring.insights.enabled ? data.aws_kms_key.secondary[each.key].arn : null
  performance_insights_retention_period = var.monitoring.insights.enabled ? var.monitoring.insights.retention_days : null
  database_insights_mode                = var.monitoring.insights.mode

  tags = merge(local.tags, { Name = local.secondary_identifiers[each.key] })

  lifecycle {
    # AWS sets replication_source_identifier on a global secondary (provider docs). Engine upgrades
    # of a global database run on the global cluster (modify-global-cluster), never per secondary.
    ignore_changes = [replication_source_identifier, engine_version]
  }

  # A secondary can join only once the primary has its writer instance, and only after the
  # aws.secondary account check.
  depends_on = [aws_rds_cluster_instance.this, data.aws_caller_identity.secondary]
}

resource "aws_rds_cluster_instance" "secondary" {
  provider = aws.secondary
  for_each = local.secondary_instances

  region               = each.value.region
  identifier           = each.value.identifier
  cluster_identifier   = aws_rds_cluster.secondary[each.value.region].id
  engine               = aws_rds_cluster.secondary[each.value.region].engine
  engine_version       = aws_rds_cluster.secondary[each.value.region].engine_version
  instance_class       = var.capacity.instance_class
  promotion_tier       = each.value.promotion_tier
  availability_zone    = each.value.availability_zone
  db_subnet_group_name = aws_rds_cluster.secondary[each.value.region].db_subnet_group_name
  publicly_accessible  = false

  auto_minor_version_upgrade   = var.maintenance.auto_minor_version_upgrade
  apply_immediately            = var.maintenance.apply_immediately
  preferred_maintenance_window = var.maintenance.preferred_window
  copy_tags_to_snapshot        = var.backup.copy_tags_to_snapshot

  monitoring_interval = local.monitoring_interval
  monitoring_role_arn = local.monitoring_role_arn

  tags = merge(local.tags, { Name = each.value.identifier })

  lifecycle {
    # Same reasons as the primary instances (AZ fixed at create) and the secondary cluster (version).
    ignore_changes = [availability_zone, engine_version]
  }
}
