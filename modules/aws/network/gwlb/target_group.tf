resource "aws_lb_target_group" "this" {
  for_each = var.target_groups

  name                 = local.target_group_names[each.key]
  port                 = 6081
  protocol             = "GENEVE"
  vpc_id               = var.network.vpc_id
  target_type          = each.value.target_type
  deregistration_delay = each.value.deregistration_delay

  # Every field is sent: the provider defaults (HTTP on the traffic port 6081, interval 30) differ
  # from the AWS GENEVE defaults and fail against appliances.
  health_check {
    enabled             = true
    protocol            = local.health_checks[each.key].protocol
    port                = tostring(local.health_checks[each.key].port)
    path                = local.health_checks[each.key].path
    matcher             = local.health_checks[each.key].matcher
    interval            = local.health_checks[each.key].interval
    timeout             = local.health_checks[each.key].timeout
    healthy_threshold   = local.health_checks[each.key].healthy_threshold
    unhealthy_threshold = local.health_checks[each.key].unhealthy_threshold
  }

  # stickiness and target_failover are Optional+Computed in the provider: removing a block does not
  # reset AWS. Both are always rendered, stickiness with enabled = false for 5-tuple hashing.
  stickiness {
    enabled = each.value.stickiness != null
    type    = each.value.stickiness != null ? each.value.stickiness.type : "source_ip_dest_ip_proto"
  }

  target_failover {
    on_deregistration = each.value.target_failover
    on_unhealthy      = each.value.target_failover
  }

  tags = merge(local.tags, { Name = local.target_group_names[each.key] })

  lifecycle {
    create_before_destroy = true
  }
}
