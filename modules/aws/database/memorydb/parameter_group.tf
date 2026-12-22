resource "aws_memorydb_parameter_group" "this" {
  # name and family are ForceNew; the family in the name lets a new group exist before the old one goes.
  name        = "${local.id}-${replace(local.family, "_", "-")}"
  family      = local.family
  description = "Parameters of MemoryDB cluster ${local.id}"

  dynamic "parameter" {
    for_each = var.parameters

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
