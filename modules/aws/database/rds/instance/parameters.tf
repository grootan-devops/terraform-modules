resource "aws_db_parameter_group" "this" {
  name        = local.group_name
  family      = local.group_family
  description = "Settings of the database ${local.instance_name}"
  tags        = local.tags

  dynamic "parameter" {
    for_each = local.parameters

    content {
      name         = parameter.key
      value        = parameter.value
      apply_method = contains(local.parameters_now, parameter.key) ? "immediate" : "pending-reboot"
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_db_option_group" "this" {
  count = local.own_option_group ? 1 : 0

  name_prefix              = "${local.group_name}-"
  engine_name              = var.engine
  major_engine_version     = local.major_version
  option_group_description = "Options of the database ${local.instance_name}"
  skip_destroy             = var.final_snapshot
  tags                     = local.tags

  dynamic "option" {
    for_each = local.options

    content {
      option_name                    = option.key
      version                        = option.value.version
      port                           = option.value.port
      vpc_security_group_memberships = option.value.port == null ? null : var.security_group_ids

      dynamic "option_settings" {
        for_each = option.value.settings

        content {
          name  = option_settings.key
          value = option_settings.value
        }
      }
    }
  }

  lifecycle {
    create_before_destroy = true
    ignore_changes        = [name_prefix, option_group_description]
  }
}
