resource "aws_elasticache_parameter_group" "this" {
  # name and family are ForceNew; the family in the name lets a new group exist before the old one goes.
  name        = "${local.id}-${local.family}"
  family      = local.family
  description = "Parameters of ElastiCache Valkey ${local.id}"

  dynamic "parameter" {
    for_each = local.parameters

    content {
      name  = parameter.key
      value = parameter.value
    }
  }

  tags = local.tags

  lifecycle {
    create_before_destroy = true
  }
}
