resource "aws_lb_target_group" "this" {
  for_each = var.target_groups

  name        = local.target_group_names[each.key]
  protocol    = each.value.protocol
  port        = each.value.port
  target_type = each.value.target_type
  vpc_id      = var.network.vpc_id

  # The provider ignores these for alb targets; AWS always uses its defaults there.
  ip_address_type                   = each.value.target_type == "alb" ? null : each.value.ip_address_type
  deregistration_delay              = each.value.target_type == "alb" ? null : tostring(coalesce(each.value.deregistration_delay, 300))
  proxy_protocol_v2                 = each.value.target_type == "alb" ? null : coalesce(each.value.proxy_protocol_v2, false)
  connection_termination            = each.value.connection_termination
  preserve_client_ip                = each.value.preserve_client_ip == null ? null : tostring(each.value.preserve_client_ip)
  load_balancing_cross_zone_enabled = each.value.cross_zone

  health_check {
    enabled             = true
    protocol            = each.value.health_check.protocol
    port                = each.value.health_check.port
    path                = each.value.health_check.path
    matcher             = each.value.health_check.matcher
    interval            = each.value.health_check.interval
    timeout             = each.value.health_check.timeout
    healthy_threshold   = each.value.health_check.healthy_threshold
    unhealthy_threshold = each.value.health_check.unhealthy_threshold
  }

  dynamic "stickiness" {
    for_each = each.value.stickiness == null ? [] : [each.value.stickiness]

    content {
      type    = "source_ip"
      enabled = stickiness.value.enabled
    }
  }

  dynamic "target_health_state" {
    for_each = each.value.target_health_state == null ? [] : [each.value.target_health_state]

    content {
      enable_unhealthy_connection_termination = target_health_state.value.enable_unhealthy_connection_termination
      unhealthy_draining_interval             = target_health_state.value.unhealthy_draining_interval
    }
  }

  dynamic "target_group_health" {
    for_each = contains(keys(local.target_group_health), each.key) ? [local.target_group_health[each.key]] : []

    content {
      dns_failover {
        minimum_healthy_targets_count      = target_group_health.value.dns_count
        minimum_healthy_targets_percentage = target_group_health.value.dns_percentage
      }

      unhealthy_state_routing {
        minimum_healthy_targets_count      = target_group_health.value.routing_count
        minimum_healthy_targets_percentage = target_group_health.value.routing_percentage
      }
    }
  }

  tags = merge(local.tags, { Name = local.target_group_names[each.key] })

  lifecycle {
    create_before_destroy = true
  }
}
