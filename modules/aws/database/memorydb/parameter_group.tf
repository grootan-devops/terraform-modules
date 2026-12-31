resource "aws_memorydb_parameter_group" "this" {
  count = length(var.parameters) > 0 ? 1 : 0

  name        = "${local.cluster_name}-${var.engine}7"
  description = "Parameters of the MemoryDB cluster ${local.cluster_name}"
  family      = "memorydb_${var.engine}7"
  tags        = merge(local.tags, { Name = "${local.cluster_name}-${var.engine}7" })

  dynamic "parameter" {
    for_each = var.parameters

    content {
      name  = parameter.key
      value = parameter.value
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}
