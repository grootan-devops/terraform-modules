resource "aws_appconfig_extension_association" "events" {
  count = length(var.alerts) > 0 ? 1 : 0

  extension_arn = "arn:${local.partition}:appconfig:${local.region}::extension/AWS.AppConfig.DeploymentNotificationsToEventBridge/1"
  resource_arn  = aws_appconfig_application.this.arn
}

resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-appconfig-${each.key}"
  description    = "Deployments of ${local.rendered_name} to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-appconfig-${each.key}" })

  event_pattern = jsonencode({
    source        = ["aws.appconfig"]
    "detail-type" = flatten([for event in sort(each.value.events) : local.event_types[event]])

    detail = merge(
      {
        Application = { Id = [aws_appconfig_application.this.id] }
      },
      { for key in ["Environment"] : key => { Name = sort(each.value.environments) } if length(each.value.environments) > 0 },
    )
  })
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}
