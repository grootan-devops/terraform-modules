# The default network ACL is adopted with no rules, so it denies all traffic. Every module subnet is
# associated with its tier ACL. subnet_ids is ignored because AWS moves subnets here by itself when
# their ACL association goes away.
resource "aws_default_network_acl" "this" {
  default_network_acl_id = aws_vpc.this.default_network_acl_id

  tags = merge(local.tags, { Name = "${local.rendered_name}-default" })

  lifecycle {
    ignore_changes = [subnet_ids]
  }
}

resource "aws_network_acl" "this" {
  for_each = toset(local.tiers)

  vpc_id = aws_vpc.this.id

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_network_acl_association" "this" {
  for_each = local.subnets

  network_acl_id = aws_network_acl.this[each.value.tier].id
  subnet_id      = aws_subnet.this[each.key].id
}

resource "aws_network_acl_rule" "default" {
  for_each = local.nacl_default_rules

  network_acl_id  = aws_network_acl.this[each.value.tier].id
  rule_number     = each.value.rule_number
  egress          = each.value.egress
  protocol        = each.value.protocol
  rule_action     = "allow"
  cidr_block      = each.value.cidr_block
  ipv6_cidr_block = each.value.ipv6_cidr_block
  from_port       = each.value.from_port
  to_port         = each.value.to_port
}

resource "aws_network_acl_rule" "custom" {
  for_each = local.nacl_custom_rules

  network_acl_id = aws_network_acl.this[each.value.tier].id
  rule_number    = each.value.rule_number
  egress         = each.value.egress
  protocol       = each.value.protocol
  rule_action    = each.value.rule_action
  cidr_block     = each.value.cidr_block
  from_port      = each.value.from_port
  to_port        = each.value.to_port
  icmp_type      = each.value.icmp_type
  icmp_code      = each.value.icmp_code
}
