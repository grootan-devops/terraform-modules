resource "aws_detective_graph" "this" {
  count = var.enabled ? 1 : 0

  tags = merge(var.tags, local.governance_tags)
}
