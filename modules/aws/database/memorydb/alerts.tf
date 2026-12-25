resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-memorydb-${each.key}"
  description    = "Changes of the MemoryDB cluster ${local.cluster_name} to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-memorydb-${each.key}" })

  event_pattern = jsonencode({
    source        = ["aws.memorydb"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = one([
      for patterns in [flatten([for event in sort(each.value.events) : local.alert_patterns[event]])] : merge(concat(
        [{ eventSource = ["memorydb.amazonaws.com"], errorCode = [{ exists = false }] }],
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
