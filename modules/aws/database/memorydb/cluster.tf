resource "aws_memorydb_cluster" "this" {
  name        = local.id
  description = "Managed by Terraform: ${local.rendered_name}"

  engine                 = "valkey"
  engine_version         = var.cluster.engine_version
  node_type              = var.cluster.node_type
  data_tiering           = local.data_tiering
  port                   = local.port
  parameter_group_name   = aws_memorydb_parameter_group.this.name
  num_shards             = var.topology.shards
  num_replicas_per_shard = var.topology.replicas_per_shard

  subnet_group_name  = aws_memorydb_subnet_group.this.name
  security_group_ids = concat([aws_security_group.this.id], var.network.additional_security_group_ids)
  network_type       = "ipv4"

  tls_enabled = true
  kms_key_arn = data.aws_kms_key.this.arn
  acl_name    = local.acl_name

  sns_topic_arn = var.notification_topic_arn

  snapshot_retention_limit = var.backup.retention_days
  snapshot_window          = var.backup.window
  final_snapshot_name      = var.backup.final_snapshot ? coalesce(var.backup.final_snapshot_name, "${local.id}-final") : null
  snapshot_name            = one(data.aws_memorydb_snapshot.restore[*].name)

  maintenance_window         = var.maintenance.window
  auto_minor_version_upgrade = var.maintenance.auto_minor_version_upgrade

  multi_region_cluster_name = var.multi_region.cluster_name

  tags = local.tags

  lifecycle {
    precondition {
      condition     = alltrue([for subnet in values(data.aws_subnet.this) : subnet.vpc_id == var.network.vpc_id])
      error_message = "Every network.subnet_ids entry must be in network.vpc_id ${var.network.vpc_id}. Subnets elsewhere: ${jsonencode([for subnet in values(data.aws_subnet.this) : "${subnet.id} (${subnet.vpc_id})" if subnet.vpc_id != var.network.vpc_id])}."
    }

    precondition {
      condition     = !var.ha.multi_az || length(distinct([for subnet in values(data.aws_subnet.this) : subnet.availability_zone])) >= 2
      error_message = "ha.multi_az = true needs network.subnet_ids in at least 2 Availability Zones. Got ${jsonencode(distinct([for subnet in values(data.aws_subnet.this) : subnet.availability_zone]))}."
    }

    # AWS: the topic must belong to the cluster's account. Region and partition are checked as a
    # precaution (not stated by AWS).
    precondition {
      condition     = var.notification_topic_arn == null ? true : split(":", var.notification_topic_arn)[1] == data.aws_partition.current.partition && split(":", var.notification_topic_arn)[3] == data.aws_region.current.region && split(":", var.notification_topic_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "notification_topic_arn ${coalesce(var.notification_topic_arn, "null")} must be in partition ${data.aws_partition.current.partition}, Region ${data.aws_region.current.region} and account ${data.aws_caller_identity.current.account_id}, where the cluster is created."
    }
  }
}
