# Route table, subnet and security group associations are set inline. Do not add the standalone
# association resources for these endpoints; the two forms overwrite each other.
resource "aws_vpc_endpoint" "gateway" {
  for_each = var.endpoints.gateway

  vpc_id            = aws_vpc.this.id
  service_name      = data.aws_vpc_endpoint_service.this["gateway:${each.key}"].service_name
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [for key, rt in local.route_tables : aws_route_table.this[key].id if contains(each.value.route_table_tiers, rt.tier)]
  policy            = each.key == "s3" && local.s3_bucket_policy != null ? local.s3_bucket_policy : each.value.policy

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    precondition {
      condition     = alltrue([for arn in each.value.bucket_arns : split(":", arn)[1] == data.aws_partition.current.partition])
      error_message = "endpoints.gateway.${each.key}.bucket_arns must be in partition ${data.aws_partition.current.partition}. Got ${jsonencode(each.value.bucket_arns)}."
    }
  }
}

resource "aws_vpc_endpoint" "interface" {
  for_each = var.endpoints.interface.services

  vpc_id              = aws_vpc.this.id
  service_name        = data.aws_vpc_endpoint_service.this["interface:${each.key}"].service_name
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [for key, subnet in local.subnets : aws_subnet.this[key].id if subnet.tier == var.endpoints.interface.subnet_tier]
  security_group_ids  = [aws_security_group.endpoints[0].id]
  private_dns_enabled = var.endpoints.interface.private_dns_enabled
  policy              = each.value.policy

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
