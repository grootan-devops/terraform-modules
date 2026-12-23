resource "aws_vpc_block_public_access_exclusion" "vpc" {
  count = var.block_public_access_exclusion == null ? 0 : length(var.block_public_access_exclusion.tiers) == 0 ? 1 : 0

  vpc_id                          = aws_vpc.this.id
  internet_gateway_exclusion_mode = var.block_public_access_exclusion.mode
  tags                            = local.tags
}

resource "aws_vpc_block_public_access_exclusion" "subnet" {
  for_each = local.block_public_access_excluded_subnets

  subnet_id                       = aws_subnet.this[each.key].id
  internet_gateway_exclusion_mode = var.block_public_access_exclusion.mode
  tags                            = merge(local.tags, { Name = "${local.rendered_name}-${replace(each.key, "/", "-")}" })
}
