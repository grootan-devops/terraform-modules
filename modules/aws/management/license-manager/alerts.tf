resource "aws_cloudwatch_event_rule" "alert" {
  for_each = local.alert_rules

  name           = "${local.rendered_name}-license-manager-${each.value.alert}-${each.value.event}"
  description    = local.alert_events[each.value.event].what
  event_bus_name = "default"
  event_pattern  = local.alert_events[each.value.event].pattern
  state          = var.alerts[each.value.alert].enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-license-manager-${each.value.alert}-${each.value.event}" })
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = local.alert_rules

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = var.alerts[each.value.alert].sns_topic_arn

  input_transformer {
    input_paths    = local.alert_events[each.value.event].paths
    input_template = "\"${local.alert_events[each.value.event].message}\""
  }
}
