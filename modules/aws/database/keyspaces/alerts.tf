resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-keyspaces-${each.key}"
  description    = "Changes of the keyspace ${local.keyspace_name} to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-keyspaces-${each.key}" })

  event_pattern = jsonencode({
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = one([
      for patterns in [[for event in sort(each.value.events) : local.alert_patterns[event] if startswith(event, "keyspace_") || length(var.tables) > 0]] : merge(concat(
        [{ eventSource = ["cassandra.amazonaws.com"] }],
        [for pattern in patterns : pattern if length(patterns) == 1],
        [for list in [patterns] : { "$or" = list } if length(list) != 1],
      )...)
    ])
  })
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}
