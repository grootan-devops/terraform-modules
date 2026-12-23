resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each = var.ingress

  security_group_id            = aws_security_group.this.id
  cidr_ipv4                    = each.value.cidr_ipv4
  cidr_ipv6                    = each.value.cidr_ipv6
  prefix_list_id               = each.value.prefix_list_id
  referenced_security_group_id = each.value.self ? aws_security_group.this.id : each.value.security_group_id
  ip_protocol                  = each.value.protocol
  from_port                    = contains(["icmp", "icmpv6"], each.value.protocol) ? coalesce(each.value.from_port, -1) : each.value.from_port
  to_port                      = contains(["icmp", "icmpv6"], each.value.protocol) ? coalesce(each.value.to_port, -1) : try(coalesce(each.value.to_port, each.value.from_port), null)
  description                  = each.value.description
  tags                         = merge(local.tags, { Name = "${local.rendered_name}-ingress-${each.key}" })
}

resource "aws_vpc_security_group_egress_rule" "this" {
  for_each = var.egress

  security_group_id            = aws_security_group.this.id
  cidr_ipv4                    = each.value.cidr_ipv4
  cidr_ipv6                    = each.value.cidr_ipv6
  prefix_list_id               = each.value.prefix_list_id
  referenced_security_group_id = each.value.self ? aws_security_group.this.id : each.value.security_group_id
  ip_protocol                  = each.value.protocol
  from_port                    = contains(["icmp", "icmpv6"], each.value.protocol) ? coalesce(each.value.from_port, -1) : each.value.from_port
  to_port                      = contains(["icmp", "icmpv6"], each.value.protocol) ? coalesce(each.value.to_port, -1) : try(coalesce(each.value.to_port, each.value.from_port), null)
  description                  = each.value.description
  tags                         = merge(local.tags, { Name = "${local.rendered_name}-egress-${each.key}" })
}

resource "aws_vpc_security_group_rules_exclusive" "this" {
  count = var.rules_exclusive ? 1 : 0

  security_group_id = aws_security_group.this.id
  ingress_rule_ids  = [for rule in aws_vpc_security_group_ingress_rule.this : rule.id]
  egress_rule_ids   = [for rule in aws_vpc_security_group_egress_rule.this : rule.id]
}
