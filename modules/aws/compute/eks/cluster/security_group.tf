resource "aws_security_group" "this" {
  count = var.security_group.create ? 1 : 0

  name        = "${local.rendered_name}-control-plane"
  description = "Additional control-plane security group for EKS cluster ${local.rendered_name}. TCP 443 ingress only."
  vpc_id      = var.network.vpc_id
  tags        = merge(local.tags, { Name = "${local.rendered_name}-control-plane" })
}

resource "aws_vpc_security_group_ingress_rule" "api" {
  for_each = var.security_group.create ? var.security_group.api_ingress : {}

  security_group_id = aws_security_group.this[0].id
  description       = coalesce(each.value.description, "Kubernetes API from ${each.key}")
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443

  cidr_ipv4                    = each.value.cidr_ipv4
  cidr_ipv6                    = each.value.cidr_ipv6
  prefix_list_id               = each.value.prefix_list_id
  referenced_security_group_id = each.value.security_group_id

  tags = merge(local.tags, { Name = "${local.rendered_name}-api-${each.key}" })
}
