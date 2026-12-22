resource "aws_securityhub_aggregator_v2" "this" {
  count = var.aggregator.create ? 1 : 0

  region_linking_mode = var.aggregator.region_linking_mode
  linked_regions      = length(var.aggregator.linked_regions) > 0 ? var.aggregator.linked_regions : null

  tags = merge(local.tags, { Name = "${local.rendered_name}-aggregator" })

  depends_on = [aws_securityhub_account_v2.this]
}
