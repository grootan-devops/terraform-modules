resource "aws_rds_cluster_parameter_group" "this" {
  name        = local.parameter_group_name
  family      = data.aws_rds_engine_version.this.parameter_group_family
  description = "Cluster parameters of Aurora cluster ${local.cluster_identifier}, managed by Terraform"
  tags        = local.tags

  dynamic "parameter" {
    for_each = local.parameters

    content {
      name         = parameter.key
      value        = parameter.value.value
      apply_method = parameter.value.apply_method
    }
  }

  lifecycle {
    # A major upgrade changes the family and the name; the new group must exist before the cluster moves.
    create_before_destroy = true
  }
}
