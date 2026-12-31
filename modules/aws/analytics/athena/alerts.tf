resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-athena-${each.key}"
  description    = "Queries of ${local.rendered_name} that ended, to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-athena-${each.key}" })

  event_pattern = jsonencode({
    source        = ["aws.athena"]
    "detail-type" = ["Athena Query State Change"]
    detail = {
      workgroupName = [aws_athena_workgroup.this.name]
      currentState  = flatten([for event in sort(each.value.events) : local.event_states[event]])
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
