resource "aws_subnet" "this" {
  for_each = local.subnets

  vpc_id                  = aws_vpc.this.id
  cidr_block              = each.value.cidr_block
  availability_zone       = each.value.az
  map_public_ip_on_launch = false

  ipv6_cidr_block                 = var.ipv6.enabled ? cidrsubnet(aws_vpc.this.ipv6_cidr_block, 8, each.value.ipv6_netnum) : null
  assign_ipv6_address_on_creation = var.ipv6.enabled ? false : null

  tags = merge(local.tags, each.value.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.value.tier}-${each.value.az}" })
}
