resource "aws_licensemanager_license_configuration" "this" {
  for_each = var.configurations

  name                     = each.key
  description              = each.value.description
  license_counting_type    = each.value.license_counting_type
  license_count            = each.value.license_count
  license_count_hard_limit = each.value.license_count_hard_limit
  license_rules            = length(each.value.license_rules) > 0 ? each.value.license_rules : null

  tags = merge(var.tags, each.value.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })
}
