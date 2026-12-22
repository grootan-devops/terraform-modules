# Default deny: no ingress rule ever, and the provider removes AWS's default allow-all egress rule,
# so the function reaches only what egress_rules allow.
resource "aws_security_group" "this" {
  count = var.network == null ? 0 : 1

  name        = local.rendered_name
  description = "Lambda function ${local.function_name}, no ingress, egress by explicit rules only"
  vpc_id      = var.network.vpc_id
  tags        = local.tags
}

resource "aws_vpc_security_group_egress_rule" "this" {
  for_each = var.network == null ? {} : var.network.egress_rules

  security_group_id            = aws_security_group.this[0].id
  ip_protocol                  = each.value.ip_protocol
  from_port                    = each.value.from_port
  to_port                      = each.value.to_port
  cidr_ipv4                    = each.value.cidr_ipv4
  cidr_ipv6                    = each.value.cidr_ipv6
  prefix_list_id               = each.value.prefix_list_id
  referenced_security_group_id = each.value.referenced_security_group_id
  description                  = each.value.description
  tags                         = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
