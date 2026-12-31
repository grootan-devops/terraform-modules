resource "aws_licensemanager_license_configuration" "this" {
  for_each = var.licenses

  name                     = "${local.rendered_name}-${each.key}"
  description              = each.value.description
  license_counting_type    = each.value.counting_type
  license_count            = each.value.count
  license_count_hard_limit = each.value.hard_limit
  license_rules            = length(each.value.rules) > 0 ? [for rule, value in each.value.rules : "#${rule}=${value}"] : null
  tags                     = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_licensemanager_association" "this" {
  for_each = local.resources

  license_configuration_arn = aws_licensemanager_license_configuration.this[each.value.license].arn
  resource_arn              = each.value.arn
}
