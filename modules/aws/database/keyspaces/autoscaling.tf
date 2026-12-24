resource "aws_appautoscaling_target" "this" {
  for_each = local.scaling

  service_namespace  = "cassandra"
  resource_id        = "keyspace/${replace(aws_keyspaces_table.this[each.value.table].id, "/", "/table/")}"
  scalable_dimension = "cassandra:table:${each.value.dimension}CapacityUnits"
  min_capacity       = each.value.min
  max_capacity       = each.value.max
  tags               = merge(local.tags, { Name = "${local.rendered_name}-${each.value.table}" })

  lifecycle {
    precondition {
      condition     = data.aws_region.current.region != "me-central-1"
      error_message = "Table ${each.value.table} has capacity, but AWS has no auto scaling for Keyspaces in me-central-1. Leave out capacity."
    }
  }
}

resource "aws_appautoscaling_policy" "this" {
  for_each = local.scaling

  name               = "${local.rendered_name}-${each.value.table}-${lower(each.value.dimension)}"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = aws_appautoscaling_target.this[each.key].service_namespace
  resource_id        = aws_appautoscaling_target.this[each.key].resource_id
  scalable_dimension = aws_appautoscaling_target.this[each.key].scalable_dimension

  target_tracking_scaling_policy_configuration {
    target_value = each.value.target_percent

    predefined_metric_specification {
      predefined_metric_type = "Cassandra${each.value.dimension}CapacityUtilization"
    }
  }
}
