resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-data-catalog-${each.key}"
  description    = "Changes of the Data Catalog and Lake Formation settings to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-data-catalog-${each.key}" })

  event_pattern = jsonencode({
    source        = ["aws.glue", "aws.lakeformation"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventSource = ["glue.amazonaws.com", "lakeformation.amazonaws.com"]
      eventName   = flatten([for event in sort(each.value.events) : local.alert_event_names[event]])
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
