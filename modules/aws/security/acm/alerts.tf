resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-acm-${each.key}"
  description    = "Events of the certificates of ${local.rendered_name} to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-acm-${each.key}" })

  event_pattern = jsonencode(merge(concat(
    [{
      source        = ["aws.acm"]
      "detail-type" = [for event in sort(each.value.events) : local.alert_events[event]]
    }],
    [for source in local.alert_sources : source if length(local.alert_sources) == 1],
    [for sources in [local.alert_sources] : { "$or" = sources } if length(sources) > 1],
  )...))
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}
