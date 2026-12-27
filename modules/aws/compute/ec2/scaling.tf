resource "aws_autoscaling_policy" "cpu" {
  for_each = { for key, group in local.group : key => group if var.scaling.cpu > 0 }

  name                   = "cpu"
  autoscaling_group_name = aws_autoscaling_group.this[each.key].name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    target_value     = var.scaling.cpu
    disable_scale_in = !var.scaling.scale_in

    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
  }
}

resource "aws_autoscaling_policy" "requests" {
  count = var.scaling.requests == null ? 0 : 1

  name                   = "requests"
  autoscaling_group_name = aws_autoscaling_group.this["this"].name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    target_value     = var.scaling.requests.per_server
    disable_scale_in = !var.scaling.scale_in

    predefined_metric_specification {
      predefined_metric_type = "ALBRequestCountPerTarget"
      resource_label         = "${split(":loadbalancer/", var.scaling.requests.load_balancer_arn)[1]}/${split(":", var.target_group_arns[var.scaling.requests.target_group])[5]}"
    }
  }
}

resource "aws_autoscaling_policy" "queue" {
  count = var.scaling.queue == null ? 0 : 1

  name                   = "queue"
  autoscaling_group_name = aws_autoscaling_group.this["this"].name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    target_value     = var.scaling.queue.messages_per_server
    disable_scale_in = !var.scaling.scale_in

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
              value = var.scaling.queue.name
            }
          }
        }
      }

      metrics {
        id          = "servers"
        label       = "Running servers"
        return_data = false

        metric_stat {
          stat = "Average"

          metric {
            namespace   = "AWS/AutoScaling"
            metric_name = "GroupInServiceInstances"

            dimensions {
              name  = "AutoScalingGroupName"
              value = aws_autoscaling_group.this["this"].name
            }
          }
        }
      }

      metrics {
        id          = "per_server"
        label       = "Waiting messages for each server"
        expression  = "IF(servers > 0, messages / servers, messages)"
        return_data = true
      }
    }
  }
}

resource "aws_autoscaling_policy" "metric" {
  for_each = var.scaling.metrics

  name                   = "metric-${each.key}"
  autoscaling_group_name = aws_autoscaling_group.this["this"].name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    target_value     = each.value.target
    disable_scale_in = !var.scaling.scale_in

    customized_metric_specification {
      namespace   = each.value.namespace
      metric_name = each.value.name
      statistic   = each.value.statistic
      unit        = each.value.unit
      period      = each.value.period

      dynamic "metric_dimension" {
        for_each = each.value.dimensions == null ? { AutoScalingGroupName = aws_autoscaling_group.this["this"].name } : each.value.dimensions

        content {
          name  = metric_dimension.key
          value = metric_dimension.value
        }
      }
    }
  }
}

resource "aws_autoscaling_policy" "forecast" {
  count = var.scaling.forecast == "off" ? 0 : 1

  name                   = "forecast"
  autoscaling_group_name = aws_autoscaling_group.this["this"].name
  policy_type            = "PredictiveScaling"

  predictive_scaling_configuration {
    mode                   = var.scaling.forecast == "on" ? "ForecastAndScale" : "ForecastOnly"
    scheduling_buffer_time = var.scaling.forecast_lead_seconds

    metric_specification {
      target_value = var.scaling.cpu

      predefined_metric_pair_specification {
        predefined_metric_type = "ASGCPUUtilization"
      }
    }
  }
}

resource "aws_autoscaling_schedule" "this" {
  for_each = var.scaling.schedules

  scheduled_action_name  = each.key
  autoscaling_group_name = aws_autoscaling_group.this["this"].name
  recurrence             = each.value.cron
  time_zone              = each.value.timezone
  min_size               = each.value.min_size == null ? -1 : each.value.min_size
  max_size               = each.value.max_size == null ? -1 : each.value.max_size
  desired_capacity       = each.value.desired_size == null ? -1 : each.value.desired_size
}
