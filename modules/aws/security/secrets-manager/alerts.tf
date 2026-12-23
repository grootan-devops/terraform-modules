resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-secrets-manager-${each.key}"
  description    = "Events of the secret ${local.secret_name} to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-secrets-manager-${each.key}" })

  event_pattern = jsonencode({
    source = ["aws.secretsmanager"]
    "$or"  = [for event in sort(each.value.events) : local.alert_patterns[event]]
  })
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}
