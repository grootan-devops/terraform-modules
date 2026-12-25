resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-node-management-${each.key}"
  description    = "Failed runs of ${local.rendered_name} to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-node-management-${each.key}" })

  event_pattern = one([
    for patterns in [concat(
      [
        for ids in [[for association in values(aws_ssm_association.this) : association.association_id]] : {
          "detail-type" = ["EC2 State Manager Association State Change"]
          detail        = { "association-id" = ids, status = ["Failed"] }
        } if contains(each.value.events, "association_failed") && length(var.associations) > 0
      ],
      [
        for ids in [[for window in values(aws_ssm_maintenance_window.this) : window.id]] : {
          "detail-type" = ["Maintenance Window Execution State-change Notification"]
          detail        = { "window-id" = ids, status = ["FAILED", "SKIPPED_OVERLAPPING", "TIMED_OUT"] }
        } if contains(each.value.events, "window_failed") && length(var.maintenance_windows) > 0
      ],
      )] : jsonencode(merge(concat(
        [{ source = ["aws.ssm"] }],
        [for pattern in patterns : pattern if length(patterns) == 1],
        [for list in [patterns] : { "$or" = list } if length(list) != 1]
    )...))
  ])

  lifecycle {
    precondition {
      condition     = contains(each.value.events, "association_failed") && length(var.associations) > 0 || contains(each.value.events, "window_failed") && length(var.maintenance_windows) > 0
      error_message = "alerts[\"${each.key}\"] has nothing to watch: association_failed needs associations, and window_failed needs maintenance_windows."
    }
  }
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}
