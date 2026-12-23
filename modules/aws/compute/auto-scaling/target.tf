resource "aws_appautoscaling_target" "this" {
  service_namespace  = var.target.service_namespace
  resource_id        = var.target.resource_id
  scalable_dimension = var.target.scalable_dimension
  min_capacity       = var.target.min_capacity
  max_capacity       = var.target.max_capacity

  # null lets Application Auto Scaling use its service-linked role.
  role_arn = var.target.role_arn

  dynamic "suspended_state" {
    for_each = var.target.suspended_state == null ? [] : [var.target.suspended_state]

    content {
      dynamic_scaling_in_suspended  = suspended_state.value.dynamic_scaling_in_suspended
      dynamic_scaling_out_suspended = suspended_state.value.dynamic_scaling_out_suspended
      scheduled_scaling_suspended   = suspended_state.value.scheduled_scaling_suspended
    }
  }

  tags = local.tags
}
