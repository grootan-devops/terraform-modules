resource "aws_security_group" "this" {
  count = var.security_group.create ? 1 : 0

  name        = local.security_group_name
  description = local.security_group_description
  vpc_id      = var.network.vpc_id

  tags = merge(local.tags, { Name = local.security_group_name })

  lifecycle {
    precondition {
      condition     = !startswith(lower(local.security_group_name), "sg-")
      error_message = "The security group name \"${local.security_group_name}\" starts with sg-. Allowed: a name that does not start with sg- (AWS rule); change application."
    }
  }
}

resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each = var.security_group.create ? var.security_group.ingress : {}

  security_group_id            = aws_security_group.this[0].id
  description                  = each.value.description
  ip_protocol                  = "tcp"
  from_port                    = each.value.from_port
  to_port                      = each.value.to_port
  cidr_ipv4                    = each.value.cidr_ipv4
  cidr_ipv6                    = each.value.cidr_ipv6
  prefix_list_id               = each.value.prefix_list_id
  referenced_security_group_id = each.value.referenced_security_group_id

  tags = merge(local.tags, { Name = "${local.rendered_name}-alb-ingress-${each.key}" })
}

resource "aws_vpc_security_group_egress_rule" "this" {
  for_each = var.security_group.create ? var.security_group.egress : {}

  security_group_id            = aws_security_group.this[0].id
  description                  = each.value.description
  ip_protocol                  = "tcp"
  from_port                    = each.value.from_port
  to_port                      = each.value.to_port
  cidr_ipv4                    = each.value.cidr_ipv4
  cidr_ipv6                    = each.value.cidr_ipv6
  prefix_list_id               = each.value.prefix_list_id
  referenced_security_group_id = each.value.referenced_security_group_id

  tags = merge(local.tags, { Name = "${local.rendered_name}-alb-egress-${each.key}" })
}
