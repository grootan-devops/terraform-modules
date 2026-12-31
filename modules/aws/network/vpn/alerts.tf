resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-vpn-${each.key}"
  description    = "AWS Health messages about the VPN connections of ${local.rendered_name}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-vpn-${each.key}" })

  event_pattern = jsonencode({
    source        = ["aws.health"]
    "detail-type" = ["AWS Health Event"]
    resources     = [for id in values(local.connection_ids) : { suffix = id }]
    detail = {
      service       = ["VPN"]
      eventTypeCode = [for event in each.value.events : local.alert_event_codes[event]]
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
