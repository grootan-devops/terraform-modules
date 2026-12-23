resource "aws_ec2_client_vpn_network_association" "this" {
  for_each = local.subnet_ids

  client_vpn_endpoint_id = aws_ec2_client_vpn_endpoint.this.id
  subnet_id              = each.value
}

resource "aws_ec2_client_vpn_route" "this" {
  for_each = local.routes

  client_vpn_endpoint_id = aws_ec2_client_vpn_endpoint.this.id
  destination_cidr_block = var.routes[each.value.route].cidr
  description            = var.routes[each.value.route].description
  target_vpc_subnet_id   = each.value.subnet == null ? null : aws_ec2_client_vpn_network_association.this[each.value.subnet].subnet_id
}
