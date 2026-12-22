resource "aws_vpn_gateway_route_propagation" "this" {
  for_each = local.target_is_vpc ? toset(var.routing.propagate_to_vpc_route_table_ids) : toset([])

  vpn_gateway_id = one([for gateway in aws_vpn_gateway.this : gateway.id])
  route_table_id = each.value

  depends_on = [aws_vpn_gateway_attachment.this]
}

resource "aws_ec2_transit_gateway_route_table_propagation" "this" {
  for_each = local.target_is_vpc ? toset([]) : toset(var.routing.propagate_to_transit_gateway_route_table_ids)

  transit_gateway_attachment_id  = aws_vpn_connection.this.transit_gateway_attachment_id
  transit_gateway_route_table_id = each.value
}
