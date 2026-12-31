resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  region         = each.value.region
  name           = "${local.rendered_name}-ram-${each.key}"
  description    = "RAM share changes to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-ram-${each.key}" })

  event_pattern = jsonencode(merge(
    {
      source        = ["aws.ram"]
      "detail-type" = ["Resource Sharing State Change"]
    },
    each.value.only_failures ? { detail = { event = ["Resource Share Association"], status = ["failed"] } } : {},
  ))
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  region         = each.value.region
  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}
