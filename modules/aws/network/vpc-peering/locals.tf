locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  accepter_account_id = var.accepter.accept ? data.aws_caller_identity.accepter[0].account_id : var.accepter.account_id
  accepter_region     = var.accepter.accept || var.accepter.region != null ? data.aws_region.accepter.region : data.aws_region.requester.region

  connection_id = var.accepter.accept ? aws_vpc_peering_connection_accepter.this[0].id : aws_vpc_peering_connection.this.id

  requester_destinations      = var.requester.routes.destination_cidr_blocks != null ? var.requester.routes.destination_cidr_blocks : var.accepter.cidr_blocks
  requester_ipv6_destinations = var.requester.routes.destination_ipv6_cidr_blocks != null ? var.requester.routes.destination_ipv6_cidr_blocks : var.accepter.ipv6_cidr_blocks
  accepter_destinations       = var.accepter.routes.destination_cidr_blocks != null ? var.accepter.routes.destination_cidr_blocks : var.requester.cidr_blocks
  accepter_ipv6_destinations  = var.accepter.routes.destination_ipv6_cidr_blocks != null ? var.accepter.routes.destination_ipv6_cidr_blocks : var.requester.ipv6_cidr_blocks

  requester_routes = {
    for route in flatten([
      for table, id in var.requester.routes.route_table_ids : [
        [for index in range(length(local.requester_destinations)) : { key = "${table}/${index}", route_table_id = id, cidr_block = local.requester_destinations[index], ipv6_cidr_block = null }],
        [for index in range(length(local.requester_ipv6_destinations)) : { key = "${table}/ipv6-${index}", route_table_id = id, cidr_block = null, ipv6_cidr_block = local.requester_ipv6_destinations[index] }],
      ]
    ]) : route.key => route
  }

  accepter_routes = {
    for route in flatten([
      for table, id in var.accepter.routes.route_table_ids : [
        [for index in range(length(local.accepter_destinations)) : { key = "${table}/${index}", route_table_id = id, cidr_block = local.accepter_destinations[index], ipv6_cidr_block = null }],
        [for index in range(length(local.accepter_ipv6_destinations)) : { key = "${table}/ipv6-${index}", route_table_id = id, cidr_block = null, ipv6_cidr_block = local.accepter_ipv6_destinations[index] }],
      ]
    ]) : route.key => route
  }
}
