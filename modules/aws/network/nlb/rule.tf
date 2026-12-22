resource "aws_lb_listener_rule" "this" {
  for_each = local.listener_rules

  listener_arn = aws_lb_listener.this[each.value.listener].arn
  priority     = each.value.priority

  action {
    type = "forward"

    forward {
      dynamic "target_group" {
        for_each = each.value.target_groups

        content {
          arn    = aws_lb_target_group.this[target_group.key].arn
          weight = target_group.value.weight
        }
      }
    }
  }

  condition {
    source_ip {
      ip_address_type = each.value.ip_address_type
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.value.listener}-${each.value.rule}" })
}
