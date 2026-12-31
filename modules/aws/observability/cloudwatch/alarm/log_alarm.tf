resource "aws_cloudcontrolapi_resource" "log_alarm" {
  for_each = var.log_alarms

  type_name = "AWS::CloudWatch::LogAlarm"

  desired_state = jsonencode(merge(
    {
      AlarmName               = local.log_alarm_names[each.key]
      AlarmDescription        = each.value.description
      ActionsEnabled          = each.value.actions_enabled
      AlarmActions            = each.value.alarm_actions != null ? each.value.alarm_actions : local.default_actions
      OKActions               = each.value.ok_actions != null ? each.value.ok_actions : local.default_actions
      InsufficientDataActions = each.value.insufficient_data_actions != null ? each.value.insufficient_data_actions : []
      ComparisonOperator      = each.value.comparison_operator
      Threshold               = each.value.threshold
      QueryResultsToEvaluate  = each.value.evaluation_periods
      QueryResultsToAlarm     = coalesce(each.value.datapoints_to_alarm, each.value.evaluation_periods)
      TreatMissingData        = each.value.treat_missing_data
      ActionLogLineCount      = each.value.log_lines
      Tags                    = local.log_alarm_tags[each.key]

      ScheduledQueryConfiguration = {
        QueryString           = each.value.query
        AggregationExpression = each.value.aggregation
        LogGroupIdentifiers   = each.value.log_group_arns
        ScheduledQueryRoleARN = local.log_query_role_arn
        Tags                  = local.log_alarm_tags[each.key]

        ScheduleConfiguration = {
          ScheduleExpression = each.value.run_every_minutes == 1 ? "rate(1 minute)" : "rate(${each.value.run_every_minutes} minutes)"
          StartTimeOffset    = coalesce(each.value.window_minutes, each.value.run_every_minutes) * 60 + each.value.delay_seconds
          EndTimeOffset      = each.value.delay_seconds
        }
      }
    },
    each.value.log_lines == 0 ? {} : { ActionLogLineRoleArn = local.log_lines_role_arn },
    each.value.warm_up_period_duration_in_minutes == null ? {} : {
      WarmUpConfiguration = {
        WarmUpPeriodDurationInMinutes            = each.value.warm_up_period_duration_in_minutes
        OnlyStartEvaluatingAfterWarmUpPeriodEnds = each.value.warm_up_only_start_evaluating_after_warm_up_period_ends
      }
    },
    each.value.tags_in_messages == null ? {} : {
      ActionConfiguration = {
        AlarmTagsPropagation = merge(
          { Enabled = true },
          length(each.value.tags_in_messages.only) == 0 ? {} : { IncludedTagKeys = sort(each.value.tags_in_messages.only) },
          length(each.value.tags_in_messages.except) == 0 ? {} : { ExcludedTagKeys = sort(each.value.tags_in_messages.except) },
        )
      }
    },
  ))

  depends_on = [module.log_query_role, module.log_lines_role]
}
