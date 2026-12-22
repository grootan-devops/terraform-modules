# Removing the index stops search in this Region and removes its views. Only one Region per account
# may hold the AGGREGATOR index.
resource "aws_resourceexplorer2_index" "this" {
  type = var.index.type

  tags = local.tags
}
