resource "aws_cloudwatch_composite_alarm" "this" {
  for_each = var.alarms

  alarm_name                = local.alarm_names[each.key]
  alarm_description         = each.value.description
  alarm_rule                = local.rendered_rules[each.key]
  actions_enabled           = each.value.actions_enabled
  alarm_actions             = each.value.alarm_actions != null ? each.value.alarm_actions : local.default_actions
  ok_actions                = each.value.ok_actions != null ? each.value.ok_actions : local.default_actions
  insufficient_data_actions = each.value.insufficient_data_actions != null ? each.value.insufficient_data_actions : []

  tags = merge(local.tags, {
    Name = local.alarm_names[each.key]
  })

  dynamic "actions_suppressor" {
    for_each = each.value.actions_suppressor == null ? [] : [each.value.actions_suppressor]

    content {
      alarm            = actions_suppressor.value.alarm
      wait_period      = actions_suppressor.value.wait_period
      extension_period = actions_suppressor.value.extension_period
    }
  }

  lifecycle {
    # Checked at plan when every child value is known, otherwise at apply.
    precondition {
      condition     = length(local.rendered_rules[each.key]) <= 10240
      error_message = "alarms[\"${each.key}\"].alarm_rule renders to ${length(local.rendered_rules[each.key])} characters after child keys are replaced by quoted names or ARNs. Allowed: at most 10240 characters. Use shorter child references (names instead of ARNs) or split the rule across two composite alarms."
    }
  }
}
