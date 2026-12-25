resource "aws_elasticache_global_replication_group" "this" {
  count = local.global_first ? 1 : 0

  global_replication_group_id_suffix   = local.cluster_name
  global_replication_group_description = local.description
  primary_replication_group_id         = aws_elasticache_replication_group.this[0].id
  engine                               = var.engine
  engine_version                       = var.engine_version
  cache_node_type                      = var.node_type
  num_node_groups                      = local.sharded ? local.shards : null
  automatic_failover_enabled           = local.sharded || local.replicas > 0
  parameter_group_name                 = aws_elasticache_parameter_group.this[0].name
  tags                                 = local.tags

  lifecycle {
    ignore_changes = [primary_replication_group_id]
  }
}
