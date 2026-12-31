resource "aws_cloudwatch_alarm_mute_rule" "this" {
  for_each = var.mute_rules

  name        = local.mute_rule_names[each.key]
  description = each.value.description
  start_date  = each.value.start_date
  expire_date = each.value.expire_date

  tags = merge(local.tags, {
    Name = local.mute_rule_names[each.key]
  })

  rule {
    schedule {
      duration   = each.value.duration
      expression = each.value.expression
      timezone   = each.value.timezone
    }
  }

  mute_targets {
    alarm_names = sort([
      for key in each.value.alarm_keys :
      contains(keys(var.composite_alarms), key) ? aws_cloudwatch_composite_alarm.this[key].alarm_name : contains(keys(var.log_alarms), key) ? local.log_alarm_names[key] : aws_cloudwatch_metric_alarm.this[key].alarm_name
    ])
  }

  depends_on = [aws_cloudcontrolapi_resource.log_alarm]
}
