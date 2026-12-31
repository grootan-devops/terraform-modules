resource "aws_route53_resolver_rule" "this" {
  for_each = var.rules

  name                 = "${local.rendered_name}-${each.key}"
  domain_name          = each.value.domain_name
  rule_type            = each.value.type
  resolver_endpoint_id = each.value.endpoint == null ? each.value.endpoint_id : aws_route53_resolver_endpoint.this[each.value.endpoint].id
  tags                 = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "target_ip" {
    for_each = each.value.targets

    content {
      ip       = target_ip.value.ip
      ipv6     = target_ip.value.ipv6
      port     = coalesce(target_ip.value.port, target_ip.value.protocol == "Do53" ? 53 : 443)
      protocol = target_ip.value.protocol
    }
  }
}

resource "aws_route53_resolver_rule_association" "this" {
  for_each = local.rule_vpcs

  name             = "${local.rendered_name}-${replace(each.key, "/", "-")}"
  resolver_rule_id = each.value.shared ? each.value.rule_id : aws_route53_resolver_rule.this[each.value.rule].id
  vpc_id           = each.value.vpc_id
}
