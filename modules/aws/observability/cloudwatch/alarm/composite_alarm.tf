resource "aws_cloudwatch_composite_alarm" "this" {
  for_each = var.composite_alarms

  alarm_name                = local.composite_alarm_names[each.key]
  alarm_description         = each.value.description
  alarm_rule                = local.composite_rules[each.key]
  actions_enabled           = each.value.actions_enabled
  alarm_actions             = each.value.alarm_actions != null ? each.value.alarm_actions : local.default_actions
  ok_actions                = each.value.ok_actions != null ? each.value.ok_actions : local.default_actions
  insufficient_data_actions = each.value.insufficient_data_actions != null ? each.value.insufficient_data_actions : []

  tags = merge(local.tags, {
    Name = local.composite_alarm_names[each.key]
  })

  dynamic "actions_suppressor" {
    for_each = each.value.suppressor == null ? [] : [each.value.suppressor]

    content {
      alarm            = contains(keys(var.alarms), actions_suppressor.value.alarm) ? aws_cloudwatch_metric_alarm.this[actions_suppressor.value.alarm].alarm_name : lookup(local.log_alarm_names, actions_suppressor.value.alarm, actions_suppressor.value.alarm)
      wait_period      = actions_suppressor.value.wait_seconds
      extension_period = actions_suppressor.value.extension_seconds
    }
  }

  depends_on = [aws_cloudcontrolapi_resource.log_alarm]

  lifecycle {
    precondition {
      condition     = length(local.composite_rules[each.key]) <= 10240
      error_message = "composite_alarms[\"${each.key}\"].rule has ${length(local.composite_rules[each.key])} characters with the full alarm names. AWS allows 10,240."
    }
  }
}
