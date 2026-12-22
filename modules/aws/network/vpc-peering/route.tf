resource "aws_route" "requester" {
  for_each = local.requester_routes

  route_table_id            = each.value.route_table_id
  destination_cidr_block    = each.value.destination_cidr_block
  vpc_peering_connection_id = aws_vpc_peering_connection_accepter.this.id

  lifecycle {
    precondition {
      condition     = local.route_start[each.key] >= local.accepter_start && local.route_end[each.key] <= local.accepter_end
      error_message = "routes.${each.key} destination ${each.value.destination_cidr_block} is not inside accepter.cidr_block ${var.accepter.cidr_block}."
    }
  }
}

resource "aws_route" "accepter" {
  provider = aws.accepter
  for_each = local.accepter_routes

  route_table_id            = each.value.route_table_id
  destination_cidr_block    = each.value.destination_cidr_block
  vpc_peering_connection_id = aws_vpc_peering_connection_accepter.this.id

  lifecycle {
    precondition {
      condition     = local.route_start[each.key] >= local.requester_start && local.route_end[each.key] <= local.requester_end
      error_message = "routes.${each.key} destination ${each.value.destination_cidr_block} is not inside requester.cidr_block ${var.requester.cidr_block}."
    }
  }
}
