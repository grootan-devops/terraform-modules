resource "aws_networksecuritymanager_template" "this" {
  for_each = var.templates

  name          = local.names.templates[each.key]
  description   = each.value.description
  firewall_type = each.value.firewall_type
  rule_arns     = [for key in sort(tolist(each.value.rule_keys)) : aws_networksecuritymanager_rule.this[key].arn if contains(keys(var.rules), key)]
  tags          = merge(var.tags, local.governance_tags, { Name = local.names.templates[each.key] })

  lifecycle {
    precondition {
      condition     = alltrue([for key in each.value.rule_keys : contains(keys(var.rules), key)])
      error_message = "Template ${each.key} lists rule keys ${jsonencode(tolist(each.value.rule_keys))}, but rules has ${jsonencode(keys(var.rules))}. Every rule key must be a key of rules."
    }
  }
}
