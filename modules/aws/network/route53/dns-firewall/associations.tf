resource "aws_route53_resolver_firewall_config" "this" {
  for_each = var.fail_mode

  resource_id        = each.value.vpc_id
  firewall_fail_open = each.value.mode == "open" ? "ENABLED" : "DISABLED"
}

resource "aws_route53_resolver_firewall_rule_group_association" "this" {
  for_each = var.associations

  name                   = "${local.rendered_name}-${each.key}"
  vpc_id                 = each.value.vpc_id
  priority               = each.value.priority
  firewall_rule_group_id = each.value.rule_group != null ? aws_route53_resolver_firewall_rule_group.this[each.value.rule_group].id : each.value.rule_group_id
  mutation_protection    = each.value.mutation_protection ? "ENABLED" : "DISABLED"
  tags                   = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [
    aws_route53_resolver_firewall_config.this,
    aws_route53_resolver_firewall_rule.this,
  ]
}
