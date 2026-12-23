resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-s3tables-${each.key}"
  description    = "Changes of the table bucket ${local.rendered_name} to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-s3tables-${each.key}" })

  event_pattern = jsonencode({
    source        = ["aws.s3tables"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventName = sort(each.value.events)
      resources = { ARN = [local.bucket_arn] }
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
