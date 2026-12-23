resource "aws_vpc_endpoint" "gateway" {
  for_each = local.gateway_endpoints

  vpc_id            = aws_vpc.this.id
  vpc_endpoint_type = "Gateway"
  service_name      = data.aws_vpc_endpoint_service.gateway[each.key].service_name
  route_table_ids   = values(aws_route_table.this)[*].id
  policy            = each.value.policy
  ip_address_type   = each.value.ip_address_type
  tags              = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
