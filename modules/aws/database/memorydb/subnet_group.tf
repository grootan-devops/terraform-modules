resource "aws_memorydb_subnet_group" "this" {
  name        = local.id
  description = "Subnets of MemoryDB cluster ${local.id}"
  subnet_ids  = var.network.subnet_ids

  tags = local.tags
}
