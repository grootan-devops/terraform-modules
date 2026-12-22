resource "aws_elasticache_replication_group" "this" {
  replication_group_id = local.id
  description          = "Managed by Terraform: ${local.rendered_name}"

  engine               = "valkey"
  engine_version       = var.engine_version
  node_type            = var.node_type
  port                 = local.port
  parameter_group_name = aws_elasticache_parameter_group.this.name
  data_tiering_enabled = local.data_tiering
  durability           = var.durability

  cluster_mode               = var.topology.cluster_mode
  num_cache_clusters         = local.cluster_mode_enabled ? null : 1 + var.topology.replicas_per_shard
  num_node_groups            = local.cluster_mode_enabled ? var.topology.shards : null
  replicas_per_node_group    = local.cluster_mode_enabled ? var.topology.replicas_per_shard : null
  automatic_failover_enabled = local.cluster_mode_enabled || var.ha.multi_az
  multi_az_enabled           = var.ha.multi_az

  subnet_group_name  = aws_elasticache_subnet_group.this.name
  security_group_ids = concat([aws_security_group.this.id], var.network.additional_security_group_ids)
  network_type       = "ipv4"
  ip_discovery       = "ipv4"

  at_rest_encryption_enabled = true
  kms_key_id                 = data.aws_kms_key.this.arn
  transit_encryption_enabled = true
  transit_encryption_mode    = "required"
  user_group_ids             = [local.user_group_id]

  dynamic "log_delivery_configuration" {
    for_each = local.log_types

    content {
      destination      = module.log_group[log_delivery_configuration.key].name
      destination_type = "cloudwatch-logs"
      log_format       = var.logging.log_format
      log_type         = log_delivery_configuration.value
    }
  }

  notification_topic_arn = var.notification_topic_arn

  snapshot_retention_limit  = var.backup.retention_days
  snapshot_window           = var.backup.window
  final_snapshot_identifier = var.backup.final_snapshot ? coalesce(var.backup.final_snapshot_name, "${local.id}-final") : null
  snapshot_name             = var.backup.restore_snapshot_name

  maintenance_window         = var.maintenance.window
  auto_minor_version_upgrade = var.maintenance.auto_minor_version_upgrade
  apply_immediately          = var.maintenance.apply_immediately

  tags = local.tags

  # The log groups and their delivery resource policies exist before ElastiCache starts delivering.
  depends_on = [module.log_group]

  lifecycle {
    precondition {
      condition     = alltrue([for subnet in values(data.aws_subnet.this) : subnet.vpc_id == var.network.vpc_id])
      error_message = "Every network.subnet_ids entry must be in network.vpc_id ${var.network.vpc_id}. Subnets elsewhere: ${jsonencode([for subnet in values(data.aws_subnet.this) : "${subnet.id} (${subnet.vpc_id})" if subnet.vpc_id != var.network.vpc_id])}."
    }

    precondition {
      condition     = !var.ha.multi_az || length(distinct([for subnet in values(data.aws_subnet.this) : subnet.availability_zone])) >= 2
      error_message = "ha.multi_az = true needs network.subnet_ids in at least 2 Availability Zones. Got ${jsonencode(distinct([for subnet in values(data.aws_subnet.this) : subnet.availability_zone]))}."
    }

    # ElastiCache publishes only to a topic in the cache's account and Region.
    precondition {
      condition     = var.notification_topic_arn == null ? true : split(":", var.notification_topic_arn)[1] == data.aws_partition.current.partition && split(":", var.notification_topic_arn)[3] == data.aws_region.current.region && split(":", var.notification_topic_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "notification_topic_arn ${coalesce(var.notification_topic_arn, "null")} must be in partition ${data.aws_partition.current.partition}, Region ${data.aws_region.current.region} and account ${data.aws_caller_identity.current.account_id}, where the cache is created."
    }
  }
}
