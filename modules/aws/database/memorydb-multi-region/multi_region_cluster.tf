resource "aws_memorydb_multi_region_cluster" "this" {
  provider = aws.primary

  multi_region_cluster_name_suffix  = local.multi_region_suffix
  node_type                         = var.cluster.node_type
  engine                            = "valkey"
  engine_version                    = var.cluster.engine_version
  num_shards                        = var.cluster.num_shards
  description                       = var.cluster.description
  multi_region_parameter_group_name = var.cluster.multi_region_parameter_group_name
  update_strategy                   = var.cluster.update_strategy
  tls_enabled                       = true
  tags                              = local.tags

  lifecycle {
    precondition {
      condition     = length(local.multi_region_suffix) >= 1 && length(local.multi_region_suffix) <= 40
      error_message = "The multi-Region cluster name suffix \"${local.multi_region_suffix}\" is ${length(local.multi_region_suffix)} characters. Allowed: 1 to 40. Set multi_region_cluster_name_suffix."
    }
    precondition {
      condition     = data.aws_region.primary.region != data.aws_region.replica.region
      error_message = "The primary and replica provider aliases resolve to the same Region (${data.aws_region.primary.region}). A multi-Region cluster needs two Regions."
    }
  }
}
