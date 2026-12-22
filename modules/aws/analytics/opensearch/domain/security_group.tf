# No inline rules: Terraform removes the AWS default allow-all egress rule and the module adds none.
resource "aws_security_group" "this" {
  count = var.network == null ? 0 : 1

  name        = local.rendered_name
  description = "OpenSearch domain ${local.domain_name}: HTTPS ingress from listed security groups only"
  vpc_id      = var.network.vpc_id

  tags = local.tags
}

resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each = var.network == null ? toset([]) : var.network.ingress_security_group_ids

  security_group_id            = aws_security_group.this[0].id
  referenced_security_group_id = each.value
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  description                  = "HTTPS from ${each.value}"

  tags = merge(local.tags, { Name = "${local.rendered_name}-https-${each.value}" })
}
