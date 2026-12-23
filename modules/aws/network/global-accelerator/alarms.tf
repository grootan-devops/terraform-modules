resource "aws_cloudwatch_metric_alarm" "this" {
  for_each = local.alarms

  region = "us-west-2"

  alarm_name          = "${local.rendered_name}-global-accelerator-${each.key}"
  alarm_description   = each.value.description
  namespace           = "AWS/GlobalAccelerator"
  metric_name         = each.value.metric_name
  statistic           = each.value.statistic
  comparison_operator = each.value.comparison_operator
  threshold           = lookup(var.alarms.thresholds, each.key, each.value.threshold)
  period              = 60
  evaluation_periods  = 3
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions

  dimensions = {
    Accelerator   = reverse(split("/", aws_globalaccelerator_accelerator.this.arn))[0]
    Listener      = reverse(split("/", aws_globalaccelerator_listener.this[each.value.listener_key].arn))[0]
    EndpointGroup = each.value.region
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-global-accelerator-${each.key}" })

  depends_on = [aws_globalaccelerator_endpoint_group.this]
}
