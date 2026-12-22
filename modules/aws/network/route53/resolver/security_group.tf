# One group per endpoint. Terraform removes AWS's default allow-all egress rule, so each group starts
# deny-all and gets only the rules below. The name is immutable: a rename replaces the group and,
# through security_group_ids, the endpoint (new auto-assigned IP addresses).
resource "aws_security_group" "this" {
  for_each = local.endpoints

  name        = "${local.rendered_name}-${each.key}"
  description = "Route 53 Resolver ${each.key} endpoint ${local.rendered_name}: ${each.key == "inbound" ? "DNS from inbound.allowed_cidr_blocks only" : "DNS to FORWARD rule targets only"}."
  vpc_id      = data.aws_vpc.this[0].id

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

# Responses to these queries are allowed by connection tracking; no egress rule is needed.
resource "aws_vpc_security_group_ingress_rule" "inbound" {
  for_each = local.inbound_ingress

  security_group_id = aws_security_group.this["inbound"].id
  description       = "DNS ${upper(each.value.protocol)} ${each.value.port} from ${each.value.cidr}"
  ip_protocol       = each.value.protocol
  from_port         = each.value.port
  to_port           = each.value.port
  cidr_ipv4         = each.value.ipv6 ? null : each.value.cidr
  cidr_ipv6         = each.value.ipv6 ? each.value.cidr : null

  tags = merge(local.tags, { Name = "${local.rendered_name}-inbound" })
}

resource "aws_vpc_security_group_egress_rule" "outbound" {
  for_each = local.outbound_egress

  security_group_id = aws_security_group.this["outbound"].id
  description       = "DNS ${upper(each.value.protocol)} ${each.value.port} to ${each.value.cidr}"
  ip_protocol       = each.value.protocol
  from_port         = each.value.port
  to_port           = each.value.port
  cidr_ipv4         = each.value.ipv6 ? null : each.value.cidr
  cidr_ipv6         = each.value.ipv6 ? each.value.cidr : null

  tags = merge(local.tags, { Name = "${local.rendered_name}-outbound" })
}
