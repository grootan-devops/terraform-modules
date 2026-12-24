resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-elasticache-serverless-${each.key}"
  description    = "Events of the cache ${local.cluster_name} to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-elasticache-serverless-${each.key}" })

  event_pattern = jsonencode({
    source        = ["aws.elasticache"]
    resources     = [local.cache_arn]
    "detail-type" = [for name in flatten([for event in sort(each.value.events) : local.alert_events[event]]) : { "equals-ignore-case" = name }]
  })
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}
