resource "aws_eip" "nat" {
  for_each = local.nat_created_addresses

  domain = "vpc"
  tags   = merge(local.tags, { Name = "${local.rendered_name}-nat-${each.key}" })

  # The gateway gives an address back first. AWS does not release one that is in use.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_nat_gateway" "this" {
  count = var.nat.mode == "none" ? 0 : 1

  availability_mode        = var.nat.mode == "regional" ? "regional" : "zonal"
  connectivity_type        = "public"
  vpc_id                   = var.nat.mode == "regional" ? aws_vpc.this.id : null
  subnet_id                = var.nat.mode == "regional" ? null : aws_subnet.this["${local.nat_public_tier}/${var.nat.zone}"].id
  allocation_id            = var.nat.mode == "regional" ? null : local.nat_allocation_ids[var.nat.zone][0]
  secondary_allocation_ids = var.nat.mode == "regional" ? null : slice(local.nat_allocation_ids[var.nat.zone], 1, length(local.nat_allocation_ids[var.nat.zone]))
  tags                     = local.tags

  dynamic "availability_zone_address" {
    for_each = var.nat.mode == "regional" ? local.nat_allocation_ids : {}

    content {
      availability_zone = availability_zone_address.key
      allocation_ids    = availability_zone_address.value
    }
  }

  depends_on = [aws_internet_gateway.this]
}
