resource "aws_batch_scheduling_policy" "this" {
  for_each = var.scheduling_policies

  name = "${local.rendered_name}-${each.key}"

  fair_share_policy {
    share_decay_seconds = each.value.share_decay_seconds

    dynamic "share_distribution" {
      for_each = each.value.share_distribution
      content {
        share_identifier = share_distribution.value.share_identifier
        weight_factor    = share_distribution.value.weight_factor
      }
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
