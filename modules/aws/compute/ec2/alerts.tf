resource "aws_cloudwatch_event_rule" "alert" {
  for_each = local.alert_patterns

  name           = "${local.short_name}-ec2-${each.key}"
  description    = "Events of ${local.rendered_name}"
  event_bus_name = "default"
  event_pattern  = each.value
  state          = var.alerts[each.key].enabled ? "ENABLED" : "DISABLED"
  tags           = local.tags
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = local.alert_patterns

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = var.alerts[each.key].sns_topic_arn

  input_transformer {
    input_paths = var.group == null ? {
      time  = "$.time"
      state = "$.detail.state"
      id    = "$.detail.instance-id"
      } : {
      time = "$.time"
      type = "$.detail-type"
    }

    input_template = var.group == null ? "\"The server ${local.rendered_name} (<id>) is <state> since <time>.\"" : "\"${local.rendered_name}: <type> at <time>. Look at the activity of the Auto Scaling group.\""
  }
}
