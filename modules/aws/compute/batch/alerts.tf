resource "aws_cloudwatch_event_rule" "alert" {
  for_each = local.alert_patterns

  name           = "${local.short_name}-batch-${each.key}"
  description    = "Events of ${local.rendered_name}"
  event_bus_name = "default"
  event_pattern  = jsonencode(each.value.pattern)
  state          = var.alerts[each.value.label].enabled ? "ENABLED" : "DISABLED"
  tags           = local.tags
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = local.alert_patterns

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = var.alerts[each.value.label].sns_topic_arn

  input_transformer {
    input_paths = {
      id     = "$.detail.jobId"
      job    = "$.detail.jobName"
      queue  = "$.detail.jobQueue"
      reason = "$.detail.statusReason"
      status = "$.detail.status"
    }

    input_template = each.value.blocked ? "\"The job <job> (<id>) blocks the queue <queue>: <reason>\"" : "\"The job <job> (<id>) is <status>. Queue: <queue>. <reason>\""
  }
}
