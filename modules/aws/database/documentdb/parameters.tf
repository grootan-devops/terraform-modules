resource "aws_docdb_cluster_parameter_group" "this" {
  name        = "${local.cluster_name}-${replace(local.family, ".", "-")}"
  family      = local.family
  description = "Parameters of the DocumentDB cluster ${local.cluster_name}"
  tags        = local.tags

  dynamic "parameter" {
    for_each = local.cluster_parameters

    content {
      name         = parameter.key
      value        = parameter.value
      apply_method = contains(local.static_parameters, parameter.key) ? "pending-reboot" : "immediate"
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}
