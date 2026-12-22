resource "aws_resourceexplorer2_view" "this" {
  for_each = var.views

  name         = each.key
  default_view = each.value.default_view
  scope        = each.value.scope

  dynamic "filters" {
    for_each = each.value.filters == null ? [] : [each.value.filters]

    content {
      filter_string = filters.value
    }
  }

  dynamic "included_property" {
    for_each = each.value.included_properties

    content {
      name = included_property.value
    }
  }

  tags = merge(var.tags, each.value.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [aws_resourceexplorer2_index.this]
}
