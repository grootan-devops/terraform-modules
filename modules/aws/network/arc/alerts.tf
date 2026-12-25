resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-arc-${each.key}"
  description    = "Recovery events to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-arc-${each.key}" })

  event_pattern = one([
    for patterns in [concat(
      [for detail_types in [distinct(flatten([for event in sort(each.value.events) : lookup(local.zone_events, event, [])]))] : {
        source        = ["aws.arc-zonal-shift"]
        "detail-type" = detail_types
      } if length(detail_types) > 0],
      [for event in sort(each.value.events) : {
        source        = ["aws.arc-region-switch"]
        "detail-type" = local.plan_events[event].detail_types
        resources     = [for plan in aws_arcregionswitch_plan.this : plan.arn]
        detail        = local.plan_events[event].detail
      } if contains(keys(local.plan_events), event)],
      )] : jsonencode(merge(concat(
        [for pattern in patterns : pattern if length(patterns) == 1],
        [for list in [patterns] : { "$or" = list } if length(list) != 1]
    )...))
  ])
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}
