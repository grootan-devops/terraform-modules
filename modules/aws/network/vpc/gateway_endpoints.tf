resource "aws_vpc_endpoint" "gateway" {
  for_each = local.gateway_endpoints

  vpc_id            = aws_vpc.this.id
  vpc_endpoint_type = "Gateway"
  service_name      = data.aws_vpc_endpoint_service.gateway[each.key].service_name
  route_table_ids   = values(aws_route_table.this)[*].id
  # The policy that AWS gives a new endpoint. Without a value the provider keeps an old one.
  policy = each.value.policy != null ? each.value.policy : jsonencode({
    Version   = "2008-10-17"
    Statement = [{ Effect = "Allow", Principal = "*", Action = "*", Resource = "*" }]
  })
  ip_address_type = each.value.ip_address_type
  tags            = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
