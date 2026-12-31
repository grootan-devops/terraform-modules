resource "terraform_data" "scaling_limits" {
  for_each = local.scaling

  triggers_replace = [each.value.min, each.value.max]
}

resource "aws_appautoscaling_target" "this" {
  for_each = local.scaling

  service_namespace  = "elasticache"
  resource_id        = "replication-group/${aws_elasticache_replication_group.this[0].id}"
  scalable_dimension = "elasticache:replication-group:${each.value.dimension}"
  min_capacity       = each.value.min
  max_capacity       = each.value.max
  tags               = local.tags

  lifecycle {
    ignore_changes       = [min_capacity, max_capacity]
    replace_triggered_by = [terraform_data.scaling_limits[each.key]]
  }
}

resource "aws_appautoscaling_policy" "this" {
  for_each = local.scaling

  name               = "${local.rendered_name}-elasticache-${each.key}"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = aws_appautoscaling_target.this[each.key].service_namespace
  resource_id        = aws_appautoscaling_target.this[each.key].resource_id
  scalable_dimension = aws_appautoscaling_target.this[each.key].scalable_dimension

  target_tracking_scaling_policy_configuration {
    target_value       = each.value.target_percent
    disable_scale_in   = !each.value.scale_in
    scale_out_cooldown = each.value.wait_after_adding_seconds
    scale_in_cooldown  = each.value.wait_after_removing_seconds

    predefined_metric_specification {
      predefined_metric_type = each.value.metric
    }
  }

  lifecycle {
    replace_triggered_by = [terraform_data.scaling_limits[each.key]]
  }
}

resource "terraform_data" "schedule_limits" {
  for_each = local.scaling_schedules

  triggers_replace = each.value.limits
}

resource "aws_appautoscaling_scheduled_action" "this" {
  for_each = local.scaling_schedules

  name               = "${aws_appautoscaling_policy.this[each.value.scaling].name}-${each.value.label}"
  service_namespace  = aws_appautoscaling_target.this[each.value.scaling].service_namespace
  resource_id        = aws_appautoscaling_target.this[each.value.scaling].resource_id
  scalable_dimension = aws_appautoscaling_target.this[each.value.scaling].scalable_dimension
  schedule           = each.value.expression
  timezone           = each.value.timezone
  start_time         = each.value.start
  end_time           = each.value.end

  scalable_target_action {
    min_capacity = each.value.min
    max_capacity = each.value.max
  }

  lifecycle {
    replace_triggered_by = [terraform_data.schedule_limits[each.key]]
  }
}
