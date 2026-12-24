resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-dsql-${each.key}"
  description    = "Events of the DSQL cluster ${local.rendered_name} to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-dsql-${each.key}" })

  event_pattern = jsonencode({
    source        = ["aws.dsql"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventSource = ["dsql.amazonaws.com"]
      eventName   = sort(flatten([for event in each.value.events : local.event_names[event]]))
      errorCode   = [{ exists = false }]
      "$or" = [
        { requestParameters = { identifier = [aws_dsql_cluster.this.identifier] } },
        { requestParameters = { clusterIdentifier = [aws_dsql_cluster.this.identifier] } },
        { resources = { ARN = [aws_dsql_cluster.this.arn] } },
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
