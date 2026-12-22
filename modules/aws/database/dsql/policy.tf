resource "aws_dsql_cluster_policy" "this" {
  for_each = var.access.public_endpoint_allowed ? toset([]) : toset(["this"])

  identifier = aws_dsql_cluster.this.identifier
  policy     = local.policy
}
