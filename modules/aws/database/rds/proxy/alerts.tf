resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-rds-proxy-${each.key}"
  description    = "Events of the RDS proxy ${local.proxy_name} to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-rds-proxy-${each.key}" })

  event_pattern = jsonencode({
    source        = ["aws.rds"]
    "detail-type" = ["RDS DB Proxy Event"]
    detail = {
      EventID = sort(flatten([for event in each.value.events : local.event_ids[event]]))
      "$or" = [
        { SourceArn = [aws_db_proxy.this.arn, "arn:${local.partition}:rds:${local.region}:${data.aws_caller_identity.current.account_id}:db-proxy:${local.proxy_name}"] },
        { SourceIdentifier = concat([local.proxy_name], [for key in sort(keys(var.endpoints)) : "${local.proxy_name}-${key}"]) },
      ]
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
