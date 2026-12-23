resource "aws_vpc_block_public_access_options" "this" {
  count = var.vpc_block_public_access != null ? 1 : 0

  internet_gateway_block_mode = var.vpc_block_public_access
}
