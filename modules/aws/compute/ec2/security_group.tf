# Default-deny: Terraform removes the default allow-all egress rule when it creates the group, and the
# module adds only the rules listed in security_group.ingress and egress. The name is immutable.
resource "aws_security_group" "this" {
  count = var.security_group.create ? 1 : 0

  name        = "${local.rendered_name}-instance"
  description = "Instances of ${local.rendered_name}. Default-deny; rules only from security_group.ingress and egress."
  vpc_id      = var.network.vpc_id

  tags = merge(local.tags, { Name = "${local.rendered_name}-instance" })
}

resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each = var.security_group.create ? var.security_group.ingress : {}

  security_group_id            = aws_security_group.this[0].id
  description                  = each.value.description
  ip_protocol                  = each.value.ip_protocol
  from_port                    = each.value.from_port
  to_port                      = each.value.to_port
  cidr_ipv4                    = each.value.cidr_ipv4
  cidr_ipv6                    = each.value.cidr_ipv6
  prefix_list_id               = each.value.prefix_list_id
  referenced_security_group_id = each.value.referenced_security_group_id

  tags = merge(local.tags, { Name = "${local.rendered_name}-instance-${each.key}" })
}

resource "aws_vpc_security_group_egress_rule" "this" {
  for_each = var.security_group.create ? var.security_group.egress : {}

  security_group_id            = aws_security_group.this[0].id
  description                  = each.value.description
  ip_protocol                  = each.value.ip_protocol
  from_port                    = each.value.from_port
  to_port                      = each.value.to_port
  cidr_ipv4                    = each.value.cidr_ipv4
  cidr_ipv6                    = each.value.cidr_ipv6
  prefix_list_id               = each.value.prefix_list_id
  referenced_security_group_id = each.value.referenced_security_group_id

  tags = merge(local.tags, { Name = "${local.rendered_name}-instance-${each.key}" })
}
