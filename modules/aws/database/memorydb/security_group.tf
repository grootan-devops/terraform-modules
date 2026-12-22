# Default deny: the provider removes the default allow-all egress rule on create, and every rule below
# is a standalone resource on TCP 6379.
resource "aws_security_group" "this" {
  name        = "${local.id}-sg"
  description = "MemoryDB ${local.id}. Default deny; TCP 6379 from listed sources only"
  vpc_id      = var.network.vpc_id

  tags = merge(local.tags, { Name = "${local.rendered_name}-sg" })
}

resource "aws_vpc_security_group_ingress_rule" "sg" {
  for_each = var.network.ingress_security_group_ids

  security_group_id            = aws_security_group.this.id
  description                  = "MemoryDB from ${each.key}"
  ip_protocol                  = "tcp"
  from_port                    = local.port
  to_port                      = local.port
  referenced_security_group_id = each.value

  tags = merge(local.tags, { Name = "${local.rendered_name}-sg-${each.key}" })
}

resource "aws_vpc_security_group_ingress_rule" "cidr" {
  for_each = var.network.ingress_cidr_ipv4

  security_group_id = aws_security_group.this.id
  description       = "MemoryDB from ${each.key}"
  ip_protocol       = "tcp"
  from_port         = local.port
  to_port           = local.port
  cidr_ipv4         = each.value

  tags = merge(local.tags, { Name = "${local.rendered_name}-sg-${each.key}" })
}

# Node-to-node traffic inside the cluster stays within this group (O11: the sandbox confirms the need).
resource "aws_vpc_security_group_ingress_rule" "self" {
  security_group_id            = aws_security_group.this.id
  description                  = "MemoryDB between cluster nodes"
  ip_protocol                  = "tcp"
  from_port                    = local.port
  to_port                      = local.port
  referenced_security_group_id = aws_security_group.this.id

  tags = merge(local.tags, { Name = "${local.rendered_name}-sg-self" })
}

resource "aws_vpc_security_group_egress_rule" "self" {
  security_group_id            = aws_security_group.this.id
  description                  = "MemoryDB between cluster nodes"
  ip_protocol                  = "tcp"
  from_port                    = local.port
  to_port                      = local.port
  referenced_security_group_id = aws_security_group.this.id

  tags = merge(local.tags, { Name = "${local.rendered_name}-sg-self" })
}
