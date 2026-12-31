resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-parameter-store-${each.key}"
  description    = "Events of the parameters below ${local.path} to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  event_pattern  = local.alert_patterns[each.key]
  tags           = merge(local.tags, { Name = "${local.rendered_name}-parameter-store-${each.key}" })

  lifecycle {
    precondition {
      condition     = length(local.alert_patterns[each.key]) <= 2048
      error_message = "alerts[\"${each.key}\"] makes an event pattern of ${length(local.alert_patterns[each.key])} characters. AWS allows 2,048. Name fewer keys, or leave keys out for all parameters."
    }
  }
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}
