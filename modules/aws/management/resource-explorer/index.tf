resource "aws_resourceexplorer2_index" "this" {
  count = var.index_type == null ? 0 : 1

  type = var.index_type
  tags = local.tags

  depends_on = [aws_resourceexplorer2_index.other_region]
}

resource "aws_resourceexplorer2_index" "other_region" {
  for_each = var.other_regions

  region = each.value
  type   = "LOCAL"
  tags   = local.tags

  lifecycle {
    precondition {
      condition     = each.value != data.aws_region.current.region
      error_message = "other_regions has ${each.value}, the Region of the provider. index_type creates that index. Leave it out."
    }
  }
}
