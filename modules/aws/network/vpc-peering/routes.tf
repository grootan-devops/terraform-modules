resource "aws_route" "requester" {
  for_each = local.requester_routes

  region                      = var.requester.region
  route_table_id              = each.value.route_table_id
  destination_cidr_block      = each.value.cidr_block
  destination_ipv6_cidr_block = each.value.ipv6_cidr_block
  vpc_peering_connection_id   = local.connection_id
}

resource "aws_route" "accepter" {
  for_each = local.accepter_routes

  provider = aws.accepter

  region                      = var.accepter.region
  route_table_id              = each.value.route_table_id
  destination_cidr_block      = each.value.cidr_block
  destination_ipv6_cidr_block = each.value.ipv6_cidr_block
  vpc_peering_connection_id   = local.connection_id
}
