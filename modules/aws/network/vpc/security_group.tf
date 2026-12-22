# The default security group cannot be deleted. Adopting it with no rules makes it deny-all, so a
# resource that falls back to it gets no traffic.
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id

  ingress = []
  egress  = []

  tags = merge(local.tags, { Name = "${local.rendered_name}-default" })
}

# Interface endpoint security group. Its name is immutable: a rename replaces it.
resource "aws_security_group" "endpoints" {
  count = local.create_endpoint_sg ? 1 : 0

  name        = "${local.rendered_name}-endpoints"
  description = "Interface VPC endpoints of ${local.rendered_name}: HTTPS from the VPC CIDR only."
  vpc_id      = aws_vpc.this.id

  tags = merge(local.tags, { Name = "${local.rendered_name}-endpoints" })
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_https" {
  count = local.create_endpoint_sg ? 1 : 0

  security_group_id = aws_security_group.endpoints[0].id
  description       = "HTTPS from the VPC CIDR to interface endpoints"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = var.cidr_block

  tags = merge(local.tags, { Name = "${local.rendered_name}-endpoints-https" })
}
