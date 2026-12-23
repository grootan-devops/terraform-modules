resource "aws_appautoscaling_policy" "this" {
  for_each = var.policies

  name        = local.policy_names[each.key]
  policy_type = each.value.policy_type

  # Read from the target so each policy is created after, and destroyed before, the target.
  service_namespace  = aws_appautoscaling_target.this.service_namespace
  resource_id        = aws_appautoscaling_target.this.resource_id
  scalable_dimension = aws_appautoscaling_target.this.scalable_dimension

  dynamic "target_tracking_scaling_policy_configuration" {
    for_each = each.value.target_tracking_scaling_policy_configuration == null ? [] : [each.value.target_tracking_scaling_policy_configuration]
    iterator = tracking

    content {
      target_value       = tracking.value.target_value
      disable_scale_in   = tracking.value.disable_scale_in
      scale_in_cooldown  = tracking.value.scale_in_cooldown
      scale_out_cooldown = tracking.value.scale_out_cooldown

      dynamic "predefined_metric_specification" {
        for_each = tracking.value.predefined_metric_specification == null ? [] : [tracking.value.predefined_metric_specification]
        iterator = predefined

        content {
          predefined_metric_type = predefined.value.predefined_metric_type
          resource_label         = predefined.value.resource_label
        }
      }

      dynamic "customized_metric_specification" {
        for_each = tracking.value.customized_metric_specification == null ? [] : [tracking.value.customized_metric_specification]
        iterator = customized

        content {
          metric_name = customized.value.metric_name
          namespace   = customized.value.namespace
          statistic   = customized.value.statistic
          unit        = customized.value.unit

          dynamic "dimensions" {
            for_each = customized.value.dimensions

            content {
              name  = dimensions.key
              value = dimensions.value
            }
          }

          dynamic "metrics" {
            for_each = customized.value.metrics

            content {
              id          = metrics.value.id
              expression  = metrics.value.expression
              label       = metrics.value.label
              return_data = metrics.value.return_data

              dynamic "metric_stat" {
                for_each = metrics.value.metric_stat == null ? [] : [metrics.value.metric_stat]

                content {
                  stat = metric_stat.value.stat
                  unit = metric_stat.value.unit

                  metric {
                    metric_name = metric_stat.value.metric.metric_name
                    namespace   = metric_stat.value.metric.namespace

                    dynamic "dimensions" {
                      for_each = metric_stat.value.metric.dimensions

                      content {
                        name  = dimensions.key
                        value = dimensions.value
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  dynamic "step_scaling_policy_configuration" {
    for_each = each.value.step_scaling_policy_configuration == null ? [] : [each.value.step_scaling_policy_configuration]
    iterator = step

    content {
      adjustment_type          = step.value.adjustment_type
      cooldown                 = step.value.cooldown
      metric_aggregation_type  = step.value.metric_aggregation_type
      min_adjustment_magnitude = step.value.min_adjustment_magnitude

      dynamic "step_adjustment" {
        for_each = step.value.step_adjustments

        content {
          scaling_adjustment          = step_adjustment.value.scaling_adjustment
          metric_interval_lower_bound = step_adjustment.value.metric_interval_lower_bound == null ? null : tostring(step_adjustment.value.metric_interval_lower_bound)
          metric_interval_upper_bound = step_adjustment.value.metric_interval_upper_bound == null ? null : tostring(step_adjustment.value.metric_interval_upper_bound)
        }
      }
    }
  }
}
