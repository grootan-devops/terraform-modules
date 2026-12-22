resource "aws_eip" "nat" {
  for_each = local.eips_to_create

  domain = "vpc"

  tags = merge(local.tags, { Name = "${local.rendered_name}-nat-${each.value}" })

  depends_on = [aws_internet_gateway.this]
}

# Key "regional": one regional NAT gateway (auto mode lets AWS manage EIPs and AZ expansion; manual
# mode pins one EIP per AZ). Keys "<az_index>": zonal NAT gateways in the public subnets.
resource "aws_nat_gateway" "this" {
  for_each = toset(local.nat_keys)

  availability_mode = each.key == "regional" ? "regional" : "zonal"
  connectivity_type = "public"
  vpc_id            = each.key == "regional" ? aws_vpc.this.id : null
  subnet_id         = each.key == "regional" ? null : aws_subnet.this["public-${each.key}"].id
  allocation_id     = each.key == "regional" ? null : local.eip_allocation_ids[each.key]

  dynamic "availability_zone_address" {
    for_each = each.key == "regional" && !local.regional_auto ? local.eip_allocation_ids : {}

    content {
      availability_zone = local.azs[tonumber(availability_zone_address.key)]
      allocation_ids    = [availability_zone_address.value]
    }
  }

  tags = merge(local.tags, { Name = each.key == "regional" ? "${local.rendered_name}-nat-regional" : "${local.rendered_name}-nat-${local.azs[tonumber(each.key)]}" })

  depends_on = [aws_internet_gateway.this]

  lifecycle {
    # V14
    precondition {
      condition     = length(setsubtract(keys(var.nat.eip_allocation_ids), [for index in local.eip_indexes : local.azs[tonumber(index)]])) == 0
      error_message = "nat.eip_allocation_ids keys must be AZ names that get a NAT EIP: ${jsonencode([for index in local.eip_indexes : local.azs[tonumber(index)]])}. Unknown: ${join(", ", setsubtract(keys(var.nat.eip_allocation_ids), [for index in local.eip_indexes : local.azs[tonumber(index)]]))}."
    }
  }
}
