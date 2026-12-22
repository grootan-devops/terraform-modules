resource "aws_opensearchserverless_collection_group" "this" {
  for_each = var.collection_group.create ? { this = local.rendered_name } : {}

  name             = each.value
  description      = var.collection_group.description
  generation       = "NEXTGEN"
  standby_replicas = "ENABLED"

  capacity_limits = [{
    min_indexing_capacity_in_ocu = local.capacity.min_indexing_ocu
    max_indexing_capacity_in_ocu = local.capacity.max_indexing_ocu
    min_search_capacity_in_ocu   = local.capacity.min_search_ocu
    max_search_capacity_in_ocu   = local.capacity.max_search_ocu
  }]

  tags = local.tags
}
