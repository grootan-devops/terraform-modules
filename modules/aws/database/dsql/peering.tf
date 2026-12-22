resource "aws_dsql_cluster_peering" "this" {
  for_each = var.multi_region == null ? {} : length(var.multi_region.peer_cluster_arns) == 0 ? {} : { this = var.multi_region }

  identifier     = aws_dsql_cluster.this.identifier
  clusters       = each.value.peer_cluster_arns
  witness_region = each.value.witness_region

  lifecycle {
    precondition {
      condition     = alltrue([for arn in each.value.peer_cluster_arns : split(":", arn)[3] != data.aws_region.current.region])
      error_message = "multi_region.peer_cluster_arns ${jsonencode(each.value.peer_cluster_arns)} names a cluster in ${data.aws_region.current.region}, the Region of this cluster. Allowed: a peer cluster in another Region."
    }
    precondition {
      condition     = alltrue([for arn in each.value.peer_cluster_arns : split(":", arn)[3] != each.value.witness_region])
      error_message = "multi_region.peer_cluster_arns ${jsonencode(each.value.peer_cluster_arns)} names a cluster in the witness Region ${each.value.witness_region}. Allowed: a peer cluster in a Region other than the witness Region and ${data.aws_region.current.region}."
    }
  }
}
