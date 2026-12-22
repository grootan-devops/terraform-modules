resource "aws_elasticache_subnet_group" "this" {
  name        = local.id
  description = "Subnets of ElastiCache Valkey ${local.id}"
  subnet_ids  = var.network.subnet_ids

  tags = local.tags
}
