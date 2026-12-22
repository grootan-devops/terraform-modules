resource "aws_evidently_segment" "this" {
  for_each = var.segments

  name        = each.key
  description = each.value.description
  pattern     = each.value.pattern
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
