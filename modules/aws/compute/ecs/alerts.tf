resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.short_name}-ecs-${each.key}"
  description    = "Events of the cluster and services of ${local.rendered_name}"
  event_bus_name = "default"
  event_pattern  = local.alert_patterns[each.key]
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.short_name}-ecs-${each.key}" })

  lifecycle {
    precondition {
      condition     = length(local.alert_patterns[each.key]) <= 2048
      error_message = "alerts[\"${each.key}\"] is too long for EventBridge (2048 characters). Name fewer services or events, or leave out services to take all."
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
