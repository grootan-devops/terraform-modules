resource "aws_db_subnet_group" "this" {
  name        = local.cluster_name
  description = "Subnets of the Aurora cluster ${local.cluster_name}"
  subnet_ids  = var.subnet_ids
  tags        = local.tags
}

resource "aws_rds_cluster_parameter_group" "this" {
  name        = "${local.cluster_name}-${replace(local.family, ".", "-")}"
  description = "Parameters of the Aurora cluster ${local.cluster_name}"
  family      = local.family
  tags        = local.tags

  dynamic "parameter" {
    for_each = local.parameters

    content {
      name         = parameter.key
      value        = parameter.value
      apply_method = contains(local.parameters_without_restart, parameter.key) ? "immediate" : "pending-reboot"
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}
