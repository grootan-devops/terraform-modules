resource "aws_docdb_cluster_parameter_group" "this" {
  name   = local.parameter_group_name
  family = local.parameter_group_family
  tags   = local.tags

  dynamic "parameter" {
    for_each = local.parameters

    content {
      name         = parameter.key
      value        = parameter.value
      apply_method = "pending-reboot"
    }
  }

  lifecycle {
    # A family change renames the group; the new group must exist before the cluster moves to it.
    create_before_destroy = true
  }
}
