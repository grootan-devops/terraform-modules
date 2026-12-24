resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-patching-${each.key}"
  description    = "Failed scans and installations of ${local.rendered_name} to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-patching-${each.key}" })

  event_pattern = jsonencode({
    source        = ["aws.ssm"]
    "detail-type" = ["EC2 State Manager Association State Change"]
    detail        = { "association-id" = [for association in values(aws_ssm_association.this) : association.association_id], status = ["Failed"] }
  })
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}
