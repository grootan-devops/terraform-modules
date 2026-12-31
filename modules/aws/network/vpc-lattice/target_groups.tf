resource "aws_vpclattice_target_group" "this" {
  for_each = local.target_groups

  name = "${local.rendered_name}-${each.value.service}-${each.value.label}-${local.target_group_hashes[each.key]}"
  type = each.value.type
  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.value.service}-${each.value.label}" })

  config {
    vpc_identifier                 = each.value.vpc_id
    port                           = each.value.port
    protocol                       = each.value.protocol
    protocol_version               = each.value.protocol_version
    ip_address_type                = each.value.ip_address_type
    lambda_event_structure_version = each.value.lambda_event_version

    dynamic "health_check" {
      for_each = contains(["INSTANCE", "IP"], each.value.type) ? [local.health_checks[each.key]] : []

      content {
        enabled                       = health_check.value.enabled
        path                          = health_check.value.path
        port                          = health_check.value.port
        protocol                      = health_check.value.protocol
        protocol_version              = health_check.value.protocol_version
        health_check_interval_seconds = health_check.value.interval_seconds
        health_check_timeout_seconds  = health_check.value.timeout_seconds
        healthy_threshold_count       = health_check.value.healthy_threshold
        unhealthy_threshold_count     = health_check.value.unhealthy_threshold

        matcher {
          value = health_check.value.success_codes
        }
      }
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_lambda_permission" "this" {
  for_each = local.lambda_targets

  statement_id  = "vpc-lattice-${local.target_groups[each.value.group].label}-${substr(md5("${each.key}-${local.target_group_hashes[each.value.group]}"), 0, 12)}"
  action        = "lambda:InvokeFunction"
  function_name = each.value.function_name
  qualifier     = each.value.qualifier
  principal     = "vpc-lattice.amazonaws.com"
  source_arn    = aws_vpclattice_target_group.this[each.value.group].arn

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpclattice_target_group_attachment" "this" {
  for_each = local.targets

  target_group_identifier = aws_vpclattice_target_group.this[each.value.group].id

  target {
    id   = each.value.id
    port = each.value.port
  }

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [aws_lambda_permission.this]
}
