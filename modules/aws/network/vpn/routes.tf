resource "aws_vpn_gateway_route_propagation" "this" {
  for_each = local.learning_route_tables

  route_table_id = each.value
  vpn_gateway_id = aws_vpn_gateway_attachment.this[0].vpn_gateway_id
}

resource "aws_route" "this" {
  for_each = local.fixed_routes

  route_table_id         = each.value.route_table_id
  destination_cidr_block = each.value.cidr
  gateway_id             = aws_vpn_gateway_attachment.this[0].vpn_gateway_id
}

resource "aws_vpn_connection_route" "this" {
  for_each = local.static_routes

  vpn_connection_id      = local.connection_ids[each.value.connection]
  destination_cidr_block = each.value.cidr
}
