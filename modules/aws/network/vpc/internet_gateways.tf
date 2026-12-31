resource "aws_internet_gateway" "this" {
  count = local.create_internet_gateway ? 1 : 0

  vpc_id = aws_vpc.this.id
  tags   = local.tags
}

resource "aws_egress_only_internet_gateway" "this" {
  count = length(local.private_ipv6_route_tables) > 0 ? 1 : 0

  vpc_id = aws_vpc.this.id
  tags   = local.tags
}
