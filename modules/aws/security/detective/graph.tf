resource "aws_detective_graph" "this" {
  count = var.graph.create ? 1 : 0

  tags = local.tags
}
