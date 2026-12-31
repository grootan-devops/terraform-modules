resource "aws_route" "this" {
  for_each = local.routes

  route_table_id              = each.value.route_table_id
  destination_cidr_block      = each.value.cidr
  destination_ipv6_cidr_block = each.value.ipv6_cidr
  destination_prefix_list_id  = each.value.prefix_list_id
  transit_gateway_id          = aws_ec2_transit_gateway_vpc_attachment.this.transit_gateway_id
}
