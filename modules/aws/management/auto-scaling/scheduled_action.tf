resource "aws_appautoscaling_scheduled_action" "this" {
  for_each = var.scheduled_actions

  # The key is the action name; names are unique per scalable target.
  name = each.key

  service_namespace  = aws_appautoscaling_target.this.service_namespace
  resource_id        = aws_appautoscaling_target.this.resource_id
  scalable_dimension = aws_appautoscaling_target.this.scalable_dimension

  schedule   = each.value.schedule
  timezone   = each.value.timezone
  start_time = each.value.start_time
  end_time   = each.value.end_time

  scalable_target_action {
    min_capacity = each.value.min_capacity == null ? null : tostring(each.value.min_capacity)
    max_capacity = each.value.max_capacity == null ? null : tostring(each.value.max_capacity)
  }
}
