# The main route table is adopted with no routes. Every module subnet is associated explicitly with
# its tier route table, so only subnets created outside the module fall back to it.
resource "aws_default_route_table" "this" {
  default_route_table_id = aws_vpc.this.default_route_table_id

  route = []

  tags = merge(local.tags, { Name = "${local.rendered_name}-default" })
}

resource "aws_route_table" "this" {
  for_each = local.route_tables

  vpc_id = aws_vpc.this.id

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.value.suffix}" })
}

resource "aws_route_table_association" "this" {
  for_each = local.subnets

  subnet_id      = aws_subnet.this[each.key].id
  route_table_id = aws_route_table.this[local.route_table_key[each.key]].id
}

resource "aws_route" "internet" {
  count = local.has_public ? 1 : 0

  route_table_id         = aws_route_table.this["public"].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this[0].id
}

resource "aws_route" "nat" {
  for_each = local.nat_enabled ? { for key, rt in local.route_tables : key => rt if rt.tier == "private" } : {}

  route_table_id         = aws_route_table.this[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id = (
    local.regional_nat ? aws_nat_gateway.this["regional"].id :
    var.nat.mode == "single_az" ? aws_nat_gateway.this["0"].id :
    aws_nat_gateway.this[trimprefix(each.key, "private-")].id
  )
}

# IPv6 egress through the egress-only internet gateway, in every route table of ipv6.egress_tiers
# (each private route table when private is one). Public never gets a ::/0 route.
resource "aws_route" "ipv6_egress" {
  for_each = local.create_eigw ? { for key, rt in local.route_tables : key => rt if contains(var.ipv6.egress_tiers, rt.tier) } : {}

  route_table_id              = aws_route_table.this[each.key].id
  destination_ipv6_cidr_block = "::/0"
  egress_only_gateway_id      = aws_egress_only_internet_gateway.this[0].id
}

resource "aws_route" "custom" {
  for_each = local.custom_routes

  route_table_id             = aws_route_table.this[each.value.route_table_key].id
  destination_cidr_block     = each.value.destination_cidr_block
  destination_prefix_list_id = each.value.destination_prefix_list_id
  nat_gateway_id             = each.value.nat_gateway_id
  transit_gateway_id         = each.value.transit_gateway_id
  vpc_peering_connection_id  = each.value.vpc_peering_connection_id
  gateway_id                 = each.value.gateway_id
  network_interface_id       = each.value.network_interface_id
  vpc_endpoint_id            = each.value.vpc_endpoint_id
  core_network_arn           = each.value.core_network_arn
}
