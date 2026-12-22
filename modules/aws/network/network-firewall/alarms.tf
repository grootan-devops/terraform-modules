# Metrics Insights sums each metric over every dimension set (AZ, engine) of this firewall, so one alarm
# covers all endpoints without a per-AZ alarm.
resource "aws_cloudwatch_metric_alarm" "this" {
  for_each = local.alarms

  alarm_name          = "${local.rendered_name}-${each.key}"
  alarm_description   = each.value.description
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = each.value.evaluation_periods
  datapoints_to_alarm = each.value.evaluation_periods
  threshold           = each.value.threshold
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions

  metric_query {
    id          = "q1"
    expression  = "SELECT SUM(${each.value.metric_name}) FROM \"AWS/NetworkFirewall\" WHERE FirewallName = '${aws_networkfirewall_firewall.this.name}'"
    period      = 300
    return_data = true
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
