resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.short_name}-lambda-${each.key}"
  description    = "Durable runs of ${local.name}"
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = local.tags

  event_pattern = jsonencode({
    source      = ["aws.lambda"]
    detail-type = ["Durable Execution Status Change"]
    detail = {
      functionArn = [local.function_arn, { prefix = "${local.function_arn}:" }]
      status      = sort(each.value.events)
    }
  })
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn

  input_transformer {
    input_paths = {
      name   = "$.detail.durableExecutionName"
      status = "$.detail.status"
      time   = "$.time"
    }

    input_template = "\"${local.name}: the durable run <name> has the status <status> since <time>. Look at its history in Lambda.\""
  }
}
