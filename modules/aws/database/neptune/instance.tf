resource "aws_neptune_cluster_instance" "this" {
  for_each = local.instances

  identifier         = each.value.identifier
  cluster_identifier = aws_neptune_cluster.this.id
  engine             = aws_neptune_cluster.this.engine
  # The orderable lookup runs only for provisioned classes; reading it here orders its checks first.
  instance_class            = local.is_serverless ? var.capacity.instance_class : data.aws_neptune_orderable_db_instance.this[0].instance_class
  promotion_tier            = each.value.promotion_tier
  availability_zone         = each.value.availability_zone
  neptune_subnet_group_name = aws_neptune_cluster.this.neptune_subnet_group_name
  publicly_accessible       = false

  auto_minor_version_upgrade   = var.maintenance.auto_minor_version_upgrade
  apply_immediately            = var.maintenance.apply_immediately
  preferred_maintenance_window = var.maintenance.preferred_window

  tags = merge(local.tags, { Name = each.value.identifier })

  lifecycle {
    # availability_zone is ForceNew and the round-robin index moves when network.subnets gains or
    # loses an AZ. The AZ is chosen once, at create; later subnet changes never replace an instance.
    ignore_changes = [availability_zone]
  }
}
