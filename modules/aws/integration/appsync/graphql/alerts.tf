resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-graphql-${each.key}"
  description    = "Changes of the AppSync API ${local.rendered_name}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-graphql-${each.key}" })

  event_pattern = jsonencode({
    source        = ["aws.appsync"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventSource       = ["appsync.amazonaws.com"]
      eventName         = sort(flatten([for event in each.value.events : local.alert_events[event]]))
      requestParameters = { apiId = [aws_appsync_graphql_api.this.id] }
    }
  })
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}
