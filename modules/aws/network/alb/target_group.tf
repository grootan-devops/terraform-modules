resource "aws_lb_target_group" "this" {
  for_each = var.target_groups

  name             = local.target_group_names[each.key]
  target_type      = each.value.target_type
  protocol         = local.target_groups[each.key].is_lambda ? null : each.value.protocol
  port             = local.target_groups[each.key].is_lambda ? null : each.value.port
  vpc_id           = local.target_groups[each.key].vpc_id
  protocol_version = local.target_groups[each.key].protocol_version
  ip_address_type  = local.target_groups[each.key].ip_address_type

  deregistration_delay               = local.target_groups[each.key].is_lambda ? null : each.value.deregistration_delay
  slow_start                         = local.target_groups[each.key].is_lambda ? null : each.value.slow_start
  load_balancing_algorithm_type      = local.target_groups[each.key].is_lambda ? null : each.value.load_balancing_algorithm_type
  load_balancing_anomaly_mitigation  = local.target_groups[each.key].is_lambda ? null : each.value.load_balancing_anomaly_mitigation
  load_balancing_cross_zone_enabled  = local.target_groups[each.key].is_lambda ? null : each.value.load_balancing_cross_zone_enabled
  lambda_multi_value_headers_enabled = local.target_groups[each.key].is_lambda ? each.value.lambda_multi_value_headers_enabled : null

  # A disabled health check (Lambda only) sends enabled = false and no other settings.
  health_check {
    enabled             = local.health_checks[each.key].enabled
    protocol            = local.health_checks[each.key].enabled ? local.health_checks[each.key].protocol : null
    port                = local.health_checks[each.key].enabled ? local.health_checks[each.key].port : null
    path                = local.health_checks[each.key].enabled ? local.health_checks[each.key].path : null
    matcher             = local.health_checks[each.key].enabled ? local.health_checks[each.key].matcher : null
    interval            = local.health_checks[each.key].enabled ? local.health_checks[each.key].interval : null
    timeout             = local.health_checks[each.key].enabled ? local.health_checks[each.key].timeout : null
    healthy_threshold   = local.health_checks[each.key].enabled ? local.health_checks[each.key].healthy_threshold : null
    unhealthy_threshold = local.health_checks[each.key].enabled ? local.health_checks[each.key].unhealthy_threshold : null
  }

  dynamic "stickiness" {
    for_each = each.value.stickiness == null ? [] : [each.value.stickiness]

    content {
      enabled         = true
      type            = stickiness.value.type
      cookie_duration = stickiness.value.cookie_duration
      cookie_name     = stickiness.value.cookie_name
    }
  }

  dynamic "target_group_health" {
    for_each = each.value.target_group_health == null ? [] : [each.value.target_group_health]

    content {
      dynamic "dns_failover" {
        for_each = target_group_health.value.dns_failover == null ? [] : [target_group_health.value.dns_failover]

        content {
          minimum_healthy_targets_count      = dns_failover.value.minimum_healthy_targets_count
          minimum_healthy_targets_percentage = dns_failover.value.minimum_healthy_targets_percentage
        }
      }

      dynamic "unhealthy_state_routing" {
        for_each = target_group_health.value.unhealthy_state_routing == null ? [] : [target_group_health.value.unhealthy_state_routing]

        content {
          minimum_healthy_targets_count      = unhealthy_state_routing.value.minimum_healthy_targets_count
          minimum_healthy_targets_percentage = unhealthy_state_routing.value.minimum_healthy_targets_percentage
        }
      }
    }
  }

  tags = merge(local.tags, { Name = local.target_group_names[each.key] })

  # Listeners hold the group, so AWS refuses to delete it first; its name hash changes with every
  # replacing attribute, so the new group never collides with the old one.
  lifecycle {
    create_before_destroy = true
  }
}
