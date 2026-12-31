resource "aws_neptune_cluster_parameter_group" "this" {
  name        = local.cluster_parameter_group_name
  family      = local.family
  description = "Cluster parameters of the Neptune cluster ${local.cluster_name}"
  tags        = local.tags

  dynamic "parameter" {
    for_each = local.cluster_parameters

    content {
      name         = parameter.key
      value        = parameter.value.value
      apply_method = parameter.value.apply_method
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_neptune_parameter_group" "this" {
  name        = local.parameter_group_name
  family      = local.family
  description = "Instance parameters of the Neptune cluster ${local.cluster_name}"
  tags        = local.tags

  dynamic "parameter" {
    for_each = local.caller_parameters["instance"]

    content {
      name         = parameter.key
      value        = parameter.value
      apply_method = "pending-reboot"
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}
