resource "aws_db_parameter_group" "this" {
  name        = local.parameter_group_name
  family      = data.aws_rds_engine_version.this.parameter_group_family
  description = "PostgreSQL parameters of RDS instance ${local.identifier}"
  tags        = merge(local.tags, { Name = local.parameter_group_name })

  # TLS only. Dynamic parameter, so it applies without a reboot.
  parameter {
    name         = "rds.force_ssl"
    value        = "1"
    apply_method = "immediate"
  }

  dynamic "parameter" {
    for_each = var.database.parameters

    content {
      name         = parameter.key
      value        = parameter.value.value
      apply_method = parameter.value.apply_method
    }
  }

  # A new family (major upgrade) gives a new name, so the new group exists before the instance moves.
  lifecycle {
    create_before_destroy = true
  }
}
