resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-dns-firewall-${each.key}"
  description    = "DNS Firewall matches to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-dns-firewall-${each.key}" })

  event_pattern = jsonencode({
    source        = ["aws.route53resolver"]
    "detail-type" = [for action in sort(each.value.actions) : local.event_detail_types[action]]
    detail        = { "firewall-rule-group-id" = local.alert_rule_group_ids }
  })
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}
