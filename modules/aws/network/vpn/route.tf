resource "aws_vpn_connection_route" "this" {
  for_each = local.target_is_vpc ? toset(var.routing.static_routes) : toset([])

  vpn_connection_id      = aws_vpn_connection.this.id
  destination_cidr_block = each.value

  depends_on = [aws_vpn_gateway_attachment.this]
}

resource "aws_ec2_transit_gateway_route" "this" {
  for_each = local.target_is_vpc ? toset([]) : toset(var.routing.static_routes)

  transit_gateway_route_table_id = var.routing.transit_gateway_route_table_id
  transit_gateway_attachment_id  = aws_vpn_connection.this.transit_gateway_attachment_id
  destination_cidr_block         = each.value

  lifecycle {
    precondition {
      condition     = var.routing.transit_gateway_route_table_id != null
      error_message = "routing.static_routes with a transit gateway target needs routing.transit_gateway_route_table_id."
    }
  }
}
