resource "aws_vpn_gateway" "this" {
  for_each = local.target_is_vpc ? { this = var.target.vpc_id } : {}

  tags = local.tags
}

resource "aws_vpn_gateway_attachment" "this" {
  for_each = aws_vpn_gateway.this

  vpc_id         = var.target.vpc_id
  vpn_gateway_id = each.value.id
}
