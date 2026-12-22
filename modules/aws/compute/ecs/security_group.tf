resource "aws_security_group" "this" {
  for_each = var.services

  name        = "${local.rendered_name}-${each.key}"
  description = "ECS service ${local.rendered_name}-${each.key}. Default deny: only the listed ingress and egress rules apply."
  vpc_id      = each.value.network.vpc_id

  # Inline rules are used on purpose. When a group declares egress blocks, the provider removes the
  # default allow-all egress rule. An empty list therefore leaves the group with no egress.
  dynamic "ingress" {
    for_each = { for index, rule in each.value.network.ingress : tostring(index) => rule }
    content {
      description     = ingress.value.description
      from_port       = ingress.value.port
      to_port         = ingress.value.port
      protocol        = ingress.value.protocol
      cidr_blocks     = ingress.value.cidr_ipv4 == null ? null : [ingress.value.cidr_ipv4]
      security_groups = ingress.value.referenced_security_group_id == null ? null : [ingress.value.referenced_security_group_id]
    }
  }

  dynamic "egress" {
    for_each = { for index, rule in each.value.network.egress : tostring(index) => rule }
    content {
      description     = egress.value.description
      from_port       = egress.value.port
      to_port         = egress.value.port
      protocol        = egress.value.protocol
      cidr_blocks     = egress.value.cidr_ipv4 == null ? null : [egress.value.cidr_ipv4]
      security_groups = egress.value.referenced_security_group_id == null ? null : [egress.value.referenced_security_group_id]
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
