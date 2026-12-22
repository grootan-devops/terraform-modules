resource "aws_evidently_feature" "this" {
  for_each = var.features

  project             = aws_evidently_project.this.name
  name                = each.key
  description         = each.value.description
  default_variation   = each.value.default_variation
  evaluation_strategy = each.value.evaluation_strategy
  entity_overrides    = length(each.value.entity_overrides) > 0 ? each.value.entity_overrides : null
  tags                = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "variations" {
    for_each = each.value.variations
    content {
      name = variations.key
      value {
        bool_value   = variations.value.bool_value
        long_value   = variations.value.long_value
        double_value = variations.value.double_value
        string_value = variations.value.string_value
      }
    }
  }
}
