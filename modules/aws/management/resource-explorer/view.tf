resource "terraform_data" "scope" {
  for_each = var.views

  input = each.value.scope
}

resource "aws_resourceexplorer2_view" "this" {
  for_each = var.views

  name         = "${local.rendered_name}-${each.key}"
  default_view = each.value.default
  scope        = each.value.scope
  tags         = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "filters" {
    for_each = each.value.filter == null ? [] : [each.value.filter]

    content {
      filter_string = filters.value
    }
  }

  dynamic "included_property" {
    for_each = each.value.include_tags ? ["tags"] : []

    content {
      name = included_property.value
    }
  }

  lifecycle {
    replace_triggered_by = [terraform_data.scope[each.key]]
  }

  depends_on = [aws_resourceexplorer2_index.this]
}
