resource "aws_cloudwatch_metric_alarm" "this" {
  for_each = var.alarms

  alarm_name                = local.alarm_names[each.key]
  alarm_description         = each.value.description
  actions_enabled           = each.value.actions_enabled
  alarm_actions             = each.value.alarm_actions != null ? each.value.alarm_actions : local.default_actions
  ok_actions                = each.value.ok_actions != null ? each.value.ok_actions : local.default_actions
  insufficient_data_actions = each.value.insufficient_data_actions != null ? each.value.insufficient_data_actions : []

  comparison_operator = each.value.comparison_operator
  threshold           = each.value.threshold
  threshold_metric_id = each.value.threshold_metric_id
  evaluation_periods  = each.value.evaluation_periods
  datapoints_to_alarm = each.value.datapoints_to_alarm
  evaluation_interval = each.value.evaluation_interval

  namespace          = each.value.namespace
  metric_name        = each.value.metric_name
  dimensions         = length(each.value.dimensions) > 0 ? each.value.dimensions : null
  statistic          = each.value.statistic
  extended_statistic = each.value.extended_statistic
  unit               = each.value.unit
  period             = each.value.period

  # PromQL alarms get null here (the provider still sends its own default, "missing"); every other mode defaults to "missing".
  treat_missing_data                    = each.value.promql_query == null ? coalesce(each.value.treat_missing_data, "missing") : null
  evaluate_low_sample_count_percentiles = each.value.evaluate_low_sample_count_percentiles

  tags = merge(local.tags, {
    Name = local.alarm_names[each.key]
  })

  dynamic "metric_query" {
    for_each = each.value.metric_queries

    content {
      id          = metric_query.key
      account_id  = metric_query.value.account_id
      expression  = metric_query.value.expression
      label       = metric_query.value.label
      return_data = metric_query.value.return_data
      # A metric query carries its period inside the metric block; only expression queries set it here.
      period = metric_query.value.metric_name == null ? metric_query.value.period : null

      dynamic "metric" {
        for_each = metric_query.value.metric_name == null ? [] : [metric_query.value]

        content {
          metric_name = metric.value.metric_name
          namespace   = metric.value.namespace
          period      = metric.value.period
          stat        = metric.value.stat
          unit        = metric.value.unit
          dimensions  = length(metric.value.dimensions) > 0 ? metric.value.dimensions : null
        }
      }
    }
  }

  dynamic "evaluation_criteria" {
    for_each = each.value.promql_query == null ? [] : [each.value]

    content {
      promql_criteria {
        query           = evaluation_criteria.value.promql_query
        pending_period  = evaluation_criteria.value.promql_pending_period
        recovery_period = evaluation_criteria.value.promql_recovery_period
      }
    }
  }

  dynamic "evaluation_window" {
    for_each = each.value.wall_clock_window ? [each.value] : []

    content {
      wall_clock_window {
        timezone = evaluation_window.value.wall_clock_timezone
      }
    }
  }

  dynamic "warm_up_configuration" {
    for_each = each.value.warm_up_period_duration_in_minutes == null ? [] : [each.value]

    content {
      warm_up_period_duration_in_minutes              = warm_up_configuration.value.warm_up_period_duration_in_minutes
      only_start_evaluating_after_warm_up_period_ends = warm_up_configuration.value.warm_up_only_start_evaluating_after_warm_up_period_ends
    }
  }
}
