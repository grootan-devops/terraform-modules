resource "aws_lb_target_group" "this" {
  for_each = local.target_groups

  name             = each.value.name
  target_type      = each.value.target_type
  port             = each.value.port
  protocol         = each.value.protocol
  protocol_version = each.value.protocol_version
  ip_address_type  = each.value.ip_type
  vpc_id           = each.value.vpc_id
  tags             = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  deregistration_delay               = each.value.target_type == "lambda" ? null : each.value.draining_seconds
  load_balancing_cross_zone_enabled  = each.value.cross_zone == null ? null : tostring(each.value.cross_zone)
  slow_start                         = var.type == "application" && each.value.target_type != "lambda" ? each.value.slow_start_seconds : null
  load_balancing_algorithm_type      = var.type == "application" && each.value.target_type != "lambda" ? coalesce(each.value.algorithm, "round_robin") : null
  load_balancing_anomaly_mitigation  = each.value.algorithm == "weighted_random" ? (each.value.anomaly_mitigation ? "on" : "off") : null
  lambda_multi_value_headers_enabled = each.value.target_type == "lambda" ? each.value.multi_value_headers : null
  target_control_port                = each.value.control_port
  preserve_client_ip                 = each.value.preserve_client_ip == null ? null : tostring(each.value.preserve_client_ip)
  proxy_protocol_v2                  = var.type == "network" ? each.value.proxy_protocol : null
  connection_termination             = var.type == "network" ? each.value.close_connections_on_draining : null

  health_check {
    enabled             = each.value.health.enabled
    protocol            = each.value.health.protocol
    port                = each.value.health.port
    path                = each.value.health.path
    matcher             = each.value.health.matcher
    interval            = each.value.health.interval
    timeout             = each.value.health.timeout
    healthy_threshold   = each.value.health.healthy
    unhealthy_threshold = each.value.health.unhealthy
  }

  # These two are also sent when nobody asks for them: without a block the provider keeps what AWS has, and an old setting would stay.
  dynamic "stickiness" {
    for_each = each.value.sticky != null || contains(local.groups_with_attributes, each.key) ? [each.value.sticky == null ? { seconds = 86400, cookie_name = null, type = null } : each.value.sticky] : []

    content {
      enabled         = each.value.sticky != null
      type            = coalesce(stickiness.value.type, var.type == "network" ? "source_ip" : var.type == "gateway" ? "source_ip_dest_ip" : stickiness.value.cookie_name == null ? "lb_cookie" : "app_cookie")
      cookie_duration = var.type == "application" ? stickiness.value.seconds : null
      cookie_name     = stickiness.value.cookie_name
    }
  }

  dynamic "target_failover" {
    for_each = var.type == "gateway" ? [each.value.rebalance_flows ? "rebalance" : "no_rebalance"] : []

    content {
      on_deregistration = target_failover.value
      on_unhealthy      = target_failover.value
    }
  }

  dynamic "target_health_state" {
    for_each = var.type == "network" && contains(["TCP", "TLS"], coalesce(each.value.protocol, "-")) ? [each.value] : []

    content {
      enable_unhealthy_connection_termination = target_health_state.value.close_unhealthy_connections
      unhealthy_draining_interval             = target_health_state.value.close_unhealthy_connections ? null : target_health_state.value.unhealthy_draining_seconds
    }
  }

  dynamic "target_group_health" {
    for_each = var.type != "gateway" && (each.value.minimum_healthy != null || contains(local.groups_with_attributes, each.key)) ? [each.value.minimum_healthy == null ? { dns_count = null, dns_percent = null, routing_count = null, routing_percent = null } : each.value.minimum_healthy] : []

    content {
      dns_failover {
        minimum_healthy_targets_count      = tostring(coalesce(target_group_health.value.dns_count, 1))
        minimum_healthy_targets_percentage = target_group_health.value.dns_percent == null ? "off" : tostring(target_group_health.value.dns_percent)
      }

      unhealthy_state_routing {
        minimum_healthy_targets_count      = coalesce(target_group_health.value.routing_count, 1)
        minimum_healthy_targets_percentage = target_group_health.value.routing_percent == null ? "off" : tostring(target_group_health.value.routing_percent)
      }
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_lambda_permission" "this" {
  for_each = { for key, target in local.targets : key => target if target.target_type == "lambda" }

  statement_id  = "load-balancer-${local.rendered_name}-${each.value.group}"
  action        = "lambda:InvokeFunction"
  function_name = join(":", slice(split(":", each.value.id), 0, 7))
  qualifier     = try(split(":", each.value.id)[7], null)
  principal     = "elasticloadbalancing.amazonaws.com"
  source_arn    = aws_lb_target_group.this[each.value.group].arn
}

resource "aws_lb_target_group_attachment" "this" {
  for_each = local.targets

  target_group_arn  = aws_lb_target_group.this[each.value.group].arn
  target_id         = each.value.id
  port              = each.value.port
  availability_zone = each.value.zone
  quic_server_id    = each.value.quic_server_id

  depends_on = [aws_lambda_permission.this]
}
