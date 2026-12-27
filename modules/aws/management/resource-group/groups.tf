resource "aws_resourcegroups_group" "this" {
  for_each = var.groups

  name        = "${local.rendered_name}-${each.key}"
  description = each.value.description
  tags        = merge(var.tags, local.governance_tags, { Name = substr("${local.rendered_name}-${each.key}", 0, 256) })

  dynamic "resource_query" {
    for_each = length(each.value.match_tags) > 0 ? [each.value] : []

    content {
      type = "TAG_FILTERS_1_0"
      query = jsonencode({
        ResourceTypeFilters = sort(resource_query.value.resource_types)
        TagFilters          = [for tag, values in resource_query.value.match_tags : { Key = tag, Values = values }]
      })
    }
  }

  dynamic "configuration" {
    for_each = each.value.configuration

    content {
      type = configuration.key

      dynamic "parameters" {
        for_each = configuration.value

        content {
          name   = parameters.key
          values = parameters.value
        }
      }
    }
  }
}

resource "aws_resourcegroups_resource" "this" {
  for_each = local.resources

  group_arn    = aws_resourcegroups_group.this[each.value.group].arn
  resource_arn = each.value.arn
}
