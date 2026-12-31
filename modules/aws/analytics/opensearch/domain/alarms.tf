module "alarms" {
  source = "../../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = "${var.name}-opensearch"
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarms
}

resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-opensearch-${each.key}"
  description    = "Events of the domain ${local.domain_name} to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-opensearch-${each.key}" })

  event_pattern = jsonencode({
    source        = ["aws.es"]
    "detail-type" = flatten([for event in sort(each.value.events) : local.alert_types[event]])
    resources     = [local.domain_arn]
  })
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}
