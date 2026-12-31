resource "aws_vpn_gateway" "this" {
  count = var.target.type == "virtual_private_gateway" ? 1 : 0

  amazon_side_asn = coalesce(var.target.amazon_side_asn, 64512)
  tags            = local.tags

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpn_gateway_attachment" "this" {
  count = var.target.type == "virtual_private_gateway" ? 1 : 0

  vpc_id         = var.target.vpc_id
  vpn_gateway_id = aws_vpn_gateway.this[0].id
}
