# Default deny: the provider removes the default allow-all egress rule on create, and the cache needs no
# egress. Every ingress rule is a standalone resource on one of the engine's two ports.
resource "aws_security_group" "this" {
  name        = "${local.id}-sg"
  description = "ElastiCache serverless ${local.id}. Default deny; ${var.engine} ports from listed sources only"
  vpc_id      = var.network.vpc_id

  tags = merge(local.tags, { Name = "${local.rendered_name}-sg" })
}

resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each = local.ingress

  security_group_id            = aws_security_group.this.id
  description                  = "${var.engine} ${each.value.port} from ${each.value.label}"
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
  referenced_security_group_id = each.value.security_group_id
  cidr_ipv4                    = each.value.cidr_ipv4

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
