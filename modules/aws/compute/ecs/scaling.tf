resource "terraform_data" "scaling" {
  for_each = local.scaling_versions

  triggers_replace = each.value
}

resource "aws_appautoscaling_target" "fixed_limits" {
  for_each = { for label, item in var.services : label => item if !item.run_on_every_server && length(item.scaling.schedules) == 0 }

  service_namespace  = "ecs"
  scalable_dimension = "ecs:service:DesiredCount"
  resource_id        = "service/${local.cluster.name}/${local.services[each.key].name}"
  min_capacity       = local.service[each.key].min
  max_capacity       = local.service[each.key].max
  tags               = local.service[each.key].tags

  suspended_state {
    dynamic_scaling_in_suspended  = each.value.scaling.paused
    dynamic_scaling_out_suspended = each.value.scaling.paused
    scheduled_scaling_suspended   = each.value.scaling.paused
  }

  lifecycle {
    replace_triggered_by = [terraform_data.scaling[each.key]]
  }
}

resource "aws_appautoscaling_target" "scheduled" {
  for_each = { for label, item in var.services : label => item if !item.run_on_every_server && length(item.scaling.schedules) > 0 }

  service_namespace  = "ecs"
  scalable_dimension = "ecs:service:DesiredCount"
  resource_id        = "service/${local.cluster.name}/${local.services[each.key].name}"
  min_capacity       = local.service[each.key].min
  max_capacity       = local.service[each.key].max
  tags               = local.service[each.key].tags

  suspended_state {
    dynamic_scaling_in_suspended  = each.value.scaling.paused
    dynamic_scaling_out_suspended = each.value.scaling.paused
    scheduled_scaling_suspended   = each.value.scaling.paused
  }

  lifecycle {
    ignore_changes       = [min_capacity, max_capacity]
    replace_triggered_by = [terraform_data.scaling[each.key]]
  }
}

resource "aws_appautoscaling_policy" "cpu" {
  for_each = { for label, item in var.services : label => item.scaling if local.service[label].cpu_target > 0 }

  name               = "${local.service[each.key].name}-ecs-cpu"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = local.scaling_targets[each.key].service_namespace
  scalable_dimension = local.scaling_targets[each.key].scalable_dimension
  resource_id        = local.scaling_targets[each.key].resource_id

  target_tracking_scaling_policy_configuration {
    target_value       = local.service[each.key].cpu_target
    scale_out_cooldown = each.value.wait_after_adding_seconds
    scale_in_cooldown  = each.value.wait_after_removing_seconds
    disable_scale_in   = each.value.only_add

    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }
  }

  lifecycle {
    replace_triggered_by = [terraform_data.scaling[each.key]]
  }
}

resource "aws_appautoscaling_policy" "memory" {
  for_each = { for label, item in var.services : label => item.scaling if item.scaling.memory > 0 }

  name               = "${local.service[each.key].name}-ecs-memory"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = local.scaling_targets[each.key].service_namespace
  scalable_dimension = local.scaling_targets[each.key].scalable_dimension
  resource_id        = local.scaling_targets[each.key].resource_id

  target_tracking_scaling_policy_configuration {
    target_value       = each.value.memory
    scale_out_cooldown = each.value.wait_after_adding_seconds
    scale_in_cooldown  = each.value.wait_after_removing_seconds
    disable_scale_in   = each.value.only_add

    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageMemoryUtilization"
    }
  }

  lifecycle {
    replace_triggered_by = [terraform_data.scaling[each.key]]
  }
}

resource "aws_appautoscaling_policy" "requests" {
  for_each = { for label, item in var.services : label => item.scaling if item.scaling.requests != null }

  name               = "${local.service[each.key].name}-ecs-requests"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = local.scaling_targets[each.key].service_namespace
  scalable_dimension = local.scaling_targets[each.key].scalable_dimension
  resource_id        = local.scaling_targets[each.key].resource_id

  target_tracking_scaling_policy_configuration {
    target_value       = each.value.requests.per_copy
    scale_out_cooldown = each.value.wait_after_adding_seconds
    scale_in_cooldown  = each.value.wait_after_removing_seconds
    disable_scale_in   = each.value.only_add

    predefined_metric_specification {
      predefined_metric_type = "ALBRequestCountPerTarget"
      resource_label         = "${split(":loadbalancer/", each.value.requests.load_balancer_arn)[1]}/${split(":", var.services[each.key].load_balancers[coalesce(each.value.requests.load_balancer, keys(var.services[each.key].load_balancers)[0])].target_group_arn)[5]}"
    }
  }

  lifecycle {
    replace_triggered_by = [terraform_data.scaling[each.key]]
  }
}

resource "aws_appautoscaling_policy" "queue" {
  for_each = { for label, item in var.services : label => item.scaling if item.scaling.queue != null }

  name               = "${local.service[each.key].name}-ecs-queue"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = local.scaling_targets[each.key].service_namespace
  scalable_dimension = local.scaling_targets[each.key].scalable_dimension
  resource_id        = local.scaling_targets[each.key].resource_id

  target_tracking_scaling_policy_configuration {
    target_value       = each.value.queue.messages_per_copy
    scale_out_cooldown = each.value.wait_after_adding_seconds
    scale_in_cooldown  = each.value.wait_after_removing_seconds
    disable_scale_in   = each.value.only_add

    customized_metric_specification {
      metrics {
        id          = "messages"
        label       = "Waiting messages"
        return_data = false

        metric_stat {
          stat = "Sum"

          metric {
            namespace   = "AWS/SQS"
            metric_name = "ApproximateNumberOfMessagesVisible"

            dimensions {
              name  = "QueueName"
              value = each.value.queue.name
            }
          }
        }
      }

      metrics {
        id          = "copies"
        label       = "Running copies"
        return_data = false

        metric_stat {
          stat = "Average"

          metric {
            namespace   = "ECS/ContainerInsights"
            metric_name = "RunningTaskCount"

            dimensions {
              name  = "ClusterName"
              value = local.cluster.name
            }

            dimensions {
              name  = "ServiceName"
              value = local.service[each.key].name
            }
          }
        }
      }

      metrics {
        id          = "per_copy"
        label       = "Waiting messages for each copy"
        expression  = local.service[each.key].can_be_zero ? "IF(copies + 0 * messages > 0, messages / (copies + 0 * messages), messages)" : "messages / copies"
        return_data = true
      }
    }
  }

  lifecycle {
    replace_triggered_by = [terraform_data.scaling[each.key]]
  }
}

resource "aws_appautoscaling_policy" "forecast" {
  for_each = { for label, item in var.services : label => item.scaling if item.scaling.forecast != "off" }

  name               = "${local.service[each.key].name}-ecs-forecast"
  policy_type        = "PredictiveScaling"
  service_namespace  = local.scaling_targets[each.key].service_namespace
  scalable_dimension = local.scaling_targets[each.key].scalable_dimension
  resource_id        = local.scaling_targets[each.key].resource_id

  predictive_scaling_policy_configuration {
    mode                         = each.value.forecast == "on" ? "ForecastAndScale" : "ForecastOnly"
    max_capacity_breach_behavior = "HonorMaxCapacity"
    scheduling_buffer_time       = each.value.forecast_lead_seconds

    metric_specification {
      target_value = local.service[each.key].cpu_target

      predefined_metric_pair_specification {
        predefined_metric_type = "ECSServiceCPUUtilization"
      }
    }
  }

  lifecycle {
    replace_triggered_by = [terraform_data.scaling[each.key]]
  }
}

resource "terraform_data" "schedules" {
  for_each = local.service_schedules

  triggers_replace = local.scaling_versions[each.value.service]
}

resource "aws_appautoscaling_scheduled_action" "this" {
  for_each = local.service_schedules

  name               = "${local.service[each.value.service].name}-ecs-${each.value.name}"
  service_namespace  = local.scaling_targets[each.value.service].service_namespace
  scalable_dimension = local.scaling_targets[each.value.service].scalable_dimension
  resource_id        = local.scaling_targets[each.value.service].resource_id
  schedule           = each.value.expression
  timezone           = each.value.timezone
  start_time         = each.value.start_time
  end_time           = each.value.end_time

  scalable_target_action {
    min_capacity = each.value.min
    max_capacity = each.value.max
  }

  lifecycle {
    replace_triggered_by = [terraform_data.schedules[each.key]]
  }
}
