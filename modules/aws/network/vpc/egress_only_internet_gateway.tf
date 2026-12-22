resource "aws_egress_only_internet_gateway" "this" {
  count = local.create_eigw ? 1 : 0

  vpc_id = aws_vpc.this.id

  tags = merge(local.tags, { Name = "${local.rendered_name}-eigw" })
}
