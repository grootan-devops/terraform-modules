resource "aws_appautoscaling_target" "this" {
  for_each = local.scaling

  service_namespace  = "elasticache"
  resource_id        = "replication-group/${aws_elasticache_replication_group.this[0].id}"
  scalable_dimension = "elasticache:replication-group:${each.value.dimension}"
  min_capacity       = each.value.min
  max_capacity       = each.value.max
  tags               = local.tags
}

resource "aws_appautoscaling_policy" "this" {
  for_each = local.scaling

  name               = "${local.rendered_name}-elasticache-${each.key}"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = aws_appautoscaling_target.this[each.key].service_namespace
  resource_id        = aws_appautoscaling_target.this[each.key].resource_id
  scalable_dimension = aws_appautoscaling_target.this[each.key].scalable_dimension

  target_tracking_scaling_policy_configuration {
    target_value     = each.value.target_percent
    disable_scale_in = !each.value.scale_in

    predefined_metric_specification {
      predefined_metric_type = each.value.metric
    }
  }
}
