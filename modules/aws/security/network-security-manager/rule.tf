resource "aws_networksecuritymanager_rule" "this" {
  for_each = var.rules

  name          = local.names.rules[each.key]
  description   = each.value.description
  firewall_type = each.value.firewall_type
  type          = each.value.type
  configuration = each.value.configuration
  tags          = merge(var.tags, local.governance_tags, { Name = local.names.rules[each.key] })
}
